# ───────────────────────── MOSFET circuits, in the textbook's notation ─────────────────────────
# Textbook chapter 5, first half: RTL inverters in every region, small-signal parameters,
# pass transistors, transmission gates and static CMOS logic. The textbook writes the
# square law as i_D = ½k·V_OV²(1 + λ|v_DS|). (The older topics write K_n for k.)

topic!(:mosfet_circuits, "MOSFET inverters, switches and logic")

const KVALUES = [100, 200, 250, 300, 400, 500, 600, 800, 1000]
kval(rng) = pick(rng, KVALUES) * u"μA/V^2"
vthval(rng) = V(pick(rng, [0.4, 0.45, 0.5, 0.55, 0.6, 0.7]))
uA(x) = uconvert(u"μA", x)
gmof(k, ID) = uconvert(u"mS", sqrt(2k * ID))
roof(λ, ID) = uconvert(u"kΩ", 1 / (λ * ID))
"Bias current of a square-law device with gate drive Vx = V_G − V_th and source resistor R."
degen_ID(k, R, Vx) = uconvert(u"μA", (((-1 + sqrt(1 + 2 * ustrip(NoUnits, k * R * Vx))) / (ustrip(u"Ω", R) * sqrt(2 * ustrip(u"A/V^2", k))))^2) * u"A")

const NRTL_ART = """
            vdd
             |
             R1
             |
             *---out
             |
   in-------|N1
             |
            gnd
"""
const PRTL_ART = """
            vdd
             |
   in-------|P1
             |
             *---out
             |
             R1
             |
            gnd
"""
register!(:rtl_inverter, :mosfet_circuits, "RTL inverter: region and output voltage") do rng
    local n, VDD, Vth, k, R, VIN, VOV, vds, region, edge
    want = pick(rng, [:saturation, :saturation, :triode, :triode, :cutoff])
    for _ in 1:20000
        n = rand(rng, Bool); VDD = pick(rng, [3.3, 5.0, 6.0]); Vth = ustrip(u"V", vthval(rng)); k = kval(rng); R = resistor(rng, 2.2e3, 100e3)
        VIN = stepped(rng, 0.0, VDD, 0.1); VOV = round((n ? VIN : VDD - VIN) - Vth; digits=4); a = ustrip(u"V^-1", R * k)
        edge = (-1 + sqrt(1 + 2a * VDD)) / a
        region = VOV <= 0 ? :cutoff : VOV < edge ? :saturation : :triode
        vds = VOV <= 0 ? VDD : region == :saturation ? VDD - a * VOV^2 / 2 : ((1 + a * VOV) - sqrt((1 + a * VOV)^2 - 2a * VDD)) / a
        region == want && (want == :cutoff ? VOV < -0.05 : VOV > 0.15) && abs(VOV - edge) > 0.1 && (want != :saturation || VDD - vds > 0.2) && break
    end
    vo = n ? vds : VDD - vds; ID = uA(V(VDD - vds) / R); s = n ? "" : "|"; satv = VDD - ustrip(u"V^-1", R * k) * max(VOV, 0)^2 / 2
    t = n ? "NMOS" : "PMOS"
    (statement = """The $t RTL inverter below has \$V_{DD}\$ = $(VDD) V, \$R_1\$ = $(fmt(R)), k = $(fmt(k)), $(n ? "" : "|")\$V_{th}\$$(n ? "" : "|") = $(Vth) V and λ = 0. The input is \$v_{IN}\$ = $(fmtnum(VIN)) V. Which region is the transistor in (`:cutoff`, `:saturation` or `:triode`)? Find
     \$v_{OUT}\$ and the magnitude of the drain current. (Give 0 with units if there is no current.)""",
     answers = (region = Choice(region, [:cutoff, :saturation, :triode]),
                vout = Numeric(V(vo); rtol=0.02, atol=0.002u"V", errors=region == :triode && satv > 0.05 ? [V(n ? satv : VDD - satv) => "that uses the saturation equation, but it gives |\$v_{DS}\$| < \$V_{OV}\$, a contradiction."] : region == :cutoff ? [] : n ? [] : [V(vds) => "that's |\$v_{DS}\$|, measured down from \$V_{DD}\$."]),
                ID = Numeric(ID; rtol=0.02, atol=0.01u"μA")),
     hints = ["$(n ? "\$V_{OV}\$ = \$v_{IN}\$ − \$V_{th}\$" : "\$V_{OV}\$ = \$V_{DD}\$ − \$v_{IN}\$ − |\$V_{th}\$|"). If it is negative, the device is off.",
              "Assume saturation, find |\$v_{DS}\$| = \$V_{DD}\$ − ½\$R_1kV_{OV}^2\$, and check whether it is larger than \$V_{OV}\$.",
              "If not, solve the triode quadratic: ½\$R_1kv_{DS}^2\$ − (1 + \$R_1kV_{OV}\$)|\$v_{DS}\$| + \$V_{DD}\$ = 0, and take the smaller root."],
     solution = region == :cutoff ? """\$V_{OV}\$ = $(fmtnum(VOV)) V < 0: the device is off, no current flows in \$R_1\$, and \$v_{OUT}\$ = $(fmtnum(vo)) V.""" :
         """\$V_{OV}\$ = $(fmtnum(VOV)) V. Assuming saturation gives |\$v_{DS}\$| = $(fmtnum(satv)) V, which is $(region == :saturation ? "larger than \$V_{OV}\$, so the assumption holds" : "less than \$V_{OV}\$, so the device is really in triode; the quadratic gives |\$v_{DS}\$| = $(fmtnum(vds)) V").
         Then \$v_{OUT}\$ = $(fmtnum(vo)) V and \$I_D\$ = $(fmt(ID)).""",
     figure = showfig(n ? NRTL_ART : PRTL_ART, Dict("R1" => R)),
     comment = "Assume a region, solve, check. The check is not optional: the square law happily returns an answer even when it doesn't apply.")
end

register!(:mosfet_small_signal, :mosfet_circuits, "Small-signal parameters of a MOSFET") do rng
    k = kval(rng); λ = pick(rng, [0.02, 0.04, 0.05, 0.08, 0.1]) * u"V^-1"; Vth = vthval(rng); VOV = V(pick(rng, [0.1, 0.15, 0.2, 0.25, 0.3, 0.4, 0.5])); vgs = pick(rng, [1, 2, 5]) * u"mV"
    ID = uA(k * VOV^2 / 2); gm = uconvert(u"mS", k * VOV); ro = roof(λ, ID); A = ustrip(NoUnits, gm * ro); id = uA(gm * vgs); m = pick(rng, [4, 9, 16])
    (statement = """An NMOS device in saturation has k = $(fmt(k)), \$V_{th}\$ = $(fmt(Vth)), λ = $(fmt(λ)) and \$V_{GS}\$ = $(fmt(Vth + VOV)). Find its bias current (ignoring λ), \$g_m\$, \$r_o\$ and the intrinsic gain \$g_mr_o\$. If the bias current is raised by a factor of $(m), what does the intrinsic gain become?""",
     answers = (ID = Numeric(ID; rtol=0.02, errors=[2ID => "don't forget the ½ in the square law."]), gm = Numeric(gm; rtol=0.02, errors=[gm / 2 => "\$g_m\$ is the derivative of ½k\$V_{OV}^2\$: k\$V_{OV}\$."]), ro = Numeric(ro; rtol=0.02),
                gain = Numeric(A; rtol=0.03), gain_new = Numeric(A / sqrt(m); rtol=0.03, errors=[A / m => "\$g_m\$ rises too, as √\$I_D\$.", A * sqrt(m) => "\$r_o\$ falls faster than \$g_m\$ rises."])),
     hints = ["\$V_{OV}\$ = \$V_{GS}\$ − \$V_{th}\$ and \$I_D\$ = ½k\$V_{OV}^2\$.", "\$g_m\$ = k\$V_{OV}\$ = √(2k\$I_D\$) and \$r_o\$ = 1/(λ\$I_D\$).", "\$g_mr_o\$ = √(2k/\$I_D\$)/λ."],
     solution = """\$V_{OV}\$ = $(fmt(VOV)), \$I_D\$ = $(fmt(ID)), \$g_m\$ = $(fmt(gm)), \$r_o\$ = $(fmt(ro)) and \$g_mr_o\$ = $(fmtnum(A)) V/V. The gain goes as 1/√\$I_D\$, so it falls by √$(m) to $(fmtnum(A / sqrt(m))) V/V. (A $(fmt(vgs)) gate signal would produce \$i_d\$ = $(fmt(id)).)""",
     comment = "Intrinsic gain is the most a single transistor can give. It also equals 2/(λ\$V_{OV}\$): small overdrive, large gain.")
end

register!(:parameters_from_data, :mosfet_circuits, "Find a MOSFET's parameters from measurements") do rng
    k = pick(rng, [200, 300, 400, 500, 600, 800]); Vt = pick(rng, [0.4, 0.45, 0.5, 0.55, 0.6, 0.65, 0.7]); λ = pick(rng, [0.03, 0.05, 0.08, 0.1])
    g1 = round(Vt + pick(rng, [0.3, 0.35, 0.4]); digits=2); g2 = round(g1 + pick(rng, [0.3, 0.4, 0.5]); digits=2); d1 = pick(rng, [1.5, 2.0]); d2 = pick(rng, [3.5, 4.0, 5.0])
    i(g, d) = round(k / 2 * (g - Vt)^2 * (1 + λ * d); sigdigits=4)          # μA
    a, b, c = i(g1, d1), i(g2, d1), i(g2, d2)
    s = sqrt(b / a); vt = (s * g1 - g2) / (s - 1); r = c / b; lam = (r - 1) / (d2 - r * d1); kk = 2b / ((g2 - vt)^2 * (1 + lam * d1)); k0 = 2b / (g2 - vt)^2
    (statement = """An NMOS transistor was measured at three operating points, all in saturation:

     | Point | \$V_{GS}\$ (V) | \$V_{DS}\$ (V) | \$I_D\$ (μA) |
     |:--|--:|--:|--:|
     | A | $(g1) | $(d1) | $(a) |
     | B | $(g2) | $(d1) | $(b) |
     | C | $(g2) | $(d2) | $(c) |

     Assume \$I_D\$ = ½k(\$V_{GS}\$ − \$V_{th}\$)²(1 + λ\$V_{DS}\$). Find the threshold voltage \$V_{th}\$, the channel-length modulation parameter λ, and k.""",
     answers = (Vth = Numeric(V(vt); rtol=0.0, atol=0.01u"V"), lambda = Numeric(lam * u"V^-1"; rtol=0.05), k = Numeric(kk * u"μA/V^2"; rtol=0.02, errors=[k0 * u"μA/V^2" => "include the factor (1 + λ\$V_{DS}\$)."])),
     hints = ["Compare A with B: they have the same \$V_{DS}\$, so λ cancels in the ratio of the currents. Take the square root: √(\$I_B\$/\$I_A\$) = (\$V_{GS,B}\$ − \$V_{th}\$)/(\$V_{GS,A}\$ − \$V_{th}\$).",
              "Compare B with C: they have the same \$V_{GS}\$, so \$I_C\$/\$I_B\$ = (1 + λ\$V_{DS,C}\$)/(1 + λ\$V_{DS,B}\$).", "Then put any one point into the full equation to get k."],
     solution = """√(\$I_B\$/\$I_A\$) = $(fmtnum(s, 4)), so \$V_{th}\$ = ($(fmtnum(s, 4)) × $(g1) − $(g2))/($(fmtnum(s, 4)) − 1) = $(fmtnum(vt)) V. \$I_C\$/\$I_B\$ = $(fmtnum(r, 4)), so λ = ($(fmtnum(r, 4)) − 1)/($(d2) − $(fmtnum(r, 4)) × $(d1)) = $(fmtnum(lam)) V⁻¹.
     Point B then gives k = 2\$I_B\$/((\$V_{GS}\$ − \$V_{th}\$)²(1 + λ\$V_{DS}\$)) = $(fmtnum(kk)) μA/V².""",
     comment = "Change one thing at a time, and each ratio of measurements isolates one parameter. This is how you will characterize real transistors in the lab.")
end

register!(:pass_transistor, :mosfet_circuits, "Pull-up and pull-down with one transistor") do rng
    VDD = pick(rng, [1.8, 2.5, 3.3, 5.0]); Vt = pick(rng, [0.4, 0.5, 0.6, 0.7]); n = rand(rng, Bool); k = pick(rng, [100, 200, 500]) * u"μA/V^2"; C = pick(rng, [10, 20, 50, 100]) * u"fF"
    up = pick(rng, [true, true, false]); up = n ? up : !up                    # favor the degraded case
    v1 = n ? (up ? VDD - Vt : 0.0) : (up ? VDD : Vt); full = n ? !up : up; v0 = up ? 0.0 : VDD
    VOV0 = VDD - Vt; I0 = uA(k * V(VOV0)^2 / 2); mode = full ? :triode : :cutoff

    (statement = """$(n ? "An NMOS" : "A PMOS") switch (k = $(fmt(k)), threshold magnitude $(Vt) V) connects a small capacitor to $(up ? "the supply" : "ground"), in a circuit with \$V_{DD}\$ = $(VDD) V. The capacitor starts at $(v0) V, and the switch is turned on by driving its gate to $(n ? "\$V_{DD}\$" : "0 V"). Find the
     current at the instant the switch turns on, and the final capacitor voltage. When the voltage stops changing, is the device `:triode` (fully on), or has it reached `:cutoff`? If the switch degrades the logic level, which device should be used in its place, `:nmos` or `:pmos` (answer with the device to use for this job)?""",
     answers = (I0 = Numeric(I0; rtol=0.02), Vfinal = Numeric(V(v1); rtol=0.01, atol=0.005u"V", errors=full ? [] : [V(up ? VDD : 0.0) => "$(n ? "an NMOS needs \$V_{GS}\$ > \$V_{th}\$ to conduct, and here its source is the capacitor, which is rising." : "a PMOS needs \$V_{SG}\$ > |\$V_{th}\$| to conduct, and here its source is the capacitor, which is falling.")"]),
                ends_in = Choice(mode, [:triode, :cutoff]), use = Choice(up ? :pmos : :nmos, [:nmos, :pmos])),
     hints = ["Which terminal is the source? For an NMOS it is the lower voltage; for a PMOS the higher.", "At turn-on, the overdrive is \$V_{DD}\$ − |\$V_{th}\$| and |\$v_{DS}\$| = \$V_{DD}\$, so the device starts in saturation.", "The capacitor stops charging when either |\$v_{DS}\$| or \$V_{OV}\$ reaches zero. Which happens first?"],
     solution = """At turn-on \$V_{OV}\$ = $(VDD) − $(Vt) = $(fmtnum(VOV0)) V in saturation, so the current is ½k\$V_{OV}^2\$ = $(fmt(I0)). $(full ? "The source is fixed at the supply, so the overdrive stays large, the device enters triode, and the capacitor goes all the way to $(fmtnum(v1)) V." :
         "Here the capacitor is the source, so the overdrive shrinks as the voltage moves, and the device cuts off with the capacitor at $(fmtnum(v1)) V.") The right device to pull $(up ? "up is a PMOS" : "down is an NMOS").""",
     comment = "NMOS pulls down well and PMOS pulls up well. That is why static CMOS puts PMOS on top and NMOS below, and why a transmission gate uses both.")
end

register!(:transmission_gate, :mosfet_circuits, "Transmission gate and track-and-hold") do rng
    VDD = pick(rng, [3.3, 5.0]); kn = pick(rng, [200, 400, 500, 800]) * u"μA/V^2"; kp = kn / pick(rng, [2, 2.5]); Vt = pick(rng, [0.4, 0.5, 0.6]); vin = pick(rng, [x for x in 0.2:0.1:VDD if Vt + 0.3 <= x <= VDD - Vt - 0.3])
    C = pick(rng, [10, 22, 47, 100, 220]) * u"pF"; rn = uconvert(u"kΩ", 1 / (kn * V(VDD - vin - Vt))); rp = uconvert(u"kΩ", 1 / (kp * V(vin - Vt))); r = par(rn, rp); τ = uconvert(u"ns", r * C); N = pick(rng, [8, 10, 12]); ts = uconvert(u"ns", N * log(2) * τ)
    (statement = """A transmission gate has \$k_n\$ = $(fmt(kn)), \$k_p\$ = $(fmt(kp)), \$V_{thn}\$ = |\$V_{thp}\$| = $(Vt) V, and gate signals of 0 and \$V_{DD}\$ = $(VDD) V. It is the switch of a track-and-hold circuit with C = $(fmt(C)). For a small signal around \$v_{IN}\$ = $(fmtnum(vin)) V, find the ON resistance of each device and of the
     gate as a whole, and the 10–90% rise time. How long must the tracking phase last for the error to settle below 1 part in \$2^{$(N)}\$?""",
     answers = (ron_n = Numeric(rn; rtol=0.02, errors=[uconvert(u"kΩ", 1 / (kn * V(VDD - Vt))) => "that's the minimum, for a source at 0 V. Here the source is at \$v_{IN}\$."]), ron_p = Numeric(rp; rtol=0.02, errors=[uconvert(u"kΩ", 1 / (kp * V(VDD - Vt))) => "that's the minimum, for a source at \$V_{DD}\$. Here the source is at \$v_{IN}\$."]),
                ron = Numeric(r; rtol=0.02), trise = Numeric(uconvert(u"ns", 2.2τ); rtol=0.03, errors=[τ => "the 10–90% rise time is 2.2 time constants."]), tsettle = Numeric(ts; rtol=0.03)),
     hints = ["Near \$v_{DS}\$ = 0, \$r_{ON}\$ = 1/(k\$V_{OV}\$).", "NMOS: \$V_{OV}\$ = \$V_{DD}\$ − \$v_{IN}\$ − \$V_{thn}\$. PMOS: \$V_{OV}\$ = \$v_{IN}\$ − |\$V_{thp}\$|. The two are in parallel.", "Settling: \$e^{-t/τ}\$ = \$2^{-$(N)}\$, so t = $(N) ln 2 · τ."],
     solution = """\$r_{ON,n}\$ = $(fmt(rn)), \$r_{ON,p}\$ = $(fmt(rp)); in parallel $(fmt(r)). τ = \$r_{ON}C\$ = $(fmt(τ)), so \$t_r\$ = 2.2τ = $(fmt(uconvert(u"ns", 2.2τ))), and settling takes $(N) ln 2 · τ = $(fmtnum(N * log(2)))τ = $(fmt(ts)).""",
     comment = "As \$v_{IN}\$ rises the NMOS weakens and the PMOS takes over, so the parallel resistance stays fairly flat. A single transistor can't do that.")
end

# (F in words, F as a function, devices in the pull-down network, output inverter needed, question about the pull-up network)
const LOGIC = [
    ("F = NOT(A·B + C)", (a, b, c, d) -> !((a && b) || c), 3, false, "A and B", :parallel, 3),
    ("F = NOT((A + B)·C)", (a, b, c, d) -> !((a || b) && c), 3, false, "A and B", :series, 3),
    ("F = NOT(A·B + C·D)", (a, b, c, d) -> !((a && b) || (c && d)), 4, false, "C and D", :parallel, 4),
    ("F = NOT((A + B)·(C + D))", (a, b, c, d) -> !((a || b) && (c || d)), 4, false, "C and D", :series, 4),
    ("F = NOT(A·(B + C·D))", (a, b, c, d) -> !(a && (b || (c && d))), 4, false, "C and D", :parallel, 4),
    ("F = A·(B + C·D)", (a, b, c, d) -> a && (b || (c && d)), 4, true, "C and D", :parallel, 4),
    ("F = A + B·(C + D)", (a, b, c, d) -> a || (b && (c || d)), 4, true, "C and D", :series, 4),
    ("F = A·B·C", (a, b, c, d) -> a && b && c, 3, true, "A and B", :parallel, 3),
    ("F = (A + B)·C", (a, b, c, d) -> (a || b) && c, 3, true, "A and B", :series, 3),
]
register!(:cmos_logic, :mosfet_circuits, "Static CMOS logic") do rng
    (txt, f, m, inv, pair, pun, nin) = pick(rng, LOGIC); names = ["A", "B", "C", "D"][1:nin]
    x = rand(rng, Bool, 4); x2 = copy(x); for _ in 1:100
        x2 = rand(rng, Bool, 4); f(x2...) != f(x...) && break
    end
    b(v) = v ? 1 : 0; list(v) = join(("$(names[i]) = $(b(v[i]))" for i in 1:nin), ", "); cnt = 2m + (inv ? 2 : 0); on = inv ? f(x...) : !f(x...); rest = pun == :series ? :parallel : :series
    (statement = """The logic function $(txt) is built as one static CMOS gate, with an output inverter only if it is needed. (A dot is AND, a plus is OR.) How many transistors does it take in total? In the PMOS pull-up network, are the devices driven by $(pair) in `:series` or in `:parallel` with each other? For the inputs $(list(x)),
     find the value of F (0 or 1), and say whether the pull-*down* network of the gate itself is `:on` or `:off`. Then find F for $(list(x2)).""",
     answers = (transistors = Numeric(cnt; rtol=0.0, atol=0.1, errors=inv ? [2m => "static CMOS gates invert, so this function needs an output inverter as well."] : [2m + 2 => "this function is already inverting, so no inverter is needed.", m => "each input drives one NMOS *and* one PMOS."]),
                PUN = Choice(pun, [:series, :parallel]; explain=Dict(rest => "that's the pull-down network. The pull-up network is its dual: series becomes parallel, and parallel becomes series.")),
                F1 = Numeric(b(f(x...)); rtol=0.0, atol=0.1), PDN = Choice(on ? :on : :off, [:on, :off]), F2 = Numeric(b(f(x2...)); rtol=0.0, atol=0.1)),
     hints = ["In the NMOS network, AND is a series stack and OR is a parallel connection. The PMOS network is the dual.", "A static CMOS gate always inverts. If F is not of the form NOT(…), build NOT(F) and add an inverter.", "The pull-down network conducts when the expression inside the NOT is 1."],
     solution = """$(m) inputs need $(m) NMOS and $(m) PMOS devices$(inv ? ", plus 2 for the inverter" : ""): $(cnt) transistors. In the pull-up network, $(pair) are in $(pun). For the first inputs F = $(b(f(x...))) and the pull-down network is $(on ? "on" : "off"). For the second, F = $(b(f(x2...))).""",
     comment = "Exactly one of the two networks conducts for every input. That is why static CMOS draws almost no current except while it switches.")
end
