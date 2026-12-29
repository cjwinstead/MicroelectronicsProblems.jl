# ───────────────────────── signal sources and amplifier models ─────────────────────────
# Textbook chapter 1: Thévenin sources, the four linear amplifier models with source and load
# coupling, linearization, and differential resistance. Several are ported from the Octave
# bank's "introduction" assignment, with every value randomized.

topic!(:amplifier_models, "Signal sources and amplifier models")

par(a, b) = a * b / (a + b)
par(a, b, c) = par(par(a, b), c)
vv(x) = fmtnum(x) * " V/V"
"Netlist of a drawing whose dependent sources need their controls."
linear_netlist(art, elements) = with_logger(NullLogger()) do
    spice_netlist(ascii_schematic(art); title="problem circuit", elements)
end

register!(:thevenin_source, :amplifier_models, "Thévenin model of a sensor") do rng
    Vs = pick(rng, [20, 50, 100, 200, 500, 800]) * u"mV"
    Rs = resistor(rng, 1e3, 100e3)
    R1 = pick(rng, [0.5, 1, 2, 3]) * Rs
    R1 = round(typeof(1.0u"Ω"), uconvert(u"Ω", R1); sigdigits=2)
    V1 = round(typeof(1.0u"mV"), uconvert(u"mV", Vs * R1 / (R1 + Rs)); sigdigits=4)
    Rs = uconvert(u"kΩ", R1 * (Vs / V1 - 1))             # consistent with the rounded reading
    R2 = resistor(rng, 1e3, 100e3)
    V2 = uconvert(u"mV", Vs * R2 / (R2 + Rs))
    (statement = """A sensor's output is measured with a high-impedance voltmeter: with nothing else connected it reads
     $(fmt(Vs)), and with a load of $(fmt(R1)) it reads $(fmt(V1; sig=4)). Model the sensor as a Thévenin equivalent:
     find its signal resistance \$R_{sig}\$, its Norton (short-circuit) current \$I_{sig}\$, and the voltage it would deliver to a
     load of $(fmt(R2)).""",
     answers = (Rsig = Numeric(Rs; rtol=0.02, errors=[uconvert(u"kΩ", R1 * V1 / Vs) => "that's the load scaled by the divider ratio. Solve \$V_1\$ = \$V_{sig}\$ \$R_1\$/(\$R_1\$ + \$R_{sig}\$) for \$R_{sig}\$."]),
                Isig = Numeric(uconvert(u"μA", Vs / Rs); rtol=0.02),
                V2 = Numeric(V2; rtol=0.02)),
     hints = ["With no load, no current flows, so the open-circuit reading is \$V_{sig}\$ itself.",
              "The loaded reading is a voltage divider: \$V_1\$ = \$V_{sig}\$ \$R_1\$/(\$R_1\$ + \$R_{sig}\$).",
              "The Norton current is \$V_{sig}\$/\$R_{sig}\$."],
     solution = """\$V_{sig}\$ = $(fmt(Vs)). From the divider, \$R_{sig}\$ = \$R_1\$(\$V_{sig}\$/\$V_1\$ − 1) = $(fmt(Rs)), and
     \$I_{sig}\$ = \$V_{sig}\$/\$R_{sig}\$ = $(fmt(uconvert(u"μA", Vs / Rs))). With the second load, \$V_2\$ = \$V_{sig}\$ \$R_2\$/(\$R_2\$ + \$R_{sig}\$) = $(fmt(V2)).""",
     comment = "Two measurements are enough to model any linear source. When the load equals \$R_{sig}\$ the reading drops to half, which is a quick way to measure it.")
end

const VAMP_ART = """
  +--RSIG---*--@in        +--ROUT---*--@out
  |         |             |         |
 Vsig       RIN           E1        RL
  |         |             |         |
 gnd       gnd           gnd       gnd
"""
const GMAMP_ART = """
  +--RSIG---*--@in        +----*-----+
  |         |             |    |     |
  |         |             |    |   ~iout
  |         |             |    |     |
 Vsig       RIN           G1^  ROUT  RL
  |         |             |    |     |
 gnd       gnd           gnd  gnd   gnd
"""
const RMAMP_ART = """
  +----*----+          +--ROUT---*--@out
  |    |    |          |         |
  |    |   ~iin        |         |
  |    |    |          |         |
 Isig^ RSIG RIN        H1        RL
  |    |    |          |         |
 gnd  gnd  gnd        gnd       gnd
"""
const IAMP_ART = """
  +----*----+          +----*-----+
  |    |    |          |    |     |
  |    |   ~iin        |    |   ~iout
  |    |    |          |    |     |
 Isig^ RSIG RIN        F1^  ROUT  RL
  |    |    |          |    |     |
 gnd  gnd  gnd        gnd  gnd   gnd
"""
# the voltages and currents that the problems refer to
const MODEL_NAMES = Dict("in" => raw"$v_{in}$", "out" => raw"$v_{out}$", "iin" => raw"$i_{in}$", "iout" => raw"$i_{out}$")
ampfig(art, labels, names) = with_logger(NullLogger()) do
    ascii_schematic(art; elements=Dict(k => label(v) for (k, v) in labels), labels=merge(MODEL_NAMES, names))
end

register!(:voltage_amp_coupling, :amplifier_models, "Voltage amplifier with source and load") do rng
    Avo = pick(rng, [5, 10, 20, 50, 100])
    Rsig = resistor(rng, 1e3, 50e3); Rin = pick(rng, [1, 2, 5, 10]) * Rsig
    Rout = resistor(rng, 50, 2e3); RL = pick(rng, [0.5, 1, 2, 5, 10]) * Rout
    VA = pick(rng, [1, 2, 5, 10, 20]) * u"mV"
    kin = ustrip(NoUnits, Rin / (Rin + Rsig)); kout = ustrip(NoUnits, RL / (RL + Rout))
    AvL = Avo * kin * kout
    Vo = uconvert(u"mV", VA * AvL)
    (statement = """A voltage amplifier has open-circuit gain \$A_{vo}\$ = $(Avo) V/V, \$R_{in}\$ = $(fmt(Rin)) and \$R_{out}\$ = $(fmt(Rout)). It is
     driven by a source with \$R_{sig}\$ = $(fmt(Rsig)) and drives a load \$R_L\$ = $(fmt(RL)). Find the loaded gain
     \$A_{vL}\$ = \$v_{out}\$/\$v_{sig}\$, and the output amplitude for a source amplitude of $(fmt(VA)). Then
     say which side loses more of the signal, `:source` coupling or `:load` coupling (or `:equal` if they lose the same share).""",
     answers = (AvL = Numeric(AvL; rtol=0.02, errors=[Avo * kin => "you have the source coupling; include the load divider \$R_L\$/(\$R_L\$ + \$R_{out}\$) too.",
                                                      Avo * kout => "you have the load coupling; include the source divider \$R_{in}\$/(\$R_{in}\$ + \$R_{sig}\$) too.",
                                                      float(Avo) => "that's the open-circuit gain; both couplings reduce it."]),
                Vout = Numeric(Vo; rtol=0.02),
                worse = Choice(isapprox(kin, kout; rtol=1e-6) ? :equal : kin < kout ? :source : :load, [:source, :load, :equal])),
     hints = ["\$R_{sig}\$ and \$R_{in}\$ form a voltage divider at the input; \$R_{out}\$ and \$R_L\$ form another at the output.",
              "\$A_{vL}\$ = \$A_{vo}\$ × \$R_{in}\$/(\$R_{in}\$ + \$R_{sig}\$) × \$R_L\$/(\$R_L\$ + \$R_{out}\$)."],
     solution = """Source coupling: \$R_{in}\$/(\$R_{in}\$ + \$R_{sig}\$) = $(fmtnum(kin)). Load coupling: \$R_L\$/(\$R_L\$ + \$R_{out}\$) = $(fmtnum(kout)).
     \$A_{vL}\$ = $(Avo) × $(fmtnum(kin)) × $(fmtnum(kout)) = $(vv(AvL)), so the output amplitude is $(fmt(Vo)). The smaller ratio loses more signal.""",
     figure = ampfig(VAMP_ART, Dict("RSIG" => Rsig, "RIN" => Rin, "ROUT" => Rout, "RL" => RL), Dict("E1" => raw"$A_{vo}v_{in}$", "RSIG" => raw"$R_{sig}$", "RIN" => raw"$R_{in}$", "ROUT" => raw"$R_{out}$", "Vsig" => raw"$v_{sig}$")),
     netlist = linear_netlist(VAMP_ART, Dict("RSIG" => Rsig, "RIN" => Rin, "ROUT" => Rout, "RL" => RL, "Vsig" => "DC 0 AC 1", "E1" => (Avo, ("in", "0")))),
     comment = "A good voltage amplifier has \$R_{in}\$ ≫ \$R_{sig}\$ and \$R_{out}\$ ≪ \$R_L\$, so that both ratios are close to 1.")
end

register!(:transresistance_coupling, :amplifier_models, "Transresistance amplifier with a current-output sensor") do rng
    Rmo = pick(rng, [1, 2, 5, 10, 20]) * u"kΩ"
    Rin = resistor(rng, 100, 2e3); Rsig = pick(rng, [2, 5, 10, 20]) * Rin
    Rout = resistor(rng, 50, 1e3); RL = pick(rng, [1, 2, 5, 10]) * Rout
    IA = pick(rng, [1, 2, 5, 10, 20, 50]) * u"μA"
    kin = ustrip(NoUnits, Rsig / (Rin + Rsig)); kout = ustrip(NoUnits, RL / (RL + Rout))
    Rml = uconvert(u"kΩ", Rmo * kin * kout); Vo = uconvert(u"mV", IA * Rml)
    (statement = """A photodiode acts as a signal current source with \$R_{sig}\$ = $(fmt(Rsig)) in parallel. It drives a transresistance
     amplifier with open-circuit gain \$R_{mo}\$ = $(fmt(Rmo)) (that is, V/A), \$R_{in}\$ = $(fmt(Rin)) and \$R_{out}\$ = $(fmt(Rout)), loaded by
     \$R_L\$ = $(fmt(RL)). Find the loaded gain \$R_{mL}\$ = \$v_{out}\$/\$i_{sig}\$, and the output amplitude for a signal
     amplitude of $(fmt(IA)).""",
     answers = (RmL = Numeric(Rml; rtol=0.02, errors=[uconvert(u"kΩ", Rmo * (1 - kin) * kout) => "in a current divider the *other* resistor goes on top: the amplifier's share is \$R_{sig}\$/(\$R_{sig}\$ + \$R_{in}\$)."]),
                Vout = Numeric(Vo; rtol=0.02)),
     hints = ["The input is a current divider: \$i_{in}\$ = \$i_{sig}\$ \$R_{sig}\$/(\$R_{sig}\$ + \$R_{in}\$).", "The output is a voltage divider: \$R_L\$/(\$R_L\$ + \$R_{out}\$)."],
     solution = """\$i_{in}\$/\$i_{sig}\$ = \$R_{sig}\$/(\$R_{sig}\$ + \$R_{in}\$) = $(fmtnum(kin)) and the load coupling is $(fmtnum(kout)), so
     \$R_{mL}\$ = \$R_{mo}\$ × $(fmtnum(kin)) × $(fmtnum(kout)) = $(fmt(Rml)) and the output amplitude is $(fmt(Vo)).""",
     figure = ampfig(RMAMP_ART, Dict("RSIG" => Rsig, "RIN" => Rin, "ROUT" => Rout, "RL" => RL), Dict("H1" => raw"$R_{mo}i_{in}$", "RSIG" => raw"$R_{sig}$", "RIN" => raw"$R_{in}$", "ROUT" => raw"$R_{out}$", "Isig" => raw"$i_{sig}$")),
     comment = "Current inputs want a *small* \$R_{in}\$: the ideal transresistance amplifier has \$R_{in}\$ = 0 and \$R_{out}\$ = 0.")
end

register!(:transconductance_coupling, :amplifier_models, "Transconductance amplifier with source and load") do rng
    Gms = pick(rng, [1, 2, 5, 10, 20]) * u"mA/V"
    Rsig = resistor(rng, 1e3, 20e3); Rin = pick(rng, [1, 2, 5, 10]) * Rsig
    RL = resistor(rng, 100, 2e3); Rout = pick(rng, [1, 2, 5, 10]) * RL
    VA = pick(rng, [5, 10, 20, 50, 100]) * u"mV"
    kin = ustrip(NoUnits, Rin / (Rin + Rsig)); kout = ustrip(NoUnits, Rout / (RL + Rout))
    GmL = uconvert(u"mA/V", Gms * kin * kout); Io = uconvert(u"μA", VA * GmL); Vo = uconvert(u"mV", Io * RL)
    (statement = """A transconductance amplifier has short-circuit gain \$G_{ms}\$ = $(fmt(Gms)), \$R_{in}\$ = $(fmt(Rin)) and
     \$R_{out}\$ = $(fmt(Rout)). It is driven through \$R_{sig}\$ = $(fmt(Rsig)) and drives \$R_L\$ = $(fmt(RL)). For a source amplitude of
     $(fmt(VA)), find the amplitudes of the load current \$i_{out}\$ and of the voltage across the load.""",
     answers = (Iout = Numeric(Io; rtol=0.02, errors=[uconvert(u"μA", VA * Gms * kin * (1 - kout)) => "that's the current lost in \$R_{out}\$; the load gets the share \$R_{out}\$/(\$R_{out}\$ + \$R_L\$)."]), VL = Numeric(Vo; rtol=0.02)),
     hints = ["The input is a voltage divider and the output a current divider.", "\$i_{out}\$ = \$G_{ms}\$ \$v_{sig}\$ × \$R_{in}\$/(\$R_{in}\$ + \$R_{sig}\$) × \$R_{out}\$/(\$R_{out}\$ + \$R_L\$)."],
     solution = """The couplings are $(fmtnum(kin)) at the input and $(fmtnum(kout)) at the output, so \$G_{mL}\$ = $(fmt(GmL)),
     \$i_{out}\$ = $(fmt(Io)) and \$v_{out}\$ = \$i_{out}\$ \$R_L\$ = $(fmt(Vo)).""",
     figure = ampfig(GMAMP_ART, Dict("RSIG" => Rsig, "RIN" => Rin, "ROUT" => Rout, "RL" => RL), Dict("G1" => raw"$G_{ms}v_{in}$", "RSIG" => raw"$R_{sig}$", "RIN" => raw"$R_{in}$", "ROUT" => raw"$R_{out}$", "Vsig" => raw"$v_{sig}$")),
     comment = "This is the model of a MOSFET amplifier: \$G_{ms}\$ is \$g_m\$ and \$R_{out}\$ is \$r_o\$.")
end

register!(:current_amp_design, :amplifier_models, "Current amplifier: design the gain") do rng
    IA = pick(rng, [1, 2, 5, 10]) * u"μA"; IL = pick(rng, [0.5, 1, 2, 5]) * u"mA"
    Rin = resistor(rng, 100, 2e3); Rsig = pick(rng, [1, 2, 5, 10]) * Rin
    RL = resistor(rng, 100, 10e3); Rout = pick(rng, [0.5, 1, 2, 5]) * RL
    kin = ustrip(NoUnits, Rsig / (Rin + Rsig)); kout = ustrip(NoUnits, Rout / (RL + Rout))
    AiL = ustrip(NoUnits, IL / IA); Ais = AiL / (kin * kout)
    (statement = """A sensor supplies a signal current of amplitude $(fmt(IA)), with \$R_{sig}\$ = $(fmt(Rsig)) in parallel. A current
     amplifier with \$R_{in}\$ = $(fmt(Rin)) and \$R_{out}\$ = $(fmt(Rout)) must deliver $(fmt(IL)) (amplitude) into \$R_L\$ = $(fmt(RL)). Find the
     loaded gain \$A_{iL}\$ = \$i_{out}\$/\$i_{sig}\$ that is needed, and the short-circuit gain \$A_{is}\$ the amplifier must have.""",
     answers = (AiL = Numeric(AiL; rtol=0.01), Ais = Numeric(Ais; rtol=0.02, errors=[AiL * kin * kout => "the couplings *lose* signal, so \$A_{is}\$ has to be larger than \$A_{iL}\$: divide by them."])),
     hints = ["The loaded gain follows from the two amplitudes alone.", "\$A_{iL}\$ = \$A_{is}\$ × \$R_{sig}\$/(\$R_{sig}\$ + \$R_{in}\$) × \$R_{out}\$/(\$R_{out}\$ + \$R_L\$)."],
     solution = """\$A_{iL}\$ = $(fmt(IL))/$(fmt(IA)) = $(fmtnum(AiL)) A/A. The couplings are $(fmtnum(kin)) and $(fmtnum(kout)), so
     \$A_{is}\$ = \$A_{iL}\$/($(fmtnum(kin)) × $(fmtnum(kout))) = $(fmtnum(Ais)) A/A.""",
     figure = ampfig(IAMP_ART, Dict("RSIG" => Rsig, "RIN" => Rin, "ROUT" => Rout, "RL" => RL), Dict("F1" => raw"$A_{is}i_{in}$", "RSIG" => raw"$R_{sig}$", "RIN" => raw"$R_{in}$", "ROUT" => raw"$R_{out}$", "Isig" => raw"$i_{sig}$")),
     comment = "Coupling losses can be made up with gain, but it costs power and noise. A current amplifier with small \$R_{in}\$ and large \$R_{out}\$ avoids them.")
end

register!(:amplifier_selection, :amplifier_models, "Which amplifier type?") do rng
    hiS, hiL = rand(rng, Bool), rand(rng, Bool)
    Rsig = (hiS ? pick(rng, [50, 100, 500, 1000]) * u"kΩ" : pick(rng, [5, 10, 20, 50]) * u"Ω")
    RL = (hiL ? pick(rng, [20, 50, 100, 500]) * u"kΩ" : pick(rng, [2, 4, 8, 10]) * u"Ω")
    typ = hiS ? (hiL ? :transresistance : :current) : (hiL ? :voltage : :transconductance)
    (statement = """A sensor with an internal resistance of $(fmt(Rsig)) must drive a load of $(fmt(RL)) through an amplifier whose \$R_{in}\$ and
     \$R_{out}\$ can be made anywhere from 100 Ω to 5 kΩ. Which amplifier model couples the signal best: `:voltage`,
     `:current`, `:transconductance` or `:transresistance`? For that type, should \$R_{in}\$ and \$R_{out}\$ be `:large` or `:small`?""",
     answers = (amplifier = Choice(typ, [:voltage, :current, :transconductance, :transresistance]),
                Rin = Choice(hiS ? :small : :large, [:large, :small]),
                Rout = Choice(hiL ? :small : :large, [:large, :small])),
     hints = ["A source with a *large* internal resistance behaves like a current source; with a *small* one, like a voltage source.",
              "A load with a *large* resistance is easy to drive with a voltage; one with a *small* resistance is easy to drive with a current.",
              "\$R_{in}\$ must be small compared with the source to take its current, or large compared with it to take its voltage."],
     solution = """The source resistance is $(hiS ? "large, so the input signal is a current" : "small, so the input signal is a voltage"), and the load is
     $(hiL ? "large, so the output should be a voltage" : "small, so the output should be a current"): a $(typ) amplifier. It needs a $(hiS ? "small" : "large") \$R_{in}\$ and a $(hiL ? "small" : "large") \$R_{out}\$.""",
     comment = "Any amplifier can be described by any of the four models. The best choice is the one whose couplings are close to 1.")
end

register!(:amplifier_cascade, :amplifier_models, "Two amplifiers in cascade") do rng
    Gm = pick(rng, [0.5, 1, 2, 5]) * u"mA/V"; Ro1 = pick(rng, [10, 20, 50, 100]) * u"kΩ"
    Ri2 = pick(rng, [5, 10, 20, 50, 100]) * u"kΩ"; Av2 = pick(rng, [2, 5, 10, 20])
    Ro2 = resistor(rng, 100, 1e3); RL = pick(rng, [1, 2, 5, 10]) * Ro2; VA = pick(rng, [0.5, 1, 2, 5]) * u"mV"
    A1 = ustrip(NoUnits, Gm * par(Ro1, Ri2)); k = ustrip(NoUnits, RL / (RL + Ro2)); A = A1 * Av2 * k
    (statement = """The first stage of a cascade is a transconductance amplifier (\$G_m\$ = $(fmt(Gm)), \$R_{out1}\$ = $(fmt(Ro1)), very large input
     resistance). It drives a voltage amplifier (\$R_{in2}\$ = $(fmt(Ri2)), \$A_{vo}\$ = $(Av2) V/V, \$R_{out2}\$ = $(fmt(Ro2))) which is loaded by \$R_L\$ = $(fmt(RL)).
     Find the voltage gain of the first stage \$A_1\$ = \$v_{in2}\$/\$v_{in}\$ as loaded by the second, the overall gain
     \$v_{out}\$/\$v_{in}\$, and the output amplitude for a $(fmt(VA)) input.""",
     symbols = (A1 = raw"**voltage gain of the first stage**, $v_{in2}/v_{in}$, as loaded by the second",
                Av = raw"**overall voltage gain**, $v_{out}/v_{in}$", Vout = "**output signal amplitude**, for the given input amplitude"),
     answers = (A1 = Numeric(A1; rtol=0.02, errors=[ustrip(NoUnits, Gm * Ro1) => "that's the unloaded gain; \$R_{in2}\$ is in parallel with \$R_{out1}\$."]),
                Av = Numeric(A; rtol=0.02), Vout = Numeric(uconvert(u"mV", VA * A); rtol=0.02)),
     hints = ["The first stage pushes \$G_m v_{in}\$ into \$R_{out1}\$ ∥ \$R_{in2}\$.", "Then the second stage multiplies by \$A_{vo}\$ and by its own load coupling."],
     solution = """\$A_1\$ = \$G_m\$(\$R_{out1}\$ ∥ \$R_{in2}\$) = $(vv(A1)). The second stage contributes $(Av2) × $(fmtnum(k)), so the overall gain is
     $(vv(A)) and the output amplitude is $(fmt(uconvert(u"mV", VA * A))).""",
     comment = "Each stage is the load of the one before. Treat the coupling once, at each interface, and the gains multiply.")
end

register!(:nonlinear_gain, :amplifier_models, "Linearize a nonlinear amplifier") do rng
    M = pick(rng, [2, 4, 5, 8, 10]); a = pick(rng, [1, 2, 3, 4]); v0 = pick(rng, [0.5, 1.0, 1.5, 2.0])
    VIN = v0 + pick(rng, [-1, 1]) * stepped(rng, 0.05, 0.6, 0.05) / a
    VIN = round(VIN; digits=3); VA = pick(rng, [1, 2, 5, 10]) * u"mV"
    th = tanh(a * (VIN - v0)); G = M * a * (1 - th^2); VO = M * th
    vsat = acosh(sqrt(M * a)) / a
    (statement = """An amplifier has the transfer characteristic

     \$\$v_{OUT} = α \\tanh(β(v_{IN} - γ))\$\$

     with α = $(M) V, β = $(a) V⁻¹ and γ = $(v0) V. Its input is a sine wave of amplitude $(fmt(VA)) on a DC offset \$V_{IN}\$ = $(VIN) V.
     We consider this amplifier to be *saturated* when the magnitude of its gain is less than 1 V/V.
     Find the DC output, the small-signal gain at this bias point, the output signal amplitude and the input dynamic range.""",
     symbols = (VOUT = raw"**DC output voltage** $V_{OUT}$, when the input is $V_{IN}$ with no signal",
                gain = raw"**small-signal gain**, the slope $dv_{OUT}/dv_{IN}$ at $V_{IN}$",
                vout = raw"**output signal amplitude**, for the given input amplitude",
                dV = raw"**input dynamic range**, the largest difference between $V_{IN}$ and γ, in either direction, before the amplifier saturates"),
     answers = (VOUT = Numeric(VO * u"V"; rtol=0.02), gain = Numeric(G; rtol=0.02, errors=[float(M * a) => "that's the peak gain αβ, at \$v_{IN}\$ = γ; evaluate the slope at \$V_{IN}\$.", VO / VIN => "the gain is the slope d\$v_{OUT}\$/d\$v_{IN}\$, not the ratio of the DC voltages."]),
                vout = Numeric(uconvert(u"mV", VA * G); rtol=0.02),
                dV = Numeric(vsat * u"V"; rtol=0.02, errors=[2vsat * u"V" => "that's the whole range, from one side of γ to the other. Give the distance from γ to one side.",
                                                              (v0 + vsat) * u"V" => "that's the input voltage where it saturates. Give its distance from γ."])),
     hints = ["The gain is the slope of the characteristic. The derivative of tanh(x) is 1 − tanh²(x).",
              "By the chain rule, the gain is αβ(1 − tanh²(β(\$V_{IN}\$ − γ))). The units of α and β cancel.",
              "For the dynamic range, set the gain to 1 and solve for x = β(\$V_{IN}\$ − γ), using 1 − tanh²(x) = 1/cosh²(x). Julia's inverse of `cosh` is `acosh`."],
     solution = """**DC output.** β(\$V_{IN}\$ − γ) = $(a) V⁻¹ × ($(VIN) V − $(v0) V) = $(fmtnum(a * (VIN - v0))), and its tanh is $(fmtnum(th)), so \$V_{OUT}\$ = $(M) V × ($(fmtnum(th))) = $(fmtnum(VO)) V.

     **Gain.** The slope is αβ(1 − tanh²(β(\$V_{IN}\$ − γ))) = $(M) V × $(a) V⁻¹ × (1 − ($(fmtnum(th)))²) = $(vv(G)).

     **Output amplitude.** $(vv(G)) × $(fmt(VA)) = $(fmt(uconvert(u"mV", VA * G))).

     **Input dynamic range.** The gain αβ/cosh²(x) falls to 1 where cosh(x) = √(αβ) = √$(M * a), so x = $(fmtnum(a * vsat)). The range is x/β = $(fmtnum(a * vsat))/($(a) V⁻¹) = $(fmtnum(vsat)) V on either side of γ.""",
     comment = "The bias point sets the gain. Move it and the same circuit becomes a different amplifier, which is why biasing gets so much attention in this course.")
end

register!(:differential_resistance, :amplifier_models, "Differential resistance from measurements") do rng
    n = pick(rng, [1.5, 2.0, 2.5]); K = pick(rng, [20, 50, 100, 200, 400])
    dv = 0.25; vs = collect(0:dv:2.0)
    is = [round(Int, K * v^n) for v in vs]                 # μA
    j = rand(rng, 4:8); dI = is[j+1] - is[j]; V = (vs[j] + vs[j+1]) / 2; I = (is[j] + is[j+1]) / 2
    r = uconvert(u"kΩ", dv * u"V" / (dI * u"μA")); vx = pick(rng, [5, 10, 20]) * u"mV"
    table = join(["| $(v) | $(i) |" for (v, i) in zip(vs, is)], "\n")
    (statement = """A nonlinear two-terminal device was measured:

     | Voltage (V) | Current (μA) |
     |--:|--:|
     $table

     The device is biased at $(V) V. Estimate its differential resistance \$r_x\$ = d\$v_X\$/d\$i_X\$ there from the two nearest measurements,
     and the change in its current when the voltage rises by $(fmt(vx)).""",
     symbols = (rx = raw"**differential resistance**, $dv_X/di_X$ at the bias point", ix = "**change in the current** for the given change in voltage"),
     answers = (rx = Numeric(r; rtol=0.02, errors=[uconvert(u"kΩ", V * u"V" / (I * u"μA")) => "that's the large-signal ratio V/I. The differential resistance is the slope ΔV/ΔI."]),
                ix = Numeric(uconvert(u"μA", vx / r); rtol=0.02)),
     hints = ["$(V) V lies halfway between two rows of the table.", "\$r_x\$ ≈ ΔV/ΔI between those rows."],
     solution = """Between $(vs[j]) V and $(vs[j+1]) V the current rises by $(dI) μA, so \$r_x\$ ≈ $(dv) V/$(dI) μA = $(fmt(r)). Then \$i_x\$ = \$v_x\$/\$r_x\$ = $(fmt(uconvert(u"μA", vx / r))).""",
     comment = "Never use the ratio of the DC values, V/I, for signals. Around a bias point the device looks like a resistor equal to the *slope* of its curve.")
end

const THERMISTOR_ART = """
 vdd
  |
  R1
  |
  +--@vout
  |
  RT
  |
 gnd
"""

register!(:thermistor_linearization, :amplifier_models, "Linearize a thermistor") do rng
    R0 = pick(rng, [1, 2, 5, 10, 20]) * u"kΩ"; B = pick(rng, [3000, 3300, 3500, 3800, 4000]) * u"K"; T0 = 300u"K"
    dT = pick(rng, [2, 3, 5, -2, -3, -5]) * u"K"; VDD = pick(rng, [3.0, 5.0, 9.0]) * u"V"
    R1 = float(R0) * pick(rng, [0.5, 1, 2])
    divider(R) = uconvert(u"V", VDD * R / (R + R1))
    V0 = divider(R0); s = uconvert(u"kΩ/K", -R0 * B / T0^2)
    Rl = uconvert(u"kΩ", R0 + s * dT); Re = uconvert(u"kΩ", R0 * exp(-B * (1 / T0 - 1 / (T0 + dT))))
    vR = VDD * R1 / (R0 + R1)^2; g = uconvert(u"mV/K", vR * s); dV = uconvert(u"mV", g * dT)
    signed(x) = (ustrip(x) > 0 ? "+" : "−") * fmt(abs(x))
    (statement = """This circuit measures temperature. \$R_T\$ is a thermistor, a resistor that depends on the temperature T:

     \$\$R_T = R_0 e^{-B(1/T_0 - 1/T)}\$\$

     with \$R_0\$ = $(fmt(R0)), \$T_0\$ = $(fmt(T0)) and B = $(ustrip(B)) K. The other resistor is \$R_1\$ = $(fmt(R1)), and the supply is \$V_{DD}\$ = $(fmt(VDD)).
     The output is \$v_{OUT}\$ = \$V_{DD} R_T/(R_T + R_1)\$.

     The temperature is \$T_0\$, then changes by ΔT = $(signed(dT)). Use small-signal analysis to estimate how far \$R_T\$ and \$v_{OUT}\$ move:

     1. Find the output \$V_0\$ at \$T_0\$, where \$R_T\$ = \$R_0\$. This is the bias point.
     2. Find the derivative d\$R_T\$/dT, evaluate it at \$T_0\$, and use it to estimate \$R_T\$ after the change: \$R_T\$ ≈ \$R_0\$ + (d\$R_T\$/dT) ΔT.
     3. Find the derivative d\$v_{OUT}\$/dT with the chain rule, evaluate it at \$T_0\$, and use it to estimate the change in the output: Δ\$v_{OUT}\$ ≈ (d\$v_{OUT}\$/dT) ΔT.""",
     symbols = (V0 = raw"**output at the bias point**, $v_{OUT}$ when T = $T_0$",
                dRdT = raw"**slope of the thermistor**, $dR_T/dT$ at $T_0$, with its sign",
                RT = raw"**estimated thermistor resistance** after the change, from the slope",
                dvdT = raw"**slope of the output**, $dv_{OUT}/dT$ at $T_0$, with its sign",
                dV = raw"**estimated change in the output**, Δ$v_{OUT}$, from the slope, with its sign"),
     answers = (V0 = Numeric(V0; rtol=0.01, errors=[VDD - V0 => "that's the voltage across \$R_1\$. The output is across the thermistor."]),
                dRdT = Numeric(s; rtol=0.02, errors=[-s => "check the sign: this thermistor's resistance *falls* as the temperature rises."]),
                RT = Numeric(Rl; rtol=0.003, errors=[Re => "that's the exact exponential. Estimate it from the slope instead."]),
                dvdT = Numeric(g; rtol=0.02, errors=[-g => "check the sign: \$v_{OUT}\$ moves the same way as \$R_T\$."]),
                dV = Numeric(dV; rtol=0.02, errors=[-dV => "check the sign: \$v_{OUT}\$ moves the same way as \$R_T\$.",
                                                     uconvert(u"mV", divider(Rl) - V0) => "that's the divider worked out again with the new \$R_T\$, which is also a good estimate. Here, use the slope d\$v_{OUT}\$/dT.",
                                                     uconvert(u"mV", divider(Re) - V0) => "that's the exact change. Estimate it from the slope d\$v_{OUT}\$/dT."])),
     hints = ["Differentiate the exponential: d/dT of −B(1/\$T_0\$ − 1/T) is −B/T². At T = \$T_0\$ the exponential itself is 1.",
              "So d\$R_T\$/dT = −\$R_0 B\$/\$T_0^2\$ at \$T_0\$. Keep the units: kΩ·K/K² is kΩ/K.",
              "Chain rule: d\$v_{OUT}\$/dT = (d\$v_{OUT}\$/d\$R_T\$)(d\$R_T\$/dT). You already have the second factor.",
              "By the quotient rule, d\$v_{OUT}\$/d\$R_T\$ = \$V_{DD} R_1\$/(\$R_T\$ + \$R_1\$)². Evaluate it at \$R_T\$ = \$R_0\$."],
     solution = """**1. Bias point.** \$V_0\$ = \$V_{DD} R_0\$/(\$R_0\$ + \$R_1\$) = $(fmt(V0)).

     **2. Thermistor.** d\$R_T\$/dT = −(B/T²)\$R_T\$, which is −\$R_0 B\$/\$T_0^2\$ = $(fmt(s)) at \$T_0\$. So \$R_T\$ ≈ $(fmt(R0)) + ($(fmt(s)))($(signed(dT))) = $(fmt(Rl; sig=4)). (The exact value is $(fmt(Re; sig=4)).)

     **3. Output.** d\$v_{OUT}\$/d\$R_T\$ = \$V_{DD} R_1\$/(\$R_0\$ + \$R_1\$)² = $(fmtnum(ustrip(u"V/kΩ", vR))) V/kΩ. Multiply by d\$R_T\$/dT to get d\$v_{OUT}\$/dT = $(fmt(g)), so Δ\$v_{OUT}\$ ≈ ($(fmt(g)))($(signed(dT))) = $(fmt(dV)).

     To check, put the new \$R_T\$ into the divider: \$V_{DD} R_T\$/(\$R_T\$ + \$R_1\$) − \$V_0\$ = $(fmt(uconvert(u"mV", divider(Rl) - V0))). The two estimates differ a little, because the slope of the divider changes as \$R_T\$ moves. The smaller the change, the better they agree.""",
     figure = ampfig(THERMISTOR_ART, Dict("R1" => R1), Dict("R1" => raw"$R_1$", "RT" => raw"$R_T$", "vdd" => raw"$V_{DD}$", "vout" => raw"$v_{OUT}$")),
     comment = "Two linearizations in a row: the sensor's and the divider's. Slopes multiply, exactly like the gains of cascaded amplifiers.")
end
