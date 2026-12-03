# ───────────────────────── op-amp circuits for LEDs and photodiodes ─────────────────────────
# From Lab 1C–1E: the transconductance LED driver, the transresistance photodetector and the
# optical link between them, with Microelectronics.jl's `saturating_opamp`, SFH4554 LED and
# SFH235 photodiode models.

topic!(:optoelectronics, "LED drivers, photodetectors and optical links")

const PHOTODETECTOR_ART = """
      +----+
      |    |
      VR   OA1-------*---out
      |    |         |
     gnd   *----RF---+
           |
     +-----*-----+
     |     |     |
    Isig   IA    D1^
     |     |     |
    gnd   gnd   gnd
"""

const LED_DRIVER_ART = """
  +--@in---+
  |        |
 Vin       OA1-----+
  |        |       |
 gnd       |       D1v
           |       |
           |       Vm
           |       |
           +-------*
                   |
                   RI
                   |
                  gnd
"""

"A photodetector: reverse bias, ambient current, signal amplitude (the signal is A(1 + sin))."
function photodetector(rng)
    VR = pick(rng, [0.5, 1.0, 1.5, 2.0]) * u"V"
    IA = pick(rng, [1, 2, 5, 10, 20]) * u"μA"
    A = pick(rng, [5, 10, 20, 25, 30, 40, 50]) * u"μA"
    (; VR, IA, A)
end
photo_figure(RF) = showfig(PHOTODETECTOR_ART, Dict("RF" => RF, "VR" => "", "Isig" => "", "IA" => "", "D1" => "SFH235"))
function photo_netlist(VR, IA, A, RF; f=1u"kHz")
    a = float(ustrip(u"A", A))
    lib_netlist(PHOTODETECTOR_ART, Dict("RF" => RF, "VR" => VR, "IA" => IA, "D1" => "SFH235",
                                        "OA1" => "saturating_opamp",
                                        "Isig" => "DC $a SIN($a $a $(ustrip(u"Hz", f)))"))
end
photo_setup(VR, IA, A) = """The photodiode is reverse biased by \$V_R\$ = $(fmt(VR)) and carries an
ambient photocurrent \$I_A\$ = $(fmt(IA)) plus a signal \$i_{sig}\$ = A(1 + sin ωt) with
A = $(fmt(A)), so the photocurrent swings between \$I_A\$ and \$I_A\$ + 2A."""

register!(:photodetector_output, :optoelectronics, "Transresistance photodetector: output range") do rng
    p = photodetector(rng)
    RF = resistor(rng, 10e3, 150e3)
    vmin = uconvert(u"V", p.VR + RF * p.IA)
    vmax = uconvert(u"V", p.VR + RF * (p.IA + 2p.A))
    sat = vmax > SAT_RAIL
    (statement = """In the photodetector below, \$R_F\$ = $(fmt(RF)). $(photo_setup(p.VR, p.IA, p.A))
     Find the lowest and highest output voltages (as the linear circuit would produce them) and say
     whether the output stays linear or saturates (`:linear` or `:saturates`). $(sat_note())""",
     answers = (vmin = Numeric(vmin; rtol=0.02, errors=[uconvert(u"V", RF * p.IA) => "the output sits on top of the bias \$V_R\$ at the inverting input."]),
                vmax = Numeric(vmax; rtol=0.02, errors=[uconvert(u"V", p.VR + RF * (p.IA + p.A)) => "the signal \$i_{sig}\$ = A(1 + sin ωt) peaks at 2A.",
                                                        uconvert(u"V", RF * (p.IA + 2p.A)) => "the output sits on top of the bias \$V_R\$ at the inverting input."]),
                output = Choice(sat ? :saturates : :linear, [:linear, :saturates])),
     hints = ["Negative feedback holds the inverting input (the photodiode's cathode) at \$V_R\$.",
              "The whole photocurrent comes from the output through \$R_F\$: \$v_{out}\$ = \$V_R\$ + \$R_F\$ i.",
              "Compare the highest output with the op amp's rail."],
     solution = """The cathode stays at \$V_R\$ and the photocurrent flows through \$R_F\$, so
     \$v_{out}\$ = \$V_R\$ + \$R_F\$ i. The lowest output is \$V_R\$ + \$R_F I_A\$ = $(fmt(vmin)), the highest
     \$V_R\$ + \$R_F\$(\$I_A\$ + 2A) = $(fmt(vmax)), $(sat ? "beyond the $(fmt(SAT_RAIL)) rail: the output clips." : "inside the $(fmt(SAT_RAIL)) rail: the output is linear.")""",
     figure = photo_figure(RF), netlist = photo_netlist(p.VR, p.IA, p.A, RF),
     comment = """The reverse bias \$V_R\$ keeps the photodiode out of forward bias and also shifts the
     output up, so it eats into the swing that's left for the signal.""")
end

register!(:photodetector_design, :optoelectronics, "Transresistance photodetector: largest gain") do rng
    p = photodetector(rng)
    RFmax = uconvert(u"kΩ", (SAT_RAIL - p.VR) / (p.IA + 2p.A))
    (statement = """Choose \$R_F\$ for the photodetector below as large as possible (for the most
     gain) without saturating the output. $(photo_setup(p.VR, p.IA, p.A)) $(sat_note())""",
     answers = (RFmax = Numeric(RFmax; rtol=0.02, errors=[uconvert(u"kΩ", SAT_RAIL / (p.IA + 2p.A)) => "the output starts from \$V_R\$, not from 0 V.",
                                                         uconvert(u"kΩ", (SAT_RAIL - p.VR) / (p.IA + p.A)) => "the signal \$i_{sig}\$ = A(1 + sin ωt) peaks at 2A."]),),
     hints = ["\$v_{out}\$ = \$V_R\$ + \$R_F\$ i, and the largest photocurrent is \$I_A\$ + 2A.",
              "Set the largest output equal to the rail."],
     solution = """The output peaks at \$V_R\$ + \$R_F\$(\$I_A\$ + 2A). Setting that equal to $(fmt(SAT_RAIL)) gives
     \$R_F\$ = ($(fmt(SAT_RAIL)) − $(fmt(p.VR)))/($(fmt(p.IA + 2p.A))) = $(fmt(RFmax)).""",
     figure = photo_figure("R_F"), netlist = nothing,
     comment = """In practice you'd leave some margin below the rail, since the ambient light level
     isn't under your control.""")
end

register!(:photodetector_bandwidth, :optoelectronics, "Transresistance photodetector: slew-rate limit") do rng
    p = photodetector(rng)
    RF = resistor(rng, 10e3, 150e3)
    Vp = uconvert(u"V", RF * p.A)
    fmax = uconvert(u"kHz", SAT_SR / (2π * Vp))
    (statement = """The photodetector below has \$R_F\$ = $(fmt(RF)). $(photo_setup(p.VR, p.IA, p.A))
     What is the amplitude of the output's sinusoidal part, and up to what signal frequency can the
     op amp follow it without slewing? $(sat_note())""",
     answers = (Vp = Numeric(Vp; rtol=0.02, errors=[2Vp => "that's the peak-to-peak swing; the amplitude is \$R_F\$ A."]),
                fmax = Numeric(fmax; rtol=0.03, errors=[uconvert(u"kHz", SAT_SR / Vp) => "the steepest slope of \$V_p\$ sin ωt is ω\$V_p\$ = 2πf\$V_p\$."])),
     hints = ["The sinusoidal part of the output is \$R_F\$ A sin ωt.",
              "Its steepest slope is 2πf \$R_F\$ A; set that equal to the slew rate."],
     solution = """The output's sine has amplitude \$V_p\$ = \$R_F\$ A = $(fmt(Vp)). Its slope peaks at 2πf\$V_p\$, which
     reaches the slew rate $(fmt(SAT_SR)) at f = SR/(2π\$V_p\$) = $(fmt(fmax)).""",
     figure = photo_figure(RF), netlist = photo_netlist(p.VR, p.IA, p.A, RF),
     comment = """Past that frequency the output turns triangular and its spectrum grows odd
     harmonics: measure the THD at a frequency on each side of the limit to see it.""")
end

register!(:led_driver, :optoelectronics, "LED driver: bias and current limit") do rng
    A = pick(rng, [0.5, 1.0, 1.5, 2.0, 2.5]) * u"V"
    Ipk = pick(rng, [5, 10, 15, 20]) * u"mA"
    RI = uconvert(u"Ω", 2A / Ipk)
    Iavg = uconvert(u"mA", A / RI)
    (statement = """The transconductance stage below drives an infrared LED (SFH4554) with a current
     proportional to \$v_{in}\$ = \$V_{bias}\$ + A sin ωt, where A = $(fmt(A)). Which bias keeps the LED
     current from going negative while using the full swing (`:zero`, `:half_amplitude`,
     `:amplitude` or `:twice_amplitude`)? With that bias, what \$R_I\$ makes the LED's peak current
     $(fmt(Ipk)), and what is its average current then?""",
     answers = (bias = Choice(:amplitude, [:zero, :half_amplitude, :amplitude, :twice_amplitude];
                              explain = Dict(:zero => "with no bias the input goes negative half the time, and the LED can't carry negative current: half the sine is lost.",
                                             :half_amplitude => "the input still dips below zero, so the bottom of the sine is clipped.",
                                             :twice_amplitude => "that works, but wastes current: the LED never turns off, and the peak current doubles the needed range.")),
                RI = Numeric(RI; rtol=0.02, errors=[uconvert(u"Ω", A / Ipk) => "the input peaks at \$V_{bias}\$ + A = 2A, not A."]),
                Iavg = Numeric(Iavg; rtol=0.02)),
     hints = ["The LED current is \$v_{in}\$/\$R_I\$; an LED can't carry negative current.",
              "With \$V_{bias}\$ = A the input swings between 0 and 2A.",
              "The peak current is 2A/\$R_I\$ and the average is A/\$R_I\$."],
     solution = """The LED current is \$v_{in}\$/\$R_I\$, so it must stay positive: \$V_{bias}\$ = A makes \$v_{in}\$ swing
     from 0 to 2A. The peak current is 2A/\$R_I\$, so \$R_I\$ = 2($(fmt(A)))/$(fmt(Ipk)) = $(fmt(RI)), and the
     average current is A/\$R_I\$ = $(fmt(Iavg)).""",
     figure = showfig(LED_DRIVER_ART, Dict("RI" => RI, "Vin" => "", "Vm" => "0 V", "D1" => "SFH4554")),
     netlist = lib_netlist(LED_DRIVER_ART, Dict("RI" => RI, "OA1" => "saturating_opamp", "Vm" => 0, "D1" => "SFH4554",
                                                "Vin" => sine(A, 1u"kHz"; offset=A))),
     comment = """With too little bias, the bottom of the sine is cut off (the op amp's output
     drops to the negative rail trying to reverse the LED); with too much, the LED wastes power and
     may reach the op amp's current limit.""")
end

register!(:optical_link, :optoelectronics, "Optical link: end-to-end gain") do rng
    A = pick(rng, [0.5, 1.0, 2.0]) * u"V"
    RI = resistor(rng, 220, 2.2e3)
    K = pick(rng, [0.001, 0.002, 0.005, 0.01, 0.02, 0.05])
    IA = pick(rng, [1, 2, 5]) * u"μA"
    VR = 1.0u"V"
    target = pick(rng, [0.5, 1.0, 2.0]) * u"V"
    iled = uconvert(u"mA", A / RI)
    ipd = uconvert(u"μA", K * iled)
    RF = uconvert(u"kΩ", target / ipd)
    vmax = uconvert(u"V", VR + RF * (IA + 2ipd))
    sat = vmax > SAT_RAIL
    (statement = """An optical link sends a sine wave of amplitude A = $(fmt(A)) through an LED
     driver with \$R_I\$ = $(fmt(RI)) (biased at \$V_{bias}\$ = A, so the LED current is (A + A sin ωt)/\$R_I\$).
     The photodiode at the receiver picks up a fraction K = $(fmtnum(K)) of the LED current, plus an
     ambient \$I_A\$ = $(fmt(IA)), and feeds a transresistance amplifier biased at \$V_R\$ = $(fmt(VR)).
     Find the amplitude of the photocurrent's sinusoidal part, the \$R_F\$ that makes the receiver's
     output amplitude $(fmt(target)), and the receiver's highest output voltage with that \$R_F\$. $(sat_note())""",
     answers = (ipd = Numeric(ipd; rtol=0.02, errors=[uconvert(u"μA", 2ipd) => "that's the peak photocurrent; its sinusoidal part has amplitude K A/\$R_I\$."]),
                RF = Numeric(RF; rtol=0.02),
                vmax = Numeric(vmax; rtol=0.02, errors=[uconvert(u"V", VR + RF * (IA + ipd)) => "the photocurrent K(A + A sin ωt)/\$R_I\$ peaks at 2KA/\$R_I\$."])),
     hints = ["The LED current's sinusoidal part has amplitude A/\$R_I\$; the photodiode gets K times that.",
              "The receiver's output amplitude is \$R_F\$ times the photocurrent amplitude.",
              "The output peaks at \$V_R\$ + \$R_F\$(\$I_A\$ + 2KA/\$R_I\$)."],
     solution = """The LED current's sine has amplitude A/\$R_I\$ = $(fmt(iled)), so the photocurrent's has
     K A/\$R_I\$ = $(fmt(ipd)). For an output amplitude of $(fmt(target)), \$R_F\$ = $(fmt(target))/$(fmt(ipd)) = $(fmt(RF)).
     The output then peaks at \$V_R\$ + \$R_F\$(\$I_A\$ + 2KA/\$R_I\$) = $(fmt(vmax))$(sat ? ", past the rail: this design saturates, so the target amplitude can't be reached with this link." : ", inside the rail.")""",
     comment = """The end-to-end gain is \$R_F\$K/\$R_I\$. K depends on distance and alignment and isn't known
     in advance, so a real receiver needs margin (or automatic gain control).""")
end
