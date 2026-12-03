# ───────────────────────── amplifiers with an abstract device ─────────────────────────
# Amplifier analysis without a specific transistor model: a FET-like three-terminal device
# whose drain current is a sigmoid of its gate-source voltage,
#
#     i_D = I_max σ((v_GS − V_0)/V_s) (1 + v_DS/V_A),    σ(x) = 1/(1 + e^(−x)).
#
# Students derive g_m and r_o from the definition (∂i_D/∂v_GS, (∂i_D/∂v_DS)⁻¹), bias it
# analytically or by iteration, and reuse the usual small-signal results. In netlists the
# device is an ngspice behavioral current source, drawn with a MOSFET symbol.

topic!(:abstract_devices, "Amplifiers with an abstract (sigmoid) device")

σ(x) = 1 / (1 + exp(-x))
logit(y) = log(y / (1 - y))

struct SigmoidDevice
    Imax::typeof(1.0u"mA")
    V0::typeof(1.0u"V")
    Vs::typeof(1.0u"mV")
    VA::Union{Nothing,typeof(1.0u"V")}
end
function sigmoid_device(rng; VA=false)
    SigmoidDevice(pick(rng, [0.5, 1.0, 2.0, 5.0]) * u"mA", stepped(rng, 0.5, 1.5, 0.1) * u"V",
                  pick(rng, [40, 50, 75, 100, 150, 200]) * u"mV",
                  VA ? pick(rng, [20.0, 30.0, 50.0, 100.0]) * u"V" : nothing)
end
"Drain current, ignoring the v_DS factor."
current(d::SigmoidDevice, vgs) = uconvert(u"mA", d.Imax * σ((vgs - d.V0) / d.Vs))
"g_m of the v_GS factor alone at current I (multiply by (1 + v_DS/V_A) if that factor applies)."
transconductance(d::SigmoidDevice, I) = uconvert(u"mS", I * (1 - I / d.Imax) / d.Vs)

function device_note(d::SigmoidDevice)
    va = d.VA === nothing ? "" : " (1 + \$v_{DS}\$/\$V_A\$)"
    """The device is FET-like: no gate current, and a drain current
    \$i_D\$ = \$I_{max}\$ σ((\$v_{GS}\$ − \$V_0\$)/\$V_s\$)$va with σ(x) = 1/(1 + \$e^{-x}\$), where \$I_{max}\$ = $(fmt(d.Imax)),
    \$V_0\$ = $(fmt(d.V0)), \$V_s\$ = $(fmt(d.Vs))$(d.VA === nothing ? "" : " and \$V_A\$ = $(fmt(d.VA))"). It has no triode region: the
    model holds while \$v_{DS}\$ stays above about 0.5 V."""
end

"Drain current set by the gate voltage `VG` with source resistance `RS` (I = f(V_G − I R_S)), by bisection."
function degenerated_current(d::SigmoidDevice, VG, RS)
    lo, hi = 0.0u"mA", uconvert(u"mA", d.Imax)
    for _ in 1:200
        mid = (lo + hi) / 2
        current(d, VG - mid * RS) > mid ? (lo = mid) : (hi = mid)
    end
    (lo + hi) / 2
end

# The abstract device as a SPICE subcircuit, for problem netlists and students' own.
const SIGMOID_FET_SUBCKT = """
    * Abstract FET-like device: i_D = imax*sigmoid((v_GS-v0)/vs)*(1+v_DS/va), no gate current
    .subckt sigmoid_fet d g s imax=1m v0=1 vs=0.1 va=1e12
    B1 d s I={imax}/(1+exp(-(V(g,s)-{v0})/{vs}))*(1+V(d,s)/{va})
    .ends sigmoid_fet"""

"""
    sigmoid_fet_subckt()

SPICE text of the subcircuit `sigmoid_fet`, the abstract FET-like device of the
`:abstract_devices` problems: \$i_D\$ = `imax`·σ((\$v_{GS}\$ − `v0`)/`vs`)(1 + \$v_{DS}\$/`va`), no gate
current. Terminals `d g s`; parameters `imax`, `v0`, `vs` and `va` (default: no \$v_{DS}\$
dependence). Interpolate it into your own netlist:

```julia
net = \"\"\"* my test
\$(sigmoid_fet_subckt())
VDD vdd 0 DC 5
RD vdd out 10k
X1 out g 0 sigmoid_fet imax=2m v0=1 vs=50m va=50
VG g 0 DC 1 AC 1
.end\"\"\"
load_netlist(net); simulate(:op)
```
"""
sigmoid_fet_subckt() = dedent(SIGMOID_FET_SUBCKT)

"A netlist from a drawing with the MOSFET N1 replaced by subcircuit `name` (whose SPICE text is `text`) with `params`."
function subckt_netlist(art, elements, name, text, params; kw...)
    n = mos_netlist(art, merge(elements, Dict("N1" => NMOS1)); kw...)
    n = replace(n, r"^MN1 (\S+) (\S+) (\S+) \S+ nmos1.*$"m => SubstitutionString("XN1 \\1 \\2 \\3 $name $params"))
    n = replace(n, r"^\.model nmos1.*\n"m => "")
    k = findfirst('\n', n)
    # tight tolerances, so finite differences of simulated currents are clean
    n[1:k] * text * "\n.options reltol=1e-6 abstol=1e-15\n" * n[k+1:end]
end
sigmoid_params(d::SigmoidDevice) = "imax=$(ustrip(u"A", d.Imax)) v0=$(ustrip(u"V", d.V0)) vs=$(ustrip(u"V", d.Vs))" *
                                   (d.VA === nothing ? "" : " va=$(ustrip(u"V", d.VA))")
device_netlist(art, elements, d::SigmoidDevice; VDD) = subckt_netlist(art, elements, "sigmoid_fet", sigmoid_fet_subckt(), sigmoid_params(d); VDD)

sig_hint() = "σ'(x) = σ(x)(1 − σ(x)), so \$g_m\$ = ∂\$i_D\$/∂\$v_{GS}\$ = \$I_D\$(1 − \$I_D\$/\$I_{max}\$)/\$V_s\$."
iter_hint() = """A few lines of Julia solve it: start from a bracket \$I\$ ∈ (0, \$I_{max}\$) and bisect on
f(I) = \$I_{max}\$ σ((\$V_G\$ − I\$R_S\$ − \$V_0\$)/\$V_s\$) − I, or use simple fixed-point iteration (it converges when \$g_m R_S\$ < 1)."""

register!(:sigmoid_bias_point, :abstract_devices, "Bias point and transconductance from the definition") do rng
    d = sigmoid_device(rng)
    frac = pick(rng, [0.1, 0.2, 0.25, 0.3, 0.4, 0.6, 0.7, 0.75, 0.8, 0.9])
    I = frac * d.Imax
    VGS = uconvert(u"V", d.V0 + d.Vs * logit(frac))
    gm = transconductance(d, I)
    (statement = """$(device_note(d))
     What gate-source voltage biases it at \$I_D\$ = $(fmt(uconvert(u"mA", I))), and what is its transconductance
     \$g_m\$ = ∂\$i_D\$/∂\$v_{GS}\$ there?""",
     answers = (VGS = Numeric(VGS; rtol=0.005),
                gm = Numeric(gm; rtol=0.02, errors=[uconvert(u"mS", d.Imax / (4d.Vs)) => "that's the peak \$g_m\$, at \$I_D\$ = \$I_{max}\$/2; evaluate the derivative at this bias.",
                                                   uconvert(u"mS", I / d.Vs) => "close to the exponential tail's \$I_D\$/\$V_s\$, but the sigmoid's derivative has a factor (1 − \$I_D\$/\$I_{max}\$)."])),
     hints = ["Invert the sigmoid: if y = σ(x) then x = ln(y/(1 − y)).", sig_hint()],
     solution = """With y = \$I_D\$/\$I_{max}\$ = $(frac), \$V_{GS}\$ = \$V_0\$ + \$V_s\$ ln(y/(1 − y)) = $(fmt(VGS)).
     Differentiating, \$g_m\$ = \$I_D\$(1 − y)/\$V_s\$ = $(fmt(gm)).""",
     comment = """Well below \$V_0\$ the sigmoid is an exponential (like a BJT or a MOSFET in weak inversion) with
     \$g_m\$ ≈ \$I_D\$/\$V_s\$; near \$I_{max}\$ it saturates and \$g_m\$ collapses.""")
end

register!(:sigmoid_gm_peak, :abstract_devices, "Where the transconductance peaks") do rng
    d = sigmoid_device(rng)
    gmax = uconvert(u"mS", d.Imax / (4d.Vs))
    width = uconvert(u"mV", 2d.Vs * log((1 + 1 / sqrt(2)) / (1 - 1 / sqrt(2))))
    (statement = """$(device_note(d))
     At what \$V_{GS}\$ is \$g_m\$ largest, what is that peak \$g_m\$, and over how wide a range of \$V_{GS}\$ does \$g_m\$ stay
     above half its peak?""",
     answers = (VGS = Numeric(d.V0; rtol=0.005), gm_max = Numeric(gmax; rtol=0.02),
                width = Numeric(width; rtol=0.02, errors=[width / 2 => "that's one side; the range extends equally on both sides of \$V_0\$."])),
     hints = [sig_hint(), "σ(1 − σ) peaks at σ = ½.",
              "Half the peak: σ(1 − σ) = 1/8, so σ = (1 ± 1/√2)/2. Convert both back to \$V_{GS}\$."],
     solution = """σ(1 − σ) peaks at σ = ½, i.e. \$V_{GS}\$ = \$V_0\$ = $(fmt(d.V0)), where \$g_m\$ = \$I_{max}\$/(4\$V_s\$) = $(fmt(gmax)).
     Half of that needs σ = (1 ± 1/√2)/2, at \$V_0\$ ± \$V_s\$ ln((1 + 1/√2)/(1 − 1/√2)) = \$V_0\$ ± 1.76\$V_s\$: a width of
     3.53\$V_s\$ = $(fmt(width)).""",
     comment = "The bias for the most \$g_m\$ is also where the transfer curve is most linear, since \$g_m\$ is flat at its peak.")
end

register!(:sigmoid_cs_amplifier, :abstract_devices, "Common-source stage with output resistance") do rng
    local d, VDD, VG, RD, a, I, VD
    for _ in 1:5000
        d = sigmoid_device(rng; VA=true)
        VDD = pick(rng, [5.0, 9.0, 12.0]) * u"V"
        VG = d.V0 + pick(rng, [-2, -1.5, -1, -0.5, 0, 0.5, 1]) * d.Vs
        RD = resistor(rng, 1e3, 47e3)
        a = current(d, VG)
        I = uconvert(u"mA", a * (1 + VDD / d.VA) / (1 + a * RD / d.VA))
        VD = uconvert(u"V", VDD - I * RD)
        1u"V" < VD < VDD - 1u"V" && break
    end
    gm = uconvert(u"mS", transconductance(d, a) * (1 + VD / d.VA))
    ro = uconvert(u"kΩ", d.VA / a)
    Av = uconvert(NoUnits, -gm * (RD * ro / (RD + ro)))
    (statement = """$(device_note(d))
     It is used as a common-source amplifier (below) with \$V_{DD}\$ = $(fmt(VDD)), \$R_D\$ = $(fmt(RD)) and the gate biased at
     \$V_G\$ = $(fmt(VG)). Find the bias current, the drain voltage, \$g_m\$, \$r_o\$ = (∂\$i_D\$/∂\$v_{DS}\$)⁻¹ and the gain \$v_{out}\$/\$v_g\$.""",
     answers = (ID = Numeric(I; rtol=0.01, errors=[a => "include the (1 + \$v_{DS}\$/\$V_A\$) factor: \$v_{DS}\$ = \$V_{DD}\$ − \$I_D R_D\$."]),
                VD = Numeric(VD; rtol=0.01), gm = Numeric(gm; rtol=0.02), ro = Numeric(ro; rtol=0.02, errors=[uconvert(u"kΩ", d.VA / I) => "∂\$i_D\$/∂\$v_{DS}\$ = \$I_{max}\$σ/\$V_A\$, so \$r_o\$ = \$V_A\$/(\$I_{max}\$σ); the usual \$V_A/I_D\$ is close but not exact here."]),
                Av = Numeric(Av; rtol=0.02, errors=[uconvert(NoUnits, -gm * RD) => "\$r_o\$ is in parallel with \$R_D\$."])),
     hints = ["Let a = \$I_{max}\$σ((\$V_G\$ − \$V_0\$)/\$V_s\$). Then \$I_D\$ = a(1 + (\$V_{DD}\$ − \$I_D R_D\$)/\$V_A\$) is linear in \$I_D\$.",
              sig_hint() * " Here it gets the extra factor (1 + \$V_{DS}\$/\$V_A\$).",
              "\$r_o\$ = 1/(∂\$i_D\$/∂\$v_{DS}\$) = \$V_A\$/a; the gain is −\$g_m\$(\$R_D\$ ∥ \$r_o\$).",
              "Check by simulation: `load_netlist(netlist(p)); simulate(:op)` and `simulate(:ac; start=100u\"Hz\", stop=1u\"kHz\", steps=2)`."],
     solution = """a = $(fmt(a)); \$I_D\$ = a(1 + \$V_{DD}\$/\$V_A\$)/(1 + a\$R_D\$/\$V_A\$) = $(fmt(I)), so \$V_D\$ = $(fmt(VD)).
     \$g_m\$ = a(1 − σ)(1 + \$V_D\$/\$V_A\$)/\$V_s\$ = $(fmt(gm)); \$r_o\$ = \$V_A\$/a = $(fmt(ro)); \$A_v\$ = −\$g_m\$(\$R_D\$ ∥ \$r_o\$) = $(fmtnum(Av)).""",
     figure = showfig(CS_ART, Dict("RD" => RD, "Vg" => "", "N1" => "")),
     netlist = device_netlist(CS_ART, Dict("RD" => RD, "Vg" => gate_source(VG)), d; VDD),
     comment = "Nothing here depended on the device being a MOSFET: bias, \$g_m\$ and \$r_o\$ come straight from the definition of \$i_D\$.")
end

register!(:sigmoid_degenerated, :abstract_devices, "Degenerated stage: bias by iteration") do rng
    local d, VDD, VG, RD, RS, I, VD
    for _ in 1:5000
        d = sigmoid_device(rng)
        VDD = pick(rng, [5.0, 9.0, 12.0]) * u"V"
        RS = resistor(rng, 100, 4.7e3)
        VG = d.V0 + stepped(rng, 0.2, 3.0, 0.1) * u"V"
        RD = resistor(rng, 1e3, 47e3)
        I = degenerated_current(d, VG, RS)
        VD = uconvert(u"V", VDD - I * RD)
        0.1 < I / d.Imax < 0.9 && transconductance(d, I) * RD / (1 + transconductance(d, I) * RS) >= 2 && VD - I * RS > 1u"V" && VD < VDD - 1u"V" && break
    end
    VS = uconvert(u"V", I * RS); gm = transconductance(d, I)
    Av = uconvert(NoUnits, -gm * RD / (1 + gm * RS))
    (statement = """$(device_note(d))
     It is used in the degenerated common-source stage below: \$V_{DD}\$ = $(fmt(VDD)), \$V_G\$ = $(fmt(VG)), \$R_D\$ = $(fmt(RD)) and
     \$R_S\$ = $(fmt(RS)). Find the bias current (iterate, or solve numerically), the source voltage, \$g_m\$ and the gain \$v_{out}\$/\$v_g\$.""",
     answers = (ID = Numeric(I; rtol=0.01, errors=[current(d, VG) => "the source sits at \$I_D R_S\$, so \$v_{GS}\$ = \$V_G\$ − \$I_D R_S\$."]),
                VS = Numeric(VS; rtol=0.01), gm = Numeric(gm; rtol=0.02),
                Av = Numeric(Av; rtol=0.02, errors=[uconvert(NoUnits, -gm * RD) => "degeneration divides the gain by 1 + \$g_m R_S\$."])),
     hints = ["\$I_D\$ = \$I_{max}\$σ((\$V_G\$ − \$I_D R_S\$ − \$V_0\$)/\$V_s\$) has \$I_D\$ on both sides and no closed form.", iter_hint(),
              sig_hint(), "\$A_v\$ = −\$g_m R_D\$/(1 + \$g_m R_S\$)."],
     solution = """Solving \$I_D\$ = \$I_{max}\$σ((\$V_G\$ − \$I_D R_S\$ − \$V_0\$)/\$V_s\$) numerically: \$I_D\$ = $(fmt(I)), so \$V_S\$ = $(fmt(VS))
     and \$v_{GS}\$ = $(fmt(uconvert(u"V", VG - VS))). \$g_m\$ = \$I_D\$(1 − \$I_D\$/\$I_{max}\$)/\$V_s\$ = $(fmt(gm)) (\$g_m R_S\$ = $(fmtnum(uconvert(NoUnits, gm * RS)))),
     so \$A_v\$ = −\$g_m R_D\$/(1 + \$g_m R_S\$) = $(fmtnum(Av)).""",
     figure = showfig(DEGEN_CS_ART, Dict("RD" => RD, "RS" => RS, "Vg" => "", "N1" => "")),
     netlist = device_netlist(DEGEN_CS_ART, Dict("RD" => RD, "RS" => RS, "Vg" => gate_source(VG)), d; VDD),
     comment = """When \$g_m R_S\$ > 1 plain fixed-point iteration (\$I\$ ← f(\$V_G\$ − \$I R_S\$)) oscillates and diverges: the
     same negative feedback that stabilizes the circuit's bias makes the naive iteration overshoot. Bisection or Newton always works.""")
end

register!(:sigmoid_follower, :abstract_devices, "Follower: bias, gain and output resistance") do rng
    local d, VDD, VG, RS, I
    for _ in 1:5000
        d = sigmoid_device(rng)
        VDD = pick(rng, [5.0, 9.0, 12.0]) * u"V"
        RS = resistor(rng, 1e3, 47e3)
        VG = d.V0 + stepped(rng, 0.5, 4.0, 0.25) * u"V"
        I = degenerated_current(d, VG, RS)
        0.05 < I / d.Imax < 0.95 && VDD - I * RS > 1u"V" && break
    end
    VS = uconvert(u"V", I * RS); gm = transconductance(d, I)
    Av = uconvert(NoUnits, gm * RS / (1 + gm * RS))
    Rout = uconvert(u"kΩ", 1 / (gm + 1 / RS))
    (statement = """$(device_note(d))
     It is used as a source follower (below): \$V_{DD}\$ = $(fmt(VDD)), \$V_G\$ = $(fmt(VG)) and \$R_S\$ = $(fmt(RS)). Find the output's DC level, the
     gain and the output resistance.""",
     answers = (VS = Numeric(VS; rtol=0.01), Av = Numeric(Av; rtol=0.01), Rout = Numeric(Rout; rtol=0.02, errors=[uconvert(u"kΩ", 1 / gm) => "1/\$g_m\$ is in parallel with \$R_S\$."])),
     hints = ["The bias is the same kind of equation as in a degenerated stage: \$I_D\$ = \$I_{max}\$σ((\$V_G\$ − \$I_D R_S\$ − \$V_0\$)/\$V_s\$).", iter_hint(),
              sig_hint(), "\$A_v\$ = \$g_m R_S\$/(1 + \$g_m R_S\$), \$R_{out}\$ = \$R_S\$ ∥ 1/\$g_m\$.",
              "Check by simulation: `load_netlist(netlist(p)); simulate(:op)` and `simulate(:ac; start=100u\"Hz\", stop=1u\"kHz\", steps=2)`."],
     solution = """Numerically, \$I_D\$ = $(fmt(I)) and \$V_S\$ = \$I_D R_S\$ = $(fmt(VS)). \$g_m\$ = $(fmt(gm)), so \$A_v\$ = $(fmtnum(Av)) and
     \$R_{out}\$ = \$R_S\$ ∥ 1/\$g_m\$ = $(fmt(Rout)).""",
     figure = showfig(SF_ART, Dict("RS" => RS, "Vg" => "", "N1" => "")),
     netlist = device_netlist(SF_ART, Dict("RS" => RS, "Vg" => gate_source(VG)), d; VDD),
     comment = """A sigmoid device makes a poor follower when biased near \$I_{max}\$: \$g_m\$ falls, so the gain drops and the
     output resistance rises. For a FET, the same happens in reverse near cutoff.""")
end

register!(:sigmoid_terminal_resistances, :abstract_devices, "Terminal resistances of a device with a control current") do rng
    d = sigmoid_device(rng; VA=true)
    β = pick(rng, [20, 50, 100, 200])
    frac = pick(rng, [0.1, 0.2, 0.3, 0.5, 0.7])
    I = frac * d.Imax
    gm = transconductance(d, I)
    rin = uconvert(u"kΩ", β / gm)
    ro = uconvert(u"kΩ", d.VA / I)
    RS = resistor(rng, 100, 2.2e3)
    rin_deg = uconvert(u"kΩ", rin + (β + 1) * RS)
    (statement = """A BJT-like abstract device has the sigmoid characteristic \$i_D\$ = \$I_{max}\$σ((\$v_{GS}\$ − \$V_0\$)/\$V_s\$)(1 + \$v_{DS}\$/\$V_A\$), σ(x) = 1/(1 + \$e^{-x}\$)
     (\$I_{max}\$ = $(fmt(d.Imax)), \$V_s\$ = $(fmt(d.Vs)), \$V_A\$ = $(fmt(d.VA))), and its gate draws a current \$i_G\$ = \$i_D\$/β with β = $β.
     It is biased at \$I_D\$ = $(fmt(uconvert(u"mA", I))) with \$v_{DS}\$ ≪ \$V_A\$. Find \$g_m\$, the small-signal resistance looking into the gate
     with the source grounded (\$r_{in}\$ = ∂\$v_{GS}\$/∂\$i_G\$), the output resistance \$r_o\$, and the resistance looking into the gate
     when the source has a resistor \$R_S\$ = $(fmt(RS)) to ground.""",
     answers = (gm = Numeric(gm; rtol=0.02), rin = Numeric(rin; rtol=0.02, errors=[uconvert(u"kΩ", 1 / gm) => "that's 1/\$g_m\$; the gate current is only 1/β of the drain current."]),
                ro = Numeric(ro; rtol=0.02),
                rin_deg = Numeric(rin_deg; rtol=0.02, errors=[uconvert(u"kΩ", rin + RS) => "\$R_S\$ carries gate and drain current, (β + 1)\$i_G\$, so it looks (β + 1) times larger from the gate.",
                                                             uconvert(u"kΩ", rin + β * RS) => "close: \$R_S\$ carries \$i_G\$ + \$i_D\$ = (β + 1)\$i_G\$."])),
     hints = [sig_hint(), "\$i_G\$ = \$i_D\$/β, so ∂\$i_G\$/∂\$v_{GS}\$ = \$g_m\$/β.", "With \$v_{DS}\$ ≪ \$V_A\$, ∂\$i_D\$/∂\$v_{DS}\$ ≈ \$I_D\$/\$V_A\$.",
              "With \$R_S\$: \$v_g\$ = \$i_g r_{in}\$ + (β + 1)\$i_g R_S\$."],
     solution = """\$g_m\$ = \$I_D\$(1 − \$I_D\$/\$I_{max}\$)/\$V_s\$ = $(fmt(gm)); \$r_{in}\$ = β/\$g_m\$ = $(fmt(rin)); \$r_o\$ = \$V_A\$/\$I_D\$ = $(fmt(ro));
     with \$R_S\$, \$r_{in}\$ + (β + 1)\$R_S\$ = $(fmt(rin_deg)).""",
     comment = "This is the hybrid-π model in disguise: with an exponential characteristic (\$I_D\$ ≪ \$I_{max}\$), \$r_{in}\$ is the BJT's \$r_π\$ = β\$V_s\$/\$I_C\$.")
end

register!(:sigmoid_extraction, :abstract_devices, "Extracting the model from measurements") do rng
    d = sigmoid_device(rng)
    f1, f2 = pick(rng, [(0.1, 0.5), (0.2, 0.6), (0.25, 0.75), (0.1, 0.9), (0.3, 0.8)])
    v1 = d.V0 + d.Vs * logit(f1); v2 = d.V0 + d.Vs * logit(f2)
    I1 = uconvert(u"mA", f1 * d.Imax); I2 = uconvert(u"mA", f2 * d.Imax)
    r(x) = round(ustrip(u"V", x), digits=3) * u"V"
    v1, v2 = r(v1), r(v2)
    Vs = uconvert(u"mV", (v2 - v1) / (logit(f2) - logit(f1)))
    V0 = uconvert(u"V", v1 - Vs * logit(f1))
    (statement = """A sigmoid device (\$i_D\$ = \$I_{max}\$σ((\$v_{GS}\$ − \$V_0\$)/\$V_s\$), no \$v_{DS}\$ dependence) saturates at
     \$I_{max}\$ = $(fmt(d.Imax)). It measures \$I_D\$ = $(fmt(I1)) at \$v_{GS}\$ = $(fmt(v1; sig=4)) and \$I_D\$ = $(fmt(I2)) at \$v_{GS}\$ = $(fmt(v2; sig=4)).
     Find \$V_s\$ and \$V_0\$.""",
     answers = (Vs = Numeric(Vs; rtol=0.01), V0 = Numeric(V0; rtol=0.005)),
     hints = ["Linearize: ln(\$I_D\$/(\$I_{max}\$ − \$I_D\$)) = (\$v_{GS}\$ − \$V_0\$)/\$V_s\$ is a straight line in \$v_{GS}\$.",
              "Its slope is 1/\$V_s\$ and it crosses zero at \$V_0\$."],
     solution = """Let L = ln(\$I_D\$/(\$I_{max}\$ − \$I_D\$)): $(fmtnum(logit(f1))) and $(fmtnum(logit(f2))). The slope gives
     \$V_s\$ = Δ\$v_{GS}\$/ΔL = $(fmt(Vs)), and L = 0 at \$V_0\$ = $(fmt(V0)).""",
     comment = "Plotting a transformed variable until the model becomes a straight line is the standard way to extract parameters, e.g. ln \$I_D\$ for a diode or √\$I_D\$ for a square-law MOSFET.")
end

# ── a device known only from measurements: finite differences and black-box simulation ──
# The hidden characteristic is the EKV interpolation between weak and strong inversion,
#     i_D = I_s ln²(1 + exp((v_GS − V_T)/(2nU_T))) (1 + λ v_DS),  I_s = 2n K U_T²,
# which students never see: they get a table of measurements or a black-box subcircuit.

struct HiddenDevice
    Is::typeof(1.0u"A"); VT::typeof(1.0u"V"); n::Float64; λ::typeof(1.0u"V^-1")
end
function hidden_device(rng; λ=true)
    K = stepped(rng, 200, 900, 10) * u"μA/V^2"; n = stepped(rng, 1.2, 1.6, 0.05)
    HiddenDevice(uconvert(u"A", 2n * K * UT^2), stepped(rng, 0.35, 0.8, 0.01) * u"V", n,
                 λ ? stepped(rng, 0.02, 0.1, 0.01) * u"V^-1" : 0.0u"V^-1")
end
ekv_x(d::HiddenDevice, vgs) = uconvert(NoUnits, (vgs - d.VT) / (2d.n * UT))
idrain(d::HiddenDevice, vgs, vds=0u"V") = uconvert(u"A", d.Is * log1p(exp(ekv_x(d, vgs)))^2 * (1 + d.λ * vds))
gm_true(d::HiddenDevice, vgs, vds) = uconvert(u"mS", d.Is * 2log1p(exp(ekv_x(d, vgs))) * σ(ekv_x(d, vgs)) / (2d.n * UT) * (1 + d.λ * vds))
ro_true(d::HiddenDevice, vgs) = uconvert(u"kΩ", 1 / (d.Is * log1p(exp(ekv_x(d, vgs)))^2 * d.λ))
function hidden_subcircuit(d::HiddenDevice)
    """
    * Black-box device (terminals d g s): measure it, don't read it
    .subckt blackbox_fet d g s
    B1 d s I=$(ustrip(u"A", d.Is))*pow(ln(1+exp((V(g,s)-$(ustrip(u"V", d.VT)))/$(2d.n * ustrip(u"V", UT)))),2)*(1+$(ustrip(u"V^-1", d.λ))*V(d,s))
    .ends blackbox_fet"""
end

"Round to 4 significant digits in a unit that suits the currents, and give that unit."
function table_unit(I)
    u = maximum(abs, I) < 1u"mA" ? u"μA" : u"mA"
    [round(ustrip(u, i); sigdigits=4) for i in I], u
end
md_table(head, rows) = "| " * join(head, " | ") * " |\n|" * repeat("--:|", length(head)) * "\n" *
                       join(("| " * join(r, " | ") * " |" for r in rows), "\n")
vstr(v) = string(round(ustrip(u"V", v); digits=4))

register!(:table_transconductance, :abstract_devices, "Transconductance by finite differences") do rng
    d = hidden_device(rng; λ=false)
    VB = d.VT + stepped(rng, -0.1, 0.4, 0.05) * u"V"
    h = pick(rng, [10, 20, 25, 50]) * u"mV"
    v = [VB + k * h for k in -2:2]
    I, u = table_unit([idrain(d, x) for x in v])
    hv = ustrip(u"V", h)
    gc = uconvert(u"mS", (I[4] - I[2]) / (2hv) * u / u"V")
    gf = uconvert(u"mS", (I[4] - I[3]) / hv * u / u"V")
    gb = uconvert(u"mS", (I[3] - I[2]) / hv * u / u"V")
    tab = md_table(["\$v_{GS}\$ (V)", "\$i_D\$ ($(u))"], [(vstr(x), string(i)) for (x, i) in zip(v, I)])
    (statement = """A new three-terminal device is known only from measurements. With its drain held at a fixed
     voltage, its drain current is:

     $tab

     Estimate its transconductance \$g_m\$ = d\$i_D\$/d\$v_{GS}\$ at \$v_{GS}\$ = $(vstr(VB)) V with a central difference (using the
     neighboring points) and with a forward difference. Which is the better estimate (`:central` or `:forward`)?""",
     answers = (gm_central = Numeric(gc; rtol=0.01, errors=[uconvert(u"mS", (I[5] - I[1]) / (4hv) * u / u"V") => "that's the central difference over ±2h; use the nearest neighbors (±h).",
                                                          2gc => "the points are 2h apart: divide by 2h."]),
                gm_forward = Numeric(gf; rtol=0.01, errors=[gb => "that's the backward difference; forward uses the point above."]),
                better = Choice(:central, [:central, :forward];
                                explain = Dict(:forward => "the forward difference has an error proportional to h (the curvature shifts it); the central difference's error is proportional to h², and the curvature cancels."))),
     hints = ["Central: \$g_m\$ ≈ (\$i_D\$(v + h) − \$i_D\$(v − h))/(2h). Forward: (\$i_D\$(v + h) − \$i_D\$(v))/h.",
              "Expand \$i_D\$ in a Taylor series around v: which estimate cancels the second-derivative term?"],
     solution = """Central: ($(I[4]) − $(I[2])) $(u)/(2 × $(fmt(h))) = $(fmt(gc)). Forward: ($(I[4]) − $(I[3])) $(u)/$(fmt(h)) = $(fmt(gf)).
     The central difference is better: the curvature term ½i''h² cancels between the two sides, leaving an error of order h².""",
     comment = """The forward and backward differences straddle the central one; their average *is* the central difference.
     Smaller steps reduce the truncation error, until measurement noise (here the 4-digit rounding) takes over.""")
end

register!(:table_amplifier, :abstract_devices, "Amplifier from measured characteristics") do rng
    local d, VGS, VDS, RD, h, vg, vd, Ig, Id, u, gm, ro
    for _ in 1:2000
        d = hidden_device(rng)
        VGS = d.VT + stepped(rng, 0.0, 0.5, 0.05) * u"V"
        VDS = pick(rng, [2.0, 3.0, 4.0, 5.0]) * u"V"
        h = pick(rng, [10, 20]) * u"mV"
        vg = [VGS - h, VGS, VGS + h]; vd = [VDS - 1u"V", VDS, VDS + 1u"V"]
        Iall, u = table_unit(vcat([idrain(d, x, VDS) for x in vg], [idrain(d, VGS, y) for y in vd]))
        Ig, Id = Iall[1:3], Iall[4:6]
        Id[3] > Id[1] && Ig[3] > Ig[1] && 10u"μA" < idrain(d, VGS, VDS) < 5u"mA" && break
    end
    gm = uconvert(u"mS", (Ig[3] - Ig[1]) / (2ustrip(u"V", h)) * u / u"V")
    ro = uconvert(u"kΩ", 2u"V" / ((Id[3] - Id[1]) * u))
    RD = resistor(rng, ustrip(u"Ω", ro) / 10, ustrip(u"Ω", ro) * 2)
    Av = uconvert(NoUnits, -gm * RD * ro / (RD + ro))
    A0 = uconvert(NoUnits, gm * ro)
    t1 = md_table(["\$v_{GS}\$ (V)", "\$i_D\$ ($(u))"], [(vstr(x), string(i)) for (x, i) in zip(vg, Ig)])
    t2 = md_table(["\$v_{DS}\$ (V)", "\$i_D\$ ($(u))"], [(vstr(y), string(i)) for (y, i) in zip(vd, Id)])
    (statement = """A device is characterized around the operating point \$V_{GS}\$ = $(vstr(VGS)) V, \$V_{DS}\$ = $(vstr(VDS)) V. With
     \$v_{DS}\$ = $(vstr(VDS)) V:

     $t1

     and with \$v_{GS}\$ = $(vstr(VGS)) V:

     $t2

     Find \$g_m\$, \$r_o\$ and the intrinsic gain \$g_m r_o\$ at this operating point, and the gain of a common-source stage that
     biases the device here with a drain resistor \$R_D\$ = $(fmt(RD)).""",
     answers = (gm = Numeric(gm; rtol=0.01), ro = Numeric(ro; rtol=0.01, errors=[2ro => "the \$v_{DS}\$ points are 2 V apart."]),
                A0 = Numeric(A0; rtol=0.02), Av = Numeric(Av; rtol=0.02, errors=[uconvert(NoUnits, -gm * RD) => "\$r_o\$ is in parallel with \$R_D\$.", -Av => "a common-source stage inverts."])),
     hints = ["\$g_m\$ ≈ Δ\$i_D\$/Δ\$v_{GS}\$ from the first table (central difference).",
              "\$r_o\$ = 1/(∂\$i_D\$/∂\$v_{DS}\$) ≈ Δ\$v_{DS}\$/Δ\$i_D\$ from the second.",
              "The small-signal model doesn't care what the device is: \$A_v\$ = −\$g_m\$(\$R_D\$ ∥ \$r_o\$)."],
     solution = """\$g_m\$ ≈ ($(Ig[3]) − $(Ig[1])) $(u)/$(fmt(2h)) = $(fmt(gm)); \$r_o\$ ≈ 2 V/($(Id[3]) − $(Id[1])) $(u) = $(fmt(ro)).
     \$g_m r_o\$ = $(fmtnum(A0)), and \$A_v\$ = −\$g_m\$(\$R_D\$ ∥ \$r_o\$) = $(fmtnum(Av)).""",
     comment = "Two small tables are all the small-signal model needs: \$g_m\$ and \$r_o\$ are just the partial derivatives at the operating point.")
end

register!(:table_bias, :abstract_devices, "Biasing from a table by interpolation") do rng
    local d, VG, RS, RD, v, I, u, k, VDD
    for _ in 1:2000
        d = hidden_device(rng; λ=false)
        step = 50u"mV"
        v0 = d.VT - 0.1u"V"
        v = [v0 + k * step for k in 0:9]
        I, u = table_unit([idrain(d, x) for x in v])
        RS = resistor(rng, 470, 10e3)
        VG = v0 + stepped(rng, 0.3, 2.0, 0.1) * u"V"
        line = [(VG - x) / RS for x in v]                     # the source resistor's current at each v_GS
        diff = [I[j] * u - line[j] for j in eachindex(v)]
        k = findfirst(j -> diff[j] < 0u"A" && diff[j+1] >= 0u"A", 1:length(v)-1)
        k === nothing || k < 2 || k > 7 || break
    end
    s = (I[k+1] - I[k]) * u / (v[k+1] - v[k])            # segment slope
    # on the segment, i = I_k + s(v − v_k) and i = (V_G − v)/R_S
    vb = uconvert(u"V", (VG - RS * (I[k] * u - s * v[k])) / (1 + RS * s))
    ib = uconvert(u"μA", (VG - vb) / RS)
    gm = uconvert(u"mS", s)
    Reff = ustrip(u"Ω", 1 / gm + RS)
    RD = resistor(rng, 2Reff, 20Reff)
    Av = uconvert(NoUnits, -gm * RD / (1 + gm * RS))
    tab = md_table(["\$v_{GS}\$ (V)", "\$i_D\$ ($(u))"], [(vstr(x), string(i)) for (x, i) in zip(v, I)])
    (statement = """A device (no gate current, and no \$v_{DS}\$ dependence) is known only from this table:

     $tab

     It is biased with \$V_G\$ = $(vstr(VG)) V at the gate and \$R_S\$ = $(fmt(RS)) from source to ground, with \$R_D\$ = $(fmt(RD)) in
     the drain. Treat the characteristic as straight between table points. Find the bias \$V_{GS}\$ and \$I_D\$, \$g_m\$ (the slope of the
     segment the bias lies on), and the gain \$v_d\$/\$v_g\$.""",
     answers = (VGS = Numeric(vb; rtol=0.005), ID = Numeric(ib; rtol=0.01), gm = Numeric(gm; rtol=0.01),
                Av = Numeric(Av; rtol=0.02, errors=[uconvert(NoUnits, -gm * RD) => "degeneration divides the gain by 1 + \$g_m R_S\$."])),
     hints = ["The bias must satisfy both \$i_D\$ = table(\$v_{GS}\$) and \$i_D\$ = (\$V_G\$ − \$v_{GS}\$)/\$R_S\$ (a load line). Tabulate the second next to the first and find where they cross.",
              "On the crossing segment, write i = \$I_k\$ + s(v − \$v_k\$) and solve it together with the load line.",
              "\$A_v\$ = −\$g_m R_D\$/(1 + \$g_m R_S\$)."],
     solution = """The load line (\$V_G\$ − v)/\$R_S\$ crosses the table between $(vstr(v[k])) V and $(vstr(v[k+1])) V, where the slope is
     s = $(fmt(gm)). Solving there gives \$V_{GS}\$ = $(fmt(vb)) and \$I_D\$ = $(fmt(ib)); with \$g_m\$ = s, \$A_v\$ = −\$g_m R_D\$/(1 + \$g_m R_S\$) = $(fmtnum(Av)).""",
     comment = "This is the graphical load-line method done numerically, and it works for any device you can measure.")
end

const BLACKBOX_ART = """
            +--@d-+
            |     |
      +-@g-|N1    VDS
      |     |     |
     VGS   gnd   gnd
      |
     gnd
"""

register!(:blackbox_characterize, :abstract_devices, "Characterize a black-box device by simulation") do rng
    d = hidden_device(rng)
    VGS = d.VT + stepped(rng, 0.1, 0.6, 0.05) * u"V"
    VDS = pick(rng, [2.0, 3.0, 5.0]) * u"V"
    gm = gm_true(d, VGS, VDS); ro = ro_true(d, VGS)
    ID = uconvert(u"μA", idrain(d, VGS, VDS))
    RD = resistor(rng, ustrip(u"Ω", ro) / 10, ustrip(u"Ω", ro))
    Av = uconvert(NoUnits, -gm * RD * ro / (RD + ro))
    net = subckt_netlist(BLACKBOX_ART, Dict("VGS" => VGS, "VDS" => VDS), "blackbox_fet", hidden_subcircuit(d), "")
    (statement = """`netlist(p)` holds a test bench for an unknown three-terminal device, the subcircuit `blackbox_fet`
     (terminals drain, gate, source; no gate current). Treat it as a black box: don't read its equation, measure it.
     At the operating point \$V_{GS}\$ = $(vstr(VGS)) V, \$V_{DS}\$ = $(vstr(VDS)) V, find \$I_D\$, \$g_m\$ and \$r_o\$, then predict the gain
     of a common-source stage that biases the device here with \$R_D\$ = $(fmt(RD)).""",
     answers = (ID = Numeric(ID; rtol=0.01), gm = Numeric(gm; rtol=0.03), ro = Numeric(ro; rtol=0.03),
                Av = Numeric(Av; rtol=0.04, errors=[uconvert(NoUnits, -gm * RD) => "\$r_o\$ is in parallel with \$R_D\$."])),
     hints = ["""Sweep the gate around the operating point and read the drain current:
     `load_netlist(netlist(p)); simulate(:dc; device="VGS", start=$(vstr(VGS - 0.02u"V"))u"V", stop=$(vstr(VGS + 0.02u"V"))u"V", step=1u"mV")`,
     then `vgs = node"g"` and `id = -source_current("VDS")`.""",
              "\$g_m\$ is the slope d\$i_D\$/d\$v_{GS}\$ at the operating point: take a central difference of neighboring points.",
              """For \$r_o\$, sweep the drain instead: `simulate(:dc; device="VDS", start=$(vstr(VDS - 0.5u"V"))u"V", stop=$(vstr(VDS + 0.5u"V"))u"V", step=0.1u"V")`,
     then `vds = node"d"` and `id = -source_current("VDS")`; \$r_o\$ = Δ\$v_{DS}\$/Δ\$i_D\$.""",
              "\$A_v\$ = −\$g_m\$(\$R_D\$ ∥ \$r_o\$)."],
     solution = """At the operating point \$I_D\$ = $(fmt(ID)). The gate sweep's slope gives \$g_m\$ = $(fmt(gm)), and the drain sweep's
     gives 1/\$r_o\$, \$r_o\$ = $(fmt(ro)). The stage's gain is −\$g_m\$(\$R_D\$ ∥ \$r_o\$) = $(fmtnum(Av)).""",
     figure = showfig(BLACKBOX_ART, Dict("VDS" => VDS, "VGS" => VGS, "N1" => "blackbox")),
     netlist = net,
     comment = """(The device is the EKV model, a smooth interpolation between weak and strong inversion — but you didn't need
     to know that.) Small-signal design only needs the operating point and two derivatives, whatever is inside the box.""")
end

# ── an abstract differential pair ──
# Two exponential (or sigmoid) devices sharing a tail current split it as
#     i_1 = I_T σ(v_d/V_s),  i_2 = I_T σ(−v_d/V_s),  i_1 − i_2 = I_T tanh(v_d/(2V_s)),
# with v_d = v_g1 − v_g2. The subcircuit holds the tail current inside.

const TANH_PAIR_SUBCKT = """
    * Abstract differential pair: tail current itail split as i1 - i2 = itail*tanh((v_g1-v_g2)/(2*vs))
    .subckt tanh_pair d1 d2 g1 g2 s itail=1m vs=50m
    B1 d1 s I={itail}/(1+exp(-V(g1,g2)/{vs}))
    B2 d2 s I={itail}/(1+exp(V(g1,g2)/{vs}))
    .ends tanh_pair"""

"""
    tanh_pair_subckt()

SPICE text of the subcircuit `tanh_pair`, the abstract differential pair of the
`:abstract_devices` problems. Its tail current `itail` (inside the subcircuit) splits between the
two drains as \$i_1\$ = `itail`·σ(\$v_d\$/`vs`) and \$i_2\$ = `itail`·σ(−\$v_d\$/`vs`), with \$v_d\$ = \$v_{g1}\$ − \$v_{g2}\$,
so \$i_1\$ − \$i_2\$ = `itail`·tanh(\$v_d\$/(2`vs`)). Terminals `d1 d2 g1 g2 s` (both drain currents return
through `s`); no gate current.

```julia
net = \"\"\"* my pair
\$(tanh_pair_subckt())
VDD vdd 0 DC 5
RD1 vdd o1 2k
RD2 vdd o2 2k
X1 o1 o2 in1 in2 0 tanh_pair itail=1m vs=50m
V1 in1 0 DC 0 AC 0.5
V2 in2 0 DC 0 AC 0.5 180
.end\"\"\"
```
"""
tanh_pair_subckt() = dedent(TANH_PAIR_SUBCKT)

const TANH_PAIR_ART = """
                                vdd       vdd
                                 |         |
                                 RD2       RD1
                                 |         |
  +--------[g1            d1]----)---------*--@o1
  |        [ X1/tanh_pair   ]    |
  |        [              d2]----*--@o2
 V1    +---[g2              ]
  |    |   [               s]--+
 gnd   V2                      |
       |                      gnd
      gnd
"""
tanh_pair_note(IT, Vs) = """The abstract differential pair below splits its tail current \$I_T\$ = $(fmt(IT)) between its drains as
\$i_1\$ = \$I_T\$σ(\$v_d\$/\$V_s\$) and \$i_2\$ = \$I_T\$σ(−\$v_d\$/\$V_s\$), with \$v_d\$ = \$v_{g1}\$ − \$v_{g2}\$, σ(x) = 1/(1 + \$e^{-x}\$) and
\$V_s\$ = $(fmt(Vs)). (Two exponential devices sharing a tail current behave exactly this way.)"""
tanh_pair_params() = (pick_IT = [0.1, 0.2, 0.5, 1.0, 2.0], pick_Vs = [26, 40, 50, 75, 100])
function tanh_pair_netlist(IT, Vs, RD, VDD)
    el = Dict("RD1" => RD, "RD2" => RD, "V1" => "DC 0 AC 0.5", "V2" => "DC 0 AC 0.5 180",
              "X1" => (model="tanh_pair", terminals=["d1", "d2", "g1", "g2", "s"],
                       itail=float(ustrip(u"A", IT)), vs=float(ustrip(u"V", Vs))))
    n = with_logger(NullLogger()) do
        spice_netlist(ascii_schematic(TANH_PAIR_ART); title="problem circuit", elements=el,
                      supplies=Dict("vdd" => ustrip(u"V", VDD)))
    end
    k = findfirst('\n', n)
    n[1:k] * tanh_pair_subckt() * "\n" * n[k+1:end]
end

register!(:tanh_pair_steering, :abstract_devices, "Abstract differential pair: transconductance and steering") do rng
    p = tanh_pair_params()
    IT = pick(rng, p.pick_IT) * u"mA"; Vs = pick(rng, p.pick_Vs) * u"mV"
    vd = uconvert(u"mV", pick(rng, [0.25, 0.5, 1.0, 2.0, 3.0]) * Vs)
    frac = pick(rng, [0.5, 0.8, 0.9, 0.99])
    Gm = uconvert(u"mS", IT / (2Vs))
    Δi = uconvert(u"mA", IT * tanh(vd / (2Vs)))
    vsteer = uconvert(u"mV", 2Vs * atanh(frac))
    (statement = """$(tanh_pair_note(IT, Vs))
     Find the pair's differential transconductance \$G_m\$ = d(\$i_1\$ − \$i_2\$)/d\$v_d\$ at \$v_d\$ = 0, the current difference
     \$i_1\$ − \$i_2\$ at \$v_d\$ = $(fmt(vd)), and the input \$v_d\$ at which \$i_1\$ − \$i_2\$ reaches $(round(Int, 100frac)) % of \$I_T\$.""",
     answers = (Gm = Numeric(Gm; rtol=0.02, errors=[2Gm => "that's \$I_T/V_s\$; tanh(\$v_d\$/(2\$V_s\$)) has slope 1/(2\$V_s\$) at 0.",
                                                    Gm / 2 => "that's the change of one drain current; the difference \$i_1\$ − \$i_2\$ changes twice as much."]),
                di = Numeric(Δi; rtol=0.02, errors=[uconvert(u"mA", Gm * vd) => "that's the linear estimate \$G_m v_d\$; use tanh."]),
                vd_steer = Numeric(vsteer; rtol=0.02)),
     hints = ["σ(x) − σ(−x) = tanh(x/2), so \$i_1\$ − \$i_2\$ = \$I_T\$ tanh(\$v_d\$/(2\$V_s\$)).",
              "d tanh(u)/du = 1 at u = 0.", "Invert: \$v_d\$ = 2\$V_s\$ atanh(fraction)."],
     solution = """\$i_1\$ − \$i_2\$ = \$I_T\$ tanh(\$v_d\$/(2\$V_s\$)), so \$G_m\$ = \$I_T\$/(2\$V_s\$) = $(fmt(Gm)). At \$v_d\$ = $(fmt(vd)): $(fmt(Δi)).
     Reaching $(round(Int, 100frac)) % takes \$v_d\$ = 2\$V_s\$ atanh($(frac)) = $(fmt(vsteer)).""",
     figure = showfig(TANH_PAIR_ART, Dict("RD1" => "", "RD2" => "", "V1" => "", "V2" => "")),
     comment = """The pair is linear only for |\$v_d\$| up to about \$V_s\$, and a few \$V_s\$ steer the whole tail current one way: a
     differential pair is an amplifier for small inputs and a current switch for large ones (as in ECL logic or a comparator).""")
end

register!(:tanh_pair_gain, :abstract_devices, "Abstract differential pair with resistive loads") do rng
    local IT, Vs, RD, VDD
    p = tanh_pair_params()
    for _ in 1:1000
        IT = pick(rng, p.pick_IT) * u"mA"; Vs = pick(rng, p.pick_Vs) * u"mV"
        VDD = pick(rng, [3.0, 5.0, 9.0, 12.0]) * u"V"
        RD = resistor(rng, 1e3, 100e3)
        VDD - IT * RD > 1u"V" && IT * RD / (2Vs) > 3 && break
    end
    Vcm = uconvert(u"V", VDD - IT * RD / 2)
    Ad = uconvert(NoUnits, -IT * RD / (2Vs))
    swing = uconvert(u"V", IT * RD)
    (statement = """$(tanh_pair_note(IT, Vs))
     Each drain has a load \$R_D\$ = $(fmt(RD)) to \$V_{DD}\$ = $(fmt(VDD)). Find the outputs' DC level at \$v_d\$ = 0, the
     differential gain \$A_d\$ = (\$v_{o1}\$ − \$v_{o2}\$)/\$v_d\$ (with its sign), the single-ended gain \$v_{o1}\$/\$v_d\$, and the largest
     possible differential output |\$v_{o1}\$ − \$v_{o2}\$| (with the tail fully steered).""",
     answers = (Vcm = Numeric(Vcm; rtol=0.01, errors=[uconvert(u"V", VDD - IT * RD) => "at balance each side carries half the tail current."]),
                Ad = Numeric(Ad; rtol=0.02, errors=[-Ad => "more current through \$R_{D1}\$ pulls \$v_{o1}\$ down: the gain from \$v_d\$ to \$v_{o1}\$ − \$v_{o2}\$ is negative."]),
                A1 = Numeric(Ad / 2; rtol=0.02, errors=[Ad => "a single output gets half of the differential swing."]),
                swing = Numeric(swing; rtol=0.02, errors=[swing / 2 => "fully steered, one side carries \$I_T\$ and the other none: the difference is \$I_T R_D\$."])),
     hints = ["\$v_{o1}\$ = \$V_{DD}\$ − \$i_1 R_D\$ and \$v_{o2}\$ = \$V_{DD}\$ − \$i_2 R_D\$, so \$v_{o1}\$ − \$v_{o2}\$ = −\$R_D\$(\$i_1\$ − \$i_2\$).",
              "Near balance \$i_1\$ − \$i_2\$ ≈ \$G_m v_d\$ with \$G_m\$ = \$I_T\$/(2\$V_s\$).",
              "Check by simulation: `load_netlist(netlist(p)); simulate(:ac; start=100u\"Hz\", stop=1u\"kHz\", steps=2)`. The sources apply +½ V and −½ V of AC, so \$v_d\$ has AC amplitude 1 V and `o1`'s magnitude is the single-ended gain."],
     solution = """At balance each drain carries \$I_T\$/2: \$V_{o}\$ = \$V_{DD}\$ − \$I_T R_D\$/2 = $(fmt(Vcm)). \$v_{o1}\$ − \$v_{o2}\$ = −\$R_D\$(\$i_1\$ − \$i_2\$),
     so \$A_d\$ = −\$R_D I_T\$/(2\$V_s\$) = $(fmtnum(Ad)) and \$v_{o1}\$/\$v_d\$ = $(fmtnum(Ad / 2)). Fully steered, |\$v_{o1}\$ − \$v_{o2}\$| = \$I_T R_D\$ = $(fmt(swing)).""",
     figure = showfig(TANH_PAIR_ART, Dict("RD1" => RD, "RD2" => RD, "V1" => "", "V2" => "")),
     netlist = tanh_pair_netlist(IT, Vs, RD, VDD),
     comment = """The gain is \$I_T R_D\$/(2\$V_s\$): the DC drop across one load (\$I_T R_D\$/2) divided by \$V_s\$. For a bipolar pair
     \$V_s\$ = \$U_T\$, which is why BJT pairs get so much gain from little headroom.""")
end

register!(:tanh_pair_linearity, :abstract_devices, "Abstract differential pair: linear input range") do rng
    p = tanh_pair_params()
    IT = pick(rng, p.pick_IT) * u"mA"; Vs = pick(rng, p.pick_Vs) * u"mV"
    err = pick(rng, [0.01, 0.02, 0.05, 0.1])
    lo, hi = 1e-6, 3.0                       # solve tanh(x)/x = 1 − err by bisection
    for _ in 1:200
        mid = (lo + hi) / 2
        tanh(mid) / mid > 1 - err ? (lo = mid) : (hi = mid)
    end
    x = (lo + hi) / 2
    vd = uconvert(u"mV", 2Vs * x)
    approx = uconvert(u"mV", 2Vs * sqrt(3err))
    (statement = """$(tanh_pair_note(IT, Vs))
     The linear estimate \$i_1\$ − \$i_2\$ ≈ \$G_m v_d\$ overstates the real current difference as \$v_d\$ grows. Up to what \$v_d\$ is
     the error at most $(round(Int, 100err)) %? (The equation has no closed-form solution: iterate, or solve it numerically.)""",
     answers = (vd = Numeric(vd; rtol=0.01, errors=[approx => "that's the series estimate tanh u ≈ u − u³/3; close, but solve the equation itself."]),),
     hints = ["With u = \$v_d\$/(2\$V_s\$), the real-to-linear ratio is tanh(u)/u. Solve tanh(u)/u = 1 − $(err).",
              "A first guess from tanh u ≈ u − u³/3: u ≈ √(3 × $(err)).",
              "Refine by bisection or Newton's method, e.g. in Julia: bisect on f(u) = tanh(u)/u − (1 − $(err))."],
     solution = """Solving tanh(u)/u = $(1 - err) gives u = $(fmtnum(x)), so \$v_d\$ = 2\$V_s\$u = $(fmt(vd)) (the series estimate gives $(fmt(approx))).""",
     comment = "Doubling \$V_s\$ (e.g. with emitter or source degeneration) doubles the linear range but halves \$G_m\$: linearity and gain trade off.")
end
