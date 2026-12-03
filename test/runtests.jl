using MicroelectronicsProblems, Test, Unitful
using MicroelectronicsProblems: CATALOG, Numeric, Choice, markdown, judge
import Microelectronics

const SEEDS = 1:60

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
            m = match(r"V_\{GS\}\$ = ([0-9.]+) V, \$V_\{DS\}\$ = ([0-9.]+) V", p.statement)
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
end
