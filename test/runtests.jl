using Dates
using MicroelectronicsProblems, Test, Unitful
using MicroelectronicsProblems: CATALOG, Numeric, Choice, markdown, judge
import Microelectronics

const SEEDS = 1:60

"The value of R₁ quoted in a problem statement."
function resistance(s)
    m = match(r"R_1\$ = ([0-9]+(?:\.[0-9]+)?) (k|M)?Ω", s)
    parse(Float64, m[1]) * (m[2] === nothing ? 1 : m[2] == "k" ? 1e3 : 1e6) * u"Ω"
end

@testset "MicroelectronicsProblems" begin
    @testset "catalog" begin
        @test length(CATALOG) >= 30
        @test occursin("junctions", string(topics()))
        @test_throws ArgumentError problem(:nope)
        @test_throws ArgumentError catalog(:nope)
    end

    @testset "every problem, many seeds" begin
        for (id, g) in CATALOG, seed in SEEDS
            p = problem(id; seed)
            # reproducible
            @test answers(problem(id; seed)) == answers(p)
            # renders, and states what to answer
            md = markdown(p)
            @test occursin("check(p;", md)
            @test !occursin(r"\n {4,}\S", md)                 # no accidental code blocks
            # the expected answers are accepted
            a = answers(p)
            out = string(check(p; pairs(a)...))
            @test occursin("All correct", out)
            # numeric answers are finite and not wildly off-scale; wrong ones are rejected
            for (k, ans) in p.answers
                if ans isa Numeric
                    v = ustrip(ans.value)
                    @test isfinite(v)
                    if v != 0
                        @test !first(judge(ans, 1.5 * ans.value))
                    end
                else
                    @test ans.correct in ans.options
                    others = filter(!=(ans.correct), ans.options)
                    @test !first(judge(ans, first(others)))
                end
            end
            # common-error feedback matches the wrong value, never the right one
            for (k, ans) in p.answers
                ans isa Numeric || continue
                for (w, msg) in ans.errors
                    ok, m = judge(ans, w)
                    isapprox(ustrip(uconvert(unit(ans.value), w * (ans.value isa Quantity ? 1 : 1))), ustrip(ans.value); rtol=ans.rtol) && continue
                    @test !ok
                end
            end
        end
    end

    @testset "unit and input handling" begin
        p = problem(:builtin_potential; seed=3)
        v = answers(p).Vbi
        @test occursin("correct", string(check(p; Vbi=uconvert(u"mV", v))))       # any compatible unit
        @test occursin("units", string(check(p; Vbi=ustrip(u"V", v))))             # a bare number
        @test occursin("no answer by that name", string(check(p; Vx=v)))
        p = problem(:mos_region; seed=5)
        @test occursin("not an option", string(check(p; region=:linear)))
        @test occursin("Hint 1", string(hint(p)))
        @test occursin("Answers", string(solution(p)))
    end

    @testset "circuits agree with simulation (level-1 models)" begin
        q(f) = redirect_stdout(f, devnull)
        nodes = Dict(:rd_bias => (VD = "d",), :diode_connected => (VD = "d",),
                     :source_degeneration => (VS = "s", VD = "d"), :current_mirror => (Vout = "out",))
        for (id, ns) in nodes, seed in 1:15
            p = problem(id; seed)
            q() do
                Microelectronics.load_netlist(netlist(p))
                Microelectronics.simulate(:op)
            end
            for (k, n) in pairs(ns)
                sim = only(Microelectronics.NgHerb.getrealvec(n)) * u"V"
                @test isapprox(sim, getfield(answers(p), k); rtol=0.01, atol=5e-3u"V")
            end
        end
        # parameter extraction: the hidden model reproduces the stated answers
        p = problem(:extract_parameters; seed=11)
        q() do
            Microelectronics.load_netlist(netlist(p))
            Microelectronics.simulate(:dc; device="VGS", start=0u"V", stop=3u"V", step=10u"mV")
        end
        vgs = Microelectronics.NgHerb.getrealvec("g")
        id = -Microelectronics.NgHerb.getrealvec("vds#branch")
        a = answers(p)
        on = findall(>(1e-6), id)
        s = (sqrt(id[on[end]]) - sqrt(id[on[1]])) / (vgs[on[end]] - vgs[on[1]])
        @test isapprox(2s^2 * u"A/V^2", a.Kn; rtol=0.02)
        @test isapprox(vgs[on[1]] - sqrt(id[on[1]]) / s, ustrip(u"V", a.Vth); atol=0.02)
    end

    @testset "op-amp circuits agree with simulation (library models)" begin
        q(f) = redirect_stdout(f, devnull)
        vec(n) = Microelectronics.NgHerb.getrealvec(n)
        settled(v) = v[length(v) ÷ 3:end]
        for id in (:inverting_amplifier, :noninverting_amplifier), seed in 1:6
            p = problem(id; seed)
            q() do
                Microelectronics.load_netlist(netlist(p))
                Microelectronics.simulate(:ac; start=10u"Hz", stop=10u"MHz", steps=20)
            end
            f = vec("frequency"); v = Microelectronics.NgHerb.getmagnitudevec("out")
            @test isapprox(v[1], abs(answers(p).Av); rtol=0.01)
            k = findfirst(<(v[1] / sqrt(2)), v)
            @test isapprox(f[k] * u"Hz", answers(p).fc; rtol=0.15)
        end
        for (id, seeds) in ((:photodetector_output, 1:10), (:led_driver, 1:6), (:transconductance, 1:6))
            for seed in seeds
                p = problem(id; seed)
                q() do
                    Microelectronics.load_netlist(netlist(p))
                    Microelectronics.simulate(:tran; tstep=10u"μs", tmax=3u"ms")
                end
                a = answers(p)
                if id == :photodetector_output
                    lo, hi = extrema(settled(vec("out")))
                    @test isapprox(lo * u"V", min(a.vmin, 10u"V"); rtol=0.03)
                    @test isapprox(hi * u"V", min(a.vmax, 10u"V"); rtol=0.03)
                elseif id == :led_driver
                    i = settled(vec("vm#branch"))
                    @test isapprox(maximum(i) * u"A", 2a.Iavg; rtol=0.03)
                    @test minimum(i) > -1e-6
                else
                    i = settled(vec("vm#branch"))
                    @test isapprox(maximum(abs, i) * u"A", min(a.Ipeak, 25u"mA"); rtol=0.05)
                end
            end
        end
    end

    @testset "diode and amplifier circuits agree with simulation" begin
        q(f) = redirect_stdout(f, devnull)
        for seed in 1:15
            p = problem(:diode_resistor; seed)
            q() do
                Microelectronics.load_netlist(netlist(p))
                Microelectronics.simulate(:op)
            end
            @test isapprox(only(Microelectronics.NgHerb.getrealvec("vd")) * u"V", answers(p).VD; rtol=0.002)
        end
        for id in (:cs_gain, :cs_degenerated, :source_follower, :common_gate), seed in 1:10
            p = problem(id; seed)
            q() do
                Microelectronics.load_netlist(netlist(p))
                Microelectronics.simulate(:ac; start=100u"Hz", stop=1u"kHz", steps=2)
            end
            @test isapprox(Microelectronics.NgHerb.getmagnitudevec("out")[1], abs(answers(p).Av); rtol=0.005)
            if id == :common_gate
                Rin = 1 / Microelectronics.NgHerb.getmagnitudevec("vin#branch")[1] * u"Ω"
                @test isapprox(Rin, answers(p).Rin; rtol=0.005)
            end
        end
    end

    @testset "sigmoid-device circuits agree with simulation" begin
        q(f) = redirect_stdout(f, devnull)
        for (id, node, key) in ((:sigmoid_cs_amplifier, "out", :VD), (:sigmoid_degenerated, "s", :VS), (:sigmoid_follower, "out", :VS)), seed in 1:10
            p = problem(id; seed); a = answers(p)
            q() do
                Microelectronics.load_netlist(netlist(p)); Microelectronics.simulate(:op)
            end
            @test isapprox(Microelectronics.NgHerb.getrealvec(node)[1] * u"V", a[key]; rtol=1e-4)
            q() do
                Microelectronics.load_netlist(netlist(p))
                Microelectronics.simulate(:ac; start=100u"Hz", stop=1u"kHz", steps=2)
            end
            @test isapprox(Microelectronics.NgHerb.getmagnitudevec("out")[1], abs(a.Av); rtol=1e-4)
        end
    end

    @testset "black-box device and sigmoid_fet_subckt()" begin
        q(f) = redirect_stdout(f, devnull)
        for seed in 1:8
            p = problem(:blackbox_characterize; seed); a = answers(p)
            m = match(r"V_\{GS\}\$ = ([0-9]+(?:\.[0-9]+)?) V, \$V_\{DS\}\$ = ([0-9]+(?:\.[0-9]+)?) V", p.statement)
            VG, VD = parse(Float64, m[1]), parse(Float64, m[2])
            q() do
                Microelectronics.load_netlist(netlist(p))
                Microelectronics.simulate(:dc; device="VGS", start=(VG - 0.002)u"V", stop=(VG + 0.002)u"V", step=1u"mV")
            end
            id = -ustrip.(u"A", collect(Microelectronics.source_current("VDS")))
            @test isapprox(id[3] * u"A", a.ID; rtol=1e-3)
            @test isapprox((id[4] - id[2]) / 0.002 * u"S", a.gm; rtol=1e-3)
        end
        net = """* subcircuit helper
        $(sigmoid_fet_subckt())
        VDD vdd 0 DC 5
        RD vdd out 10k
        X1 out g 0 sigmoid_fet imax=2m v0=1 vs=50m va=50
        VG g 0 DC 1
        .end"""
        q() do
            Microelectronics.load_netlist(net); Microelectronics.simulate(:op)
        end
        I = 1e-3 * (1 + 5 / 50) / (1 + 1e-3 * 1e4 / 50)
        @test isapprox(Microelectronics.NgHerb.getrealvec("out")[1], 5 - I * 1e4; rtol=1e-6)
    end

    @testset "differential pairs and OTAs agree with simulation" begin
        q(f) = redirect_stdout(f, devnull)
        mag(n) = Microelectronics.NgHerb.getmagnitudevec(n)[1]
        ac() = Microelectronics.simulate(:ac; start=10u"Hz", stop=100u"Hz", steps=2)
        for seed in 1:10
            p = problem(:tanh_pair_gain; seed); a = answers(p)
            q() do; Microelectronics.load_netlist(netlist(p)); Microelectronics.simulate(:op); end
            @test isapprox(Microelectronics.NgHerb.getrealvec("o1")[1] * u"V", a.Vcm; rtol=1e-6)
            q() do; Microelectronics.load_netlist(netlist(p)); ac(); end
            @test isapprox(mag("o1"), abs(a.A1); rtol=1e-4)

            p = problem(:diffpair_gain; seed); a = answers(p)
            q() do; Microelectronics.load_netlist(netlist(p)); Microelectronics.simulate(:op); end
            @test isapprox(Microelectronics.NgHerb.getrealvec("o1")[1] * u"V", a.VO; rtol=1e-4)
            q() do; Microelectronics.load_netlist(netlist(p)); ac(); end
            @test isapprox(mag("o1"), abs(a.A1); rtol=1e-4)

            p = problem(:ota_gain; seed); a = answers(p)
            q() do; Microelectronics.load_netlist(netlist(p)); ac(); end
            @test 1.0 <= mag("out") / a.Av <= 1.08          # level-1's (1 + λV_DS) raises g_m and r_o a little
        end
    end

    @testset "λ-factor CS problem agrees with simulation" begin
        q(f) = redirect_stdout(f, devnull)
        for seed in 1:10
            p = problem(:cs_lambda_bias; seed); a = answers(p)
            q() do; Microelectronics.load_netlist(netlist(p)); Microelectronics.simulate(:op); end
            @test isapprox(Microelectronics.NgHerb.getrealvec("out")[1] * u"V", a.VD; rtol=1e-5)
            q() do
                Microelectronics.load_netlist(netlist(p))
                Microelectronics.simulate(:ac; start=100u"Hz", stop=1u"kHz", steps=2)
            end
            @test isapprox(Microelectronics.NgHerb.getmagnitudevec("out")[1], abs(a.Av); rtol=1e-5)
        end
    end

    @testset "new circuits agree with simulation" begin
        q(f) = redirect_stdout(f, devnull)
        run!(net, args...; kw...) = q() do
            Microelectronics.load_netlist(net); Microelectronics.simulate(args...; kw...)
        end
        val(n) = only(Microelectronics.NgHerb.getrealvec(n))
        mag(n) = Microelectronics.NgHerb.getmagnitudevec(n)
        V(x) = ustrip(u"V", x)

        # Linear amplifier models and the band-pass amplifier
        for seed in 1:12
            p = problem(:voltage_amp_coupling; seed)
            run!(netlist(p), :ac; start=10u"Hz", stop=100u"Hz", steps=2)
            @test isapprox(mag("out")[1], answers(p).AvL; rtol=1e-4)
            p = problem(:bandpass_amplifier; seed); a = answers(p)
            run!(netlist(p), :ac; start=0.1u"Hz", stop=1u"GHz", steps=50)
            f = Microelectronics.NgHerb.getrealvec("frequency"); g = 20log10.(mag("out")); pk = maximum(g)
            @test isapprox(pk, a.Am; atol=0.1)
            lo, hi = f[findfirst(>=(pk - 3.0103), g)], f[findlast(>=(pk - 3.0103), g)]
            @test isapprox(lo, ustrip(u"Hz", a.fL); rtol=0.06)
            @test isapprox(hi, ustrip(u"Hz", a.fH); rtol=0.06)
        end

        # MOSFET stages: bias without λ in the hand analysis, so allow for the difference
        for seed in 1:12
            p = problem(:cs_degeneration_bypass; seed); a = answers(p)
            run!(netlist(p), :op); @test isapprox(val("out"), V(a.VOUT); rtol=0.15)
            run!(netlist(p), :ac; start=1u"μHz", stop=1u"MHz", steps=2)
            @test isapprox(mag("out")[1], -a.Alow; rtol=0.15)
            @test isapprox(mag("out")[end], -a.Ahigh; rtol=0.15)
            p = problem(:cg_stage; seed); a = answers(p)
            run!(netlist(p), :ac; start=100u"Hz", stop=1u"kHz", steps=2)
            @test isapprox(mag("out")[1], a.Av; rtol=0.15)
        end

        # BJT bias
        for seed in 1:12
            p = problem(:bjt_four_resistor; seed); a = answers(p)
            run!(netlist(p), :op); @test isapprox(val("out"), V(a.VC); rtol=0.12)
        end

        # Netlists written here from the problem's own numbers, independently of its solution
        M = MicroelectronicsProblems
        rx(s, r) = parse(Float64, match(r, s)[1])
        T = M.TEMP_CARD
        for seed in 1:25
            p = problem(:rtl_inverter; seed); a = answers(p); s = p.statement
            n = occursin("The NMOS", s); VDD = rx(s, r"V_\{DD\}\$ = ([0-9]+(?:\.[0-9]+)?) V"); Vt = rx(s, r"V_\{th\}\$\|? = ([0-9]+(?:\.[0-9]+)?) V"); VIN = rx(s, r"v_\{IN\}\$ = ([0-9]+(?:\.[0-9]+)?) V")
            k = rx(s, r"k = ([0-9]+(?:\.[0-9]+)?) [μm]A") * (occursin(r"k = [0-9.]+ mA", s) ? 1e-3 : 1e-6); R = ustrip(u"Ω", resistance(s))
            net = "* rtl\nVDD vdd 0 $VDD\nVIN in 0 $VIN\n" * (n ? "R1 vdd out $R\nM1 out in 0 0 m1 W=1u L=1u\n.model m1 nmos level=1 vto=$Vt kp=$k\n" :
                                                              "R1 out 0 $R\nM1 out in vdd vdd m1 W=1u L=1u\n.model m1 pmos level=1 vto=-$Vt kp=$k\n") * ".end"
            run!(net, :op); @test isapprox(val("out"), V(a.vout); rtol=0.01, atol=2e-3)

            p = problem(:diode_test_point; seed); a = answers(p); s = p.statement
            V0 = rx(s, r"V_0\$ = ([0-9]+(?:\.[0-9]+)?) mV") / 1000; I0 = rx(s, r"I_0\$ = ([0-9]+(?:\.[0-9]+)?) [μm]A") * (occursin(r"I_0\$ = [0-9.]+ μA", s) ? 1e-6 : 1e-3); nn = rx(s, r"n = ([0-9]+(?:\.[0-9]+)?)"); VS = rx(s, r"v_\{IN\}\$ = ([0-9]+(?:\.[0-9]+)?) V")
            IS = I0 / (exp(V0 / (nn * 0.026)) - 1)
            run!("* d\nVIN in 0 $VS\nR1 in out $(ustrip(u"Ω", resistance(s)))\nD1 out 0 d1\n.model d1 D(IS=$IS N=$nn)\n$T\n.end", :op)
            @test isapprox(val("out"), V(a.VD); atol=2e-4)
        end
    end

    @testset "homework" begin
        M = MicroelectronicsProblems
        sh(x) = sprint(show, MIME"text/plain"(), x)
        mktempdir() do dir
            mk(; d=dir) = homework("HW03", [:rc_filter, :bode_extrapolation]; anumber="a01234567", dir=d)
            count_of(hw, w) = count(e -> e.what == w, hw.log)
            hw = mk(); p = hw[1]; a = answers(p.problem)
            @test hw.anumber == "A01234567"
            @test_throws ArgumentError answers(p)                       # locked until solved
            @test occursin("after you solve it", sh(solution(p)))
            @test occursin("- `fc`: with units", M.markdown(p)) && occursin("pick one: `:lowpass` or `:highpass`", M.markdown(p)) && occursin("Schematic. ", M.markdown(p))
            # none of these count as attempts
            check(p; fc=missing); check(p; fc=5); check(p; nosuch=3); check(p; kind=:neither); check(p; fc=NaN * u"Hz")
            @test M.progress(p).attempts == 0 && count_of(hw, :check) == 0 && count_of(hw, :slip) == 4
            # a wrong answer counts once, however often and in whatever units it is repeated
            check(p; fc=2a.fc, kind=a.kind)
            check(p; fc=uconvert(u"Hz", 2a.fc), kind=string(a.kind))
            @test M.progress(p).attempts == 1 && count_of(hw, :check) == 1
            @test occursin("✗", hw.log[end].note) && occursin("✓", hw.log[end].note)
            hint(p); hw[1]; hw[2]
            # restart: attempts, solved parts and the log are still there
            hw = mk(); p = hw[1]
            @test M.progress(p).attempts == 1 && :kind in M.progress(p).solved
            @test count_of(hw, :start) == 2 && count_of(hw, :open) == 2 && count_of(hw, :hint) == 1
            @test occursin("solved", sh(check(p; fc=a.fc, Vout=a.Vout, phase=a.phase)))
            s = scores(hw)
            @test (s.attempted, s.solved, s.problems, s.percent) == (1, 1, 2, 50.0)
            check(p; fc=3a.fc)
            @test M.progress(p).attempts == 2                           # already solved: no longer counted
            @test occursin("Solution", sh(solution(p)))
            @test occursin("Asked for a hint", sh(activity(hw)))
            @test !occursin("homework-log", sh(s))                      # hidden from plain-text display
            # the notebook carries the record: a lost or damaged progress file is recovered from it
            write(joinpath(dir, "HW03.ipynb"), "{\"text\": \"" * sprint(show, MIME"text/markdown"(), s) * "\"}")
            rm(hw.file)
            @test M.progress(mk()[1]).attempts == 2
            write(hw.file, "garbage [[")
            hw = @test_logs (:warn,) mk()
            @test M.progress(hw[1]).attempts == 2 && isfile(hw.file * ".damaged")
            # someone else's notebook is not used
            @test M.progress(homework("HW03", [:rc_filter]; anumber="A11111111", dir)[1]).attempts == 0
        end

        # Which cells count as the student's own calculations
        @test M.own_work("R = 5u\"kΩ\"  # guess\nR/2") == M.own_work("R = 5u\"kΩ\"\n\n R/2") != ""
        for c in ("import Pkg\nPkg.add(\"Microelectronics\")", "p1 = hw[1]", "# Your work for problem 1", "check(p1;\n  fc = 3u\"Hz\",\n)", "hint(p1)", "q = practice(p1)", "scores(hw)", "activity(hw)", "p1",
                  "ANUMBER = \"A1\"\nusing Microelectronics\nhw = homework(\"HW03\", [:a])")
            @test M.own_work(c) == ""
        end
        @test M.own_work("fc = 1/(2π*R*C)\ncheck(p1; fc)") != ""

        # The instructor's review: one student who worked, one notebook filled in at one go
        mktempdir() do dir
            t0 = DateTime(2027, 1, 25, 10); ids = [:rc_filter, :bode_extrapolation]
            set = assignment("HW03"; term="S27", key=M.assignment_key("HW03", "S27", ids), problems=ids)
            function student(anumber, minutes, work)
                hw = homework(set; anumber, dir=nothing); empty!(hw.log); t = t0
                add(dt, w, id=:none, note="") = push!(hw.log, M.Event(t += Second(round(Int, 60dt)), w, id, note))
                add(0, :start, :none, "jupyter")
                for p in hw
                    a = answers(p.problem)
                    for i in 1:work; add(minutes / (work + 1), :work, :none, "$(p.number)$i"); end
                    check(p; pairs(a)...); pop!(hw.log)
                    add(minutes / (work + 1), :check, p.problem.id, "all ✓")
                end
                write(joinpath(dir, "$anumber.ipynb"), sprint(show, MIME"text/markdown"(), scores(hw)))
            end
            student("A00000001", 20, 4); student("A00000002", 0.1, 0); student("A00000005", 20, 4)
            write(joinpath(dir, "blank.ipynb"), "{}")
            # a notebook with an easier list of problems
            write(joinpath(dir, "A00000003.ipynb"), sprint(show, MIME"text/markdown"(), scores(homework("HW03", ids[1:1]; anumber="A00000003", dir=nothing))))
            # and one with an easier list and a matching key
            easy = assignment("HW03"; term="S27", key=M.assignment_key("HW03", "S27", ids[1:1]), problems=ids[1:1])
            write(joinpath(dir, "A00000004.ipynb"), sprint(show, MIME"text/markdown"(), scores(homework(easy; anumber="A00000004", dir=nothing))))
            csv = joinpath(dir, "r.csv"); v = review_homework(dir; csv)
            one(a) = only(r for r in v.rows if r.anumber == a)
            @test isempty(one("A00000001").notes) && one("A00000001").cells == 8 && one("A00000001").minutes ≈ 40
            @test length(one("A00000002").notes) == 2 && one("A00000002").percent == 100
            @test occursin("no activity log", only(one("?").notes))
            @test any(contains("list of problems"), one("A00000003").notes)
            @test one("A00000004").notes == ["the list of problems differs from the rest of the class"]
            @test length(readlines(csv)) == 7
        end
        @test_throws ArgumentError homework("HW", [:rc_filter]; anumber="A00000000", dir=nothing)
        @test_throws ArgumentError homework("HW", [:rc_filter]; anumber="A123", dir=nothing)
        # Seeds must never change: a student's numbers depend on them
        @test homework_seed("A01234567", "HW03", :rc_filter) == 863346240
        @test length(unique(homework_seed("A0123456$i", "HW03", :rc_filter) for i in 0:9)) == 10
        # A changed list of problems is caught
        @test_throws "was changed" assignment("HW03"; term="S27", key=M.assignment_key("HW03", "S27", [:rc_filter]), problems=[:rc_filter, :clamp])
        # Answer names in the homework don't clash with Julia's own names
        toml = M.TOML.parsefile(joinpath(@__DIR__, "..", "homework", "schedule.toml"))
        words = Symbol.(split("abstract baremodule begin break catch const continue do else elseif end export finally for function global if import in isa let local macro module mutable outer primitive quote return struct try type using where while"))
        for h in toml["homework"], id in Symbol.(h["problems"]), (k, _) in problem(id; seed=1).answers
            @test !(k in words) && !Base.isexported(Base, k)
        end
        # Every student gets the same kinds of answers in the same units, so one notebook fits all
        for id in keys(CATALOG)
            kinds = unique([[(k, a isa Numeric ? unit(a.value) : a.options) for (k, a) in problem(id; seed).answers] for seed in 1:20])
            @test length(kinds) == 1
        end
    end

    @testset "one problem at a time" begin
        M = MicroelectronicsProblems
        W = Module(:Notebook); put(x) = Core.eval(W, x); val(n) = Base.invokelatest(getglobal, W, n)
        put(:(ANUMBER = "A1"))
        w = M.Workspace(W)
        M.switch!(w, 1); put(:(R1 = 5)); put(:(par(a, b) = a * b / (a + b)))
        M.switch!(w, 2)
        @test val(:R1) isa M.VariableFromAnotherProblem && occursin("problem 1", string(val(:R1)))
        @test_throws MethodError val(:R1) * 2
        @test val(:ANUMBER) == "A1" && val(:par) isa Function       # shared by every problem
        put(:(R1 = 7)); put(:(C = 1))
        M.switch!(w, 1)
        @test val(:R1) == 5 && val(:C) isa M.VariableFromAnotherProblem
        M.switch!(w, 2)
        @test val(:R1) == 7 && val(:C) == 1
        M.switch!(w, 2)                                             # opening it again changes nothing
        @test val(:R1) == 7
    end

    @testset "answers with meanings" begin
        M = MicroelectronicsProblems
        for id in keys(M.CATALOG)
            p = problem(id; seed=3)
            isempty(p.symbols) || @test Set(keys(p.symbols)) == Set(first.(p.answers))
        end
        hw = homework("HW02", [:nonlinear_gain, :thermistor_linearization]; anumber="A00000001", dir=nothing)
        @test occursin("| `dV` | **input dynamic range**", M.markdown(hw[1]))
        @test occursin("`1.0u\"kΩ/K\"`", M.markdown(hw[2])) && occursin("| `dV` |", M.markdown(hw[2].problem))
        # the thermistor answers fit together, and agree with numerical derivatives
        for seed in 1:20
            p = problem(:thermistor_linearization; seed); a = answers(p)
            text = replace(p.statement, "\$" => "")             # R_0 = 5.0 kΩ, …
            given(name) = (m = match(Regex("\\Q$name\\E = ([\\d.]+) (kΩ|Ω|V)"), text); parse(Float64, m[1]) * uparse(m[2]))
            R0, R1, VDD = given("R_0"), given("R_1"), given("V_{DD}")
            B = parse(Float64, match(r"B = (\d+) K", p.statement)[1]) * u"K"
            RT(T) = R0 * exp(-B * (1 / 300u"K" - 1 / T)); v(T) = VDD * RT(T) / (RT(T) + R1)
            h = 0.01u"K"; slope(f) = (f(300u"K" + h) - f(300u"K" - h)) / 2h
            @test a.V0 ≈ v(300u"K") && isapprox(a.dRdT, slope(RT); rtol=1e-4) && isapprox(a.dvdT, slope(v); rtol=1e-4)
            @test a.RT ≈ R0 + a.dRdT * (a.dV / a.dvdT)
        end
    end

    @testset "units look the same on every computer" begin
        # Unitful writes exponents differently on a Mac
        M = MicroelectronicsProblems
        for fancy in ("true", "false")
            withenv("UNITFUL_FANCY_EXPONENTS" => fancy) do
                @test M.unitstr(u"μA/V^2") == "μA/V²" && M.unitstr(u"cm^2/(V*s)") == "cm²/(V·s)"
                @test M.unitstr(u"cm^-3") == "cm⁻³" && M.unitstr(u"V/cm") == "V/cm" && M.unitstr(u"s^-1") == "s⁻¹"
                @test M.unitcode(1.0u"μA/V^2") == "μA/V^2" && uparse(M.unitcode(1.0u"μA/V^2")) == u"μA/V^2"
                @test M.tidystring(200.0u"μA/V^2") == "200.0 μA/V²"
            end
        end
    end

    @testset "tidy units" begin
        t = MicroelectronicsProblems.tidystring
        I = 5u"V" / 2u"kΩ"
        @test t(I) == "2.5 mA" && t(1u"V" / 1u"kΩ") == "1.0 mA"
        @test t(uconvert(u"V", 500u"mV")) == "0.5 V"                # not 1//2 V
        @test t(uconvert(u"μA", I)) == "2500.0 μA"                  # a unit the student chose stays
        @test t(1.5u"kΩ" * 10u"nF") == "15.0 μs"
        @test t(1 / (15.0u"μs")) == "66667.0 s⁻¹"                   # could be rad/s, so not called Hz
        @test t(uconvert(u"kHz", 1 / (15.0u"μs"))) == "66.667 kHz"
        @test t(100.0u"rad/s") == "100.0 rad/s" && t(6.0u"rad" / 1u"ms") == "6.0 krad/s"
        @test t(1u"V" / 20u"mV") == "50.0"
        @test t(2 * 100u"μA" / 0.2u"V") == "1.0 mS" && t(200u"μA/V^2") == "200 μA/V²"
        @test t(0.1u"V" + 0.2u"V") == "0.3 V" && t(0u"V" / 1u"kΩ") == "0.0 A"
        @test t(1e16u"cm^-3") == "1.0e16 cm⁻³" && t(3) == "3" && t("text") == "text"
        @test tidy(I) == I && unit(tidy(I)) == u"mA"
        @test !MicroelectronicsProblems.TidyUnits.TIDY[]                     # Unitful's display is untouched until a notebook asks
        z = (3 + 4im) * 1u"V" / 2u"kΩ"
        @test t(z) == "(1.5 + 2.0im) mA" && t((1 + 2im) * 1u"V" / 1u"mV") == "1000.0 + 2000.0im"
        # turning the display on and off
        plain(x) = Base.invokelatest(repr, MIME"text/plain"(), x)
        before = plain.((I, z, [I, I]))
        show_tidy_units()
        @test plain(I) == "2.5 mA" && Base.invokelatest(string, I) == "2.5 mA"
        @test plain([I, 2I]) == "2-element Vector:\n 2.5 mA\n 5.0 mA"
        show_tidy_units(false)
        @test plain.((I, z, [I, I])) == before
        r = @results I gain = I * 2u"kΩ" / 5u"mV"
        @test occursin("| gain | 1000.0 |", sprint(show, MIME"text/markdown"(), r))
    end
end
