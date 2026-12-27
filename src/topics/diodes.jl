# ───────────────────────── forward-biased diodes ─────────────────────────
# From the "PN Junctions" lecture (forward bias): the law of the junction, the diode
# equation I_D = I_S (exp(V_D/U_T) − 1), and simple diode circuits. Circuit netlists use a
# diode model with only I_S (n = 1, no series resistance), so they match the hand analysis.

topic!(:diodes, "Forward-biased diodes")

diode_note(IS) = "Use \$I_S\$ = $(fmt(IS)) and \$U_T\$ = $(fmt(UT)) (ideality factor n = 1)."
diode_card(IS) = ".model dideal D(IS=$(ustrip(u"A", IS)) N=1 RS=0)"
"SPICE text of a drawing, with extra model cards."
function card_netlist(art, elements, cards...; VDD=nothing, VCC=nothing)
    sup = Dict{String,Any}(k => v for (k, v) in ("vdd" => VDD, "vcc" => VCC) if v !== nothing)
    n = with_logger(NullLogger()) do
        spice_netlist(ascii_schematic(art); title="problem circuit", elements, supplies=sup)
    end
    replace(n, r"^\.end"m => join(cards, "\n") * "\n.end")
end
# Room-temperature U_T as the simulator sees it: ngspice uses 27 °C unless told otherwise,
# so netlists set the temperature that makes kT/q = 26 mV.
const TEMP_CARD = ".options temp=$(round(ustrip(u"K", 0.026u"eV" / kB) - 273.15, digits=3)) tnom=$(round(ustrip(u"K", 0.026u"eV" / kB) - 273.15, digits=3))"
diode_scale(rng) = decade(rng, 1e-16, 1e-13) * u"A"
diode_V(ID, IS) = uconvert(u"V", UT * log(ID / IS + 1))

register!(:diode_current, :diodes, "Diode current from voltage") do rng
    IS = diode_scale(rng)
    VD = stepped(rng, 0.5, 0.8, 0.02) * u"V"
    ID = uconvert(u"mA", IS * (exp(VD / UT) - 1))
    (statement = """A silicon diode is forward biased at \$V_D\$ = $(fmt(VD)). Find its current. $(diode_note(IS))""",
     answers = (ID = Numeric(ID; rtol=0.05, errors=[uconvert(u"mA", IS * exp(VD / (UT * log(10)))) => "the exponential is base e: \$e^{V_D/U_T}\$, not \$10^{V_D/U_T}\$."]),),
     hints = ["\$I_D\$ = \$I_S\$(exp(\$V_D\$/\$U_T\$) − 1); in forward bias the −1 is negligible."],
     solution = """\$I_D\$ = \$I_S\$ exp(\$V_D\$/\$U_T\$) = $(fmt(IS)) × exp($(fmt(VD))/$(fmt(UT))) = $(fmt(ID)).""",
     comment = "The exponential is steep: about 18 mV more doubles the current, and 60 mV multiplies it by ten.")
end

register!(:diode_voltage, :diodes, "Diode voltage from current") do rng
    IS = diode_scale(rng)
    ID = decade(rng, 1e-5, 1e-2) * u"A"
    VD = diode_V(ID, IS)
    (statement = """What forward voltage does a diode need to carry $(fmt(ID))? $(diode_note(IS))""",
     answers = (VD = Numeric(VD; rtol=0.01, errors=[uconvert(u"V", UT * log10(ID / IS)) => "invert the exponential with the natural log, not log₁₀."]),),
     hints = ["Solve \$I_D\$ = \$I_S\$ exp(\$V_D\$/\$U_T\$) for \$V_D\$."],
     solution = """\$V_D\$ = \$U_T\$ ln(\$I_D\$/\$I_S\$) = $(fmt(UT)) × ln($(fmtnum(ustrip(NoUnits, ID / IS)))) = $(fmt(VD)).""",
     comment = "Because of the logarithm, \$V_D\$ barely changes over decades of current: that's why 0.6–0.7 V is a good first guess for a silicon diode.")
end

register!(:diode_decades, :diodes, "Voltage change per decade") do rng
    ratio = pick(rng, [2, 3, 5, 10, 20, 50, 100, 1000])
    up = rand(rng, Bool)
    ΔV = uconvert(u"mV", UT * log(ratio))
    (statement = """By how much must a forward-biased diode's voltage $(up ? "rise" : "fall") to
     $(up ? "multiply" : "divide") its current by $(ratio)? Give the magnitude. Use \$U_T\$ = $(fmt(UT)).""",
     answers = (dV = Numeric(ΔV; rtol=0.02, errors=[uconvert(u"mV", UT * log10(ratio)) => "use the natural log: ΔV = \$U_T\$ ln(ratio)."]),),
     hints = ["The ratio of two currents is exp(ΔV/\$U_T\$): \$I_S\$ cancels."],
     solution = """\$I_2\$/\$I_1\$ = exp(ΔV/\$U_T\$), so ΔV = \$U_T\$ ln $(ratio) = $(fmt(ΔV)).""",
     comment = "\$U_T\$ ln 10 ≈ 60 mV per decade is worth remembering. The same rule holds for a MOSFET in weak inversion, scaled by 1/κ.")
end

register!(:law_of_junction, :diodes, "Law of the junction") do rng
    NA = decade(rng, 1e15, 1e18) * u"cm^-3"
    VF = stepped(rng, 0.3, 0.7, 0.05) * u"V"
    n0 = uconvert(u"cm^-3", Si.ni^2 / NA)
    np = uconvert(u"cm^-3", n0 * exp(VF / UT))
    (statement = """The p side of a silicon junction is doped \$N_A\$ = $(fmt(NA)). With a forward bias
     \$V_F\$ = $(fmt(VF)), what is the minority electron concentration at the edge of the depletion region
     on the p side? How does that compare with its equilibrium value (give the ratio)? $(constants_note())""",
     answers = (np = Numeric(np; rtol=0.05), ratio = Numeric(exp(VF / UT); rtol=0.05)),
     hints = ["At equilibrium the p side has \$n_{p0}\$ = \$n_i^2/N_A\$.",
              "Forward bias raises the np product at the depletion edges: np = \$n_i^2\$ exp(\$V_F\$/\$U_T\$)."],
     solution = """At equilibrium \$n_{p0}\$ = \$n_i^2/N_A\$ = $(fmt(n0)). Forward bias multiplies it by exp(\$V_F\$/\$U_T\$) =
     $(fmtnum(exp(VF / UT))), so \$n_p\$ = $(fmt(np)).""",
     comment = "These injected minority carriers diffuse away from the junction; their diffusion is the diode's forward current.")
end

register!(:small_signal_resistance, :diodes, "Diode small-signal resistance") do rng
    ID = decade(rng, 1e-5, 1e-2; mantissas=(1, 2, 2.5, 5)) * u"A"
    rd = uconvert(u"Ω", UT / ID)
    (statement = """A diode is biased at \$I_D\$ = $(fmt(ID)). Find its small-signal resistance \$r_d\$ = (d\$I_D\$/d\$V_D\$)⁻¹.
     Use \$U_T\$ = $(fmt(UT)).""",
     answers = (rd = Numeric(rd; rtol=0.02),),
     hints = ["Differentiate \$I_D\$ = \$I_S\$ exp(\$V_D\$/\$U_T\$): the slope is \$I_D\$/\$U_T\$."],
     solution = """d\$I_D\$/d\$V_D\$ = \$I_D\$/\$U_T\$, so \$r_d\$ = \$U_T\$/\$I_D\$ = $(fmt(rd)).""",
     comment = "The same idea gives a MOSFET's or BJT's transconductance: the slope of an exponential is the current over \$U_T\$.")
end

const DIODE_R_ART = """
   +---R1---*--@vd
   |        |
   VS       D1v
   |        |
  gnd      gnd
"""

register!(:diode_resistor, :diodes, "Diode and resistor in series") do rng
    IS = diode_scale(rng)
    VS = pick(rng, [1.5, 2.0, 3.0, 5.0, 9.0, 12.0]) * u"V"
    R = resistor(rng, 470, 47e3)
    # solve V_S = I R + U_T ln(I/I_S + 1) by Newton's method
    I = (VS - 0.6u"V") / R
    for _ in 1:50
        I = max(I, 1e-12u"A")
        f = VS - I * R - diode_V(I, IS)
        I += f / (R + UT / (I + IS))
    end
    ID = uconvert(u"mA", I); VD = diode_V(I, IS)
    I07 = uconvert(u"mA", (VS - 0.7u"V") / R)
    (statement = """A source \$V_S\$ = $(fmt(VS)) drives a diode through R₁ = $(fmt(R)). Find the diode
     current and voltage. $(diode_note(IS))""",
     answers = (ID = Numeric(ID; rtol=0.02), VD = Numeric(VD; rtol=0.01)),
     hints = ["Two equations: \$I_D\$ = (\$V_S\$ − \$V_D\$)/R₁ and \$V_D\$ = \$U_T\$ ln(\$I_D\$/\$I_S\$).",
              "Iterate: guess \$V_D\$ = 0.7 V, compute \$I_D\$ from the resistor, then \$V_D\$ from the diode, and repeat; it converges in two or three rounds.",
              "Check by simulation: `load_netlist(netlist(p)); simulate(:op)`, then `node\"vd\"`."],
     solution = """Starting from \$V_D\$ = 0.7 V: \$I_D\$ = $(fmt(I07)). Iterating \$V_D\$ = \$U_T\$ ln(\$I_D\$/\$I_S\$) and
     \$I_D\$ = (\$V_S\$ − \$V_D\$)/R₁ settles at \$V_D\$ = $(fmt(VD)), \$I_D\$ = $(fmt(ID)).""",
     figure = showfig(DIODE_R_ART, Dict("R1" => R, "VS" => VS)),
     netlist = card_netlist(DIODE_R_ART, Dict("R1" => R, "VS" => VS, "D1" => "dideal"), diode_card(IS), TEMP_CARD),
     comment = "The iteration converges fast because the diode voltage is so insensitive to current.")
end

register!(:diode_model_choice, :diodes, "Which diode model?") do rng
    case = pick(rng, [(:constant_drop, "find the current in a 10 kΩ resistor fed from 12 V through a diode"),
                      (:exponential, "find how much the voltage across a diode changes when its current doubles"),
                      (:small_signal, "find the AC voltage across a diode biased at 1 mA when a 10 μA AC current is added"),
                      (:constant_drop, "estimate the output of a half-wave rectifier fed with a 20 V peak sine"),
                      (:exponential, "find the current in a diode connected straight across a 0.65 V supply"),
                      (:small_signal, "find the gain of a circuit where a 1 mV signal rides on a diode's bias")])
    (statement = """Which diode model fits this task best (`:constant_drop`, `:exponential` or `:small_signal`)?
     The task: $(case[2]).""",
     answers = (model = Choice(case[1], [:constant_drop, :exponential, :small_signal];
                               explain = Dict(:constant_drop => "a fixed 0.7 V can't tell you how the voltage changes, or the current at a set voltage.",
                                              :exponential => "it works, but here a simpler model gives the same answer.",
                                              :small_signal => "the small-signal resistance only describes small changes around a bias point.")),),
     hints = ["When the other voltages are much larger than 0.7 V, the diode's exact voltage hardly matters.",
              "When the diode voltage itself is set, or changes are large, you need the exponential.",
              "Small changes around a known bias: replace the diode with \$r_d\$ = \$U_T\$/\$I_D\$."],
     solution = """The best fit is `:$(case[1])`.""",
     comment = "Picking the simplest model that answers the question is half of circuit analysis.")
end
