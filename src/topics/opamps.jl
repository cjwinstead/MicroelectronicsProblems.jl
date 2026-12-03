# ───────────────────────── op-amp models and configurations ─────────────────────────
# From Lab 1A/1B (op-amp models), with the parameters of Microelectronics.jl's
# `ideal_opamp` and `saturating_opamp` subcircuits, so every answer can be checked against
# a simulation of the same model.

topic!(:opamps, "Op-amp models and configurations")

# ideal_opamp: A0 = 100 kV/V, pole from Rc = 10.6 MΩ, Cc = 1 nF
const IDEAL_A0 = 1.0e5
const IDEAL_FP = uconvert(u"Hz", 1 / (2π * 10.6u"MΩ" * 1u"nF"))
const IDEAL_FT = uconvert(u"MHz", IDEAL_A0 * IDEAL_FP)
# saturating_opamp: Gm = 1 mA/V, Rc = 1.5 MΩ, Cc = 20 nF, Av = 100, Imax = 0.1 mA,
# rails ±10 V, output current limit 25 mA
const SAT_RAIL = 10.0u"V"
const SAT_SR = uconvert(u"V/μs", 100 * 0.1u"mA" / 20u"nF")
const SAT_ILIM = 25.0u"mA"

ideal_note() = "Use the `ideal_opamp` model: open-loop gain A₀ = 100 kV/V with a single pole at " *
               "$(fmt(IDEAL_FP)), so its unity-gain frequency is \$f_t\$ = $(fmt(IDEAL_FT))."
sat_note() = "Use the `saturating_opamp` model: rails at ±$(fmt(SAT_RAIL)), slew rate " *
             "$(fmt(SAT_SR)), output current limit $(fmt(SAT_ILIM))."

"SPICE text from an ASCII drawing, with the Microelectronics model library included."
function lib_netlist(art, elements; title="problem circuit")
    n = with_logger(NullLogger()) do
        spice_netlist(ascii_schematic(art); title, elements)
    end
    replace(n, r"^(\*[^\n]*\n)" => SubstitutionString("\\1.include $LIBRARY_MARK\n"))
end
resistor_pair(rng; lo=1e3, hi=47e3) = (resistor(rng, lo, hi), resistor(rng, lo, hi))
sine(amplitude, f; offset=0u"V") = "DC $(ustrip(u"V", offset)) AC 1 SIN($(float(ustrip(u"V", offset))) $(float(ustrip(u"V", amplitude))) $(ustrip(u"Hz", f)))"

const INVERTING_ART = """
                   gnd
                   |
                   OA1-----*---out
                   |       |
  +--@in---RI---*--+       |
  |             |          |
 Vsig           +----RF----+
  |
 gnd
"""

const NONINVERTING_ART = """
  +--@in---+
  |        |
 Vsig      OA1-----*---out
  |        |       |
 gnd       |       RF
           |       |
           +-------*
                   |
                   RI
                   |
                  gnd
"""

function gain_bandwidth(rng, inverting::Bool)
    local RI, RF, G
    for _ in 1:100
        RI = resistor(rng, 1e3, 10e3)
        RF = RI * pick(rng, [2.2, 3.3, 4.7, 5.6, 10, 15, 22, 33, 47, 100])
        G = ustrip(NoUnits, RF / RI)
        break
    end
    Av = inverting ? -G : 1 + G
    noise = 1 + G                       # the feedback factor's inverse sets the bandwidth
    fc = uconvert(u"kHz", IDEAL_FT / noise)
    art = inverting ? INVERTING_ART : NONINVERTING_ART
    f = 1u"kHz"
    (; RI, RF, Av, fc, noise, art,
       figure = showfig(art, Dict("RI" => RI, "RF" => RF, "Vsig" => "")),
       netlist = lib_netlist(art, Dict("RI" => RI, "RF" => RF, "OA1" => "ideal_opamp",
                                       "Vsig" => sine(10u"mV", f))))
end

for (id, inv) in ((:inverting_amplifier, true), (:noninverting_amplifier, false))
    name = inv ? "inverting" : "non-inverting"
    register!(id, :opamps, "Gain and bandwidth: $name amplifier") do rng
        g = gain_bandwidth(rng, inv)
        wrong_fc = uconvert(u"kHz", IDEAL_FT / abs(g.Av))
        (statement = """The $name amplifier below has \$R_I\$ = $(fmt(g.RI)) and \$R_F\$ = $(fmt(g.RF)).
         Find its closed-loop gain \$A_v\$ (in V/V, with its sign) and its closed-loop bandwidth
         \$f_c\$. $(ideal_note())""",
         answers = (Av = Numeric(g.Av; rtol=0.01, errors=inv ? [abs(g.Av) => "an inverting amplifier's gain is negative.",
                                                                 -g.noise => "that's 1 + \$R_F\$/\$R_I\$, the non-inverting gain."] :
                                                               [g.noise - 1 => "the non-inverting gain is 1 + \$R_F\$/\$R_I\$."]),
                    fc = Numeric(g.fc; rtol=0.03, errors=inv ? [wrong_fc => "the bandwidth is \$f_t\$ divided by the *noise gain* 1 + \$R_F\$/\$R_I\$, not by |\$A_v\$|."] : [])),
         hints = [inv ? "\$A_v\$ = −\$R_F\$/\$R_I\$." : "\$A_v\$ = 1 + \$R_F\$/\$R_I\$.",
                  "With a single-pole op amp, the closed-loop bandwidth is \$f_c\$ = \$f_t\$/(1 + \$R_F\$/\$R_I\$): \$f_t\$ divided by the inverse of the feedback factor β = \$R_I\$/(\$R_I\$ + \$R_F\$).",
                  "Check by simulation: `load_netlist(netlist(p)); simulate(:ac; start=10u\"Hz\", stop=10u\"MHz\", steps=10)`, then `bode(\"out\")` and `measure(:cutoff; name=\"out\")`."],
         solution = """\$A_v\$ = $(inv ? "−\$R_F\$/\$R_I\$" : "1 + \$R_F\$/\$R_I\$") = $(fmtnum(g.Av)) V/V. The feedback factor is
         β = \$R_I\$/(\$R_I\$ + \$R_F\$) = 1/$(fmtnum(g.noise)), so \$f_c\$ = β \$f_t\$ = $(fmt(IDEAL_FT))/$(fmtnum(g.noise)) = $(fmt(g.fc)).""",
         figure = g.figure, netlist = g.netlist,
         comment = """Gain and bandwidth trade off: their product (for the noise gain) is the op amp's
         \$f_t\$. Inverting and non-inverting stages with the same \$R_F\$/\$R_I\$ have the same bandwidth.""")
    end
end

register!(:output_saturation, :opamps, "Output saturation") do rng
    local G, A, peak
    for _ in 1:200
        G = pick(rng, [2, 3, 5, 6, 8, 10, 11, 15, 20, 21])
        A = pick(rng, [0.1, 0.2, 0.25, 0.5, 0.75, 1.0, 1.5, 2.0]) * u"V"
        abs(G * A - SAT_RAIL) > 2u"V" && break
    end
    clipped = G * A > SAT_RAIL
    peak = clipped ? SAT_RAIL : G * A
    (statement = """A non-inverting amplifier with gain $(G) V/V amplifies a 1 kHz sine wave of
     amplitude $(fmt(A)). Will the output clip (`:clipped` or `:linear`)? What is the peak output
     voltage (approximately)? $(sat_note())""",
     answers = (output = Choice(clipped ? :clipped : :linear, [:clipped, :linear]),
                Vpeak = Numeric(uconvert(u"V", peak); rtol=0.05,
                                errors=clipped ? [uconvert(u"V", G * A) => "the output can't go beyond the rails."] : [])),
     hints = ["The ideal output peak is \$A_v\$ times the input amplitude.",
              "Compare it with the rail voltage."],
     solution = """The ideal peak is $(G) × $(fmt(A)) = $(fmt(uconvert(u"V", G * A))),
     $(clipped ? "beyond the ±$(fmt(SAT_RAIL)) rails, so the output clips at about $(fmt(SAT_RAIL))." :
                 "inside the ±$(fmt(SAT_RAIL)) rails, so the output is a clean sine with that peak.")""",
     comment = """Clipping flattens the peaks of the waveform, which shows up as odd harmonics in
     its spectrum (a large THD).""")
end

register!(:slew_rate, :opamps, "Slew-rate limiting") do rng
    local G, A, f, Vp, need
    for _ in 1:200
        G = pick(rng, [1, 2, 5, 10])
        A = pick(rng, [0.1, 0.2, 0.5, 1.0]) * u"V"
        Vp = G * A
        Vp < SAT_RAIL || continue
        f = pick(rng, [1, 2, 5, 10, 20, 50, 100]) * u"kHz"
        need = uconvert(u"V/μs", 2π * f * Vp)
        (need > 1.5SAT_SR || need < 0.7SAT_SR) && break
    end
    slews = need > SAT_SR
    fmax = uconvert(u"kHz", SAT_SR / (2π * Vp))
    (statement = """An amplifier with gain $(G) V/V must deliver a sine wave of amplitude
     $(fmt(A)) at $(fmt(f)) (an output peak of $(fmt(uconvert(u"V", Vp)))). What is the largest slope
     the output must reach, will the op amp slew (`:slewing` or `:no_slewing`), and up to what
     frequency could it deliver this output amplitude without slewing? $(sat_note())""",
     answers = (slope = Numeric(need; rtol=0.03, errors=[uconvert(u"V/μs", f * Vp) => "the derivative of \$V_p\$ sin(2πft) peaks at 2πf·\$V_p\$."]),
                result = Choice(slews ? :slewing : :no_slewing, [:slewing, :no_slewing]),
                fmax = Numeric(fmax; rtol=0.03)),
     hints = ["For v = \$V_p\$ sin(2πft), the steepest slope is 2πf·\$V_p\$.",
              "Slewing happens when that exceeds the slew rate.",
              "The highest undistorted frequency for a given peak \$V_p\$ is SR/(2π\$V_p\$) (for the full rail swing, this is the full-power bandwidth)."],
     solution = """The steepest slope is 2πf \$V_p\$ = $(fmt(need)), $(slews ? "more" : "less") than the
     slew rate $(fmt(SAT_SR)), so the output $(slews ? "slews: it turns into a triangle wave" : "follows the sine"). The limit
     for this amplitude is f = SR/(2π\$V_p\$) = $(fmt(fmax)).""",
     comment = """Slew-rate limiting depends on amplitude *and* frequency: a small signal can be fast
     and a large one slow. The full-power bandwidth SR/(2π\$V_{rail}\$) is the limit for a full swing.""")
end

const TRANSCONDUCTANCE_ART = """
  +--@in---+
  |        |
 Vin       OA1-----+
  |        |       |
 gnd       |       Vm
           |       |
           +-------*
                   |
                   RI
                   |
                  gnd
"""

register!(:transconductance, :opamps, "Transconductance amplifier and its current limit") do rng
    RI = resistor(rng, 220, 4.7e3)
    A = pick(rng, [0.5, 1.0, 2.0, 5.0]) * u"V"
    Gm = uconvert(u"mA/V", 1 / RI)
    Ip = uconvert(u"mA", A / RI)
    RImin = uconvert(u"Ω", A / SAT_ILIM)
    (statement = """In the transconductance configuration below, the load (here the 0 V meter source
     \$V_m\$, which senses the current) sits in the feedback path and \$R_I\$ = $(fmt(RI)). Find the
     transconductance \$G_m\$ = \$i_{out}\$/\$v_{in}\$, the peak output current for a sine input of amplitude
     $(fmt(A)), and the smallest \$R_I\$ that keeps that current inside the op amp's
     $(fmt(SAT_ILIM)) output limit.""",
     answers = (Gm = Numeric(Gm; rtol=0.02), Ipeak = Numeric(Ip; rtol=0.02),
                RImin = Numeric(RImin; rtol=0.03)),
     hints = ["Negative feedback makes the inverting input follow \$v_{in}\$, so \$R_I\$ carries \$v_{in}\$/\$R_I\$.",
              "That current can only come through the load, from the op amp's output.",
              "The current limit is reached when A/\$R_I\$ = \$I_{limit}\$."],
     solution = """The inverting input follows \$v_{in}\$, so \$i_{out}\$ = \$v_{in}\$/\$R_I\$: \$G_m\$ = 1/\$R_I\$ = $(fmt(Gm)). The
     peak current is $(fmt(A))/\$R_I\$ = $(fmt(Ip)), and it reaches $(fmt(SAT_ILIM)) when \$R_I\$ = A/\$I_{limit}\$ = $(fmt(RImin)).""",
     figure = showfig(TRANSCONDUCTANCE_ART, Dict("RI" => RI, "Vin" => "", "Vm" => "0 V")),
     netlist = lib_netlist(TRANSCONDUCTANCE_ART, Dict("RI" => RI, "OA1" => "saturating_opamp", "Vm" => 0,
                                                      "Vin" => sine(A, 1u"kHz"))),
     comment = """The load current doesn't depend on the load: that's what makes this a current source,
     for example to drive an LED with a current proportional to the input voltage.""")
end
