# ───────────────────────── MOSFET differential pairs and OTAs ─────────────────────────
# Square-law (level 1) differential pairs with an ideal tail current: bias, small-signal
# gain, large-signal steering, input common-mode range, CMRR and offset; then the
# five-transistor OTA: gain, bandwidth, slew rate and a simple design.

topic!(:differential, "MOSFET differential pairs and OTAs")

const DIFFPAIR_ART = """
            vdd              vdd
             |                |
             RD1              RD2
             |                |
             *--@o1           *--@o2
             |                |
   in1-----|N1                N2|-----in2
             |                |
             +-------*--------+
                     |
                     I1
                     |
                    gnd
"""

const OTA_ART = """
            vdd               vdd
             |                 |
             P3|------*------|P4
             |        |        |
             *--------+        *--@out
             |                 |
   in1-----|N1                 N2|-----in2
             |                 |
             +--------*--------+
                      |
                      I1
                      |
                     gnd
"""

const KP_P = 200.0u"μA/V^2"          # PMOS K for the OTA's mirror (W/L = 1)
const VTH_P = 0.5u"V"
pair_note() = "Use \$K_n\$ = $(fmt(KN)) per transistor and \$V_{th}\$ = $(fmt(VTH)); ignore channel-length modulation and the body effect."

"Netlist of a drawing whose inputs `in1`, `in2` are named terminals: add their sources."
function pair_netlist(art, elements, cards, sources; VDD)
    n = card_netlist(art, elements, cards...; VDD=float(ustrip(u"V", VDD)))
    replace(n, r"^\.end"m => join(sources, "\n") * "\n.end")
end
level1(name, kind, vto, kp, λ) = ".model $name $kind level=1 vto=$(ustrip(u"V", vto)) kp=$(ustrip(u"A/V^2", kp)) lambda=$(ustrip(u"V^-1", λ))"
ac_inputs(VCM) = ["V1 in1 0 DC $(float(ustrip(u"V", VCM))) AC 0.5", "V2 in2 0 DC $(float(ustrip(u"V", VCM))) AC 0.5 180"]

register!(:diffpair_bias, :differential, "Differential pair bias") do rng
    IT = pick(rng, [20, 50, 100, 200, 500]) * u"μA"
    VCM = stepped(rng, 1.0, 2.5, 0.1) * u"V"
    ID = IT / 2
    VOV = uconvert(u"V", sqrt(2ID / KN))
    VGS = VTH + VOV
    VS = uconvert(u"V", VCM - VGS)
    gm = uconvert(u"mS", KN * VOV)
    (statement = """Both gates of the differential pair below sit at a common-mode voltage \$V_{CM}\$ = $(fmt(VCM)), and its tail
     current is \$I_T\$ = $(fmt(IT)). Find each transistor's drain current and overdrive, the tail (common source) node's
     voltage, and each transistor's \$g_m\$. $(pair_note())""",
     answers = (ID = Numeric(uconvert(u"μA", ID); rtol=0.01, errors=[IT => "the tail current is shared: each side gets half."]),
                VOV = Numeric(VOV; rtol=0.01), VS = Numeric(VS; rtol=0.02, errors=[uconvert(u"V", VCM - VTH) => "the source sits a full \$V_{GS}\$ = \$V_{th}\$ + \$V_{ov}\$ below the gates."]),
                gm = Numeric(gm; rtol=0.02, errors=[uconvert(u"mS", sqrt(2KN * IT)) => "use each transistor's own current, \$I_T\$/2."])),
     hints = ["With equal gate voltages, symmetry splits \$I_T\$ equally.", "\$V_{ov}\$ = √(2\$I_D/K_n\$); the source node is \$V_{CM}\$ − \$V_{th}\$ − \$V_{ov}\$.",
              "\$g_m\$ = \$K_n V_{ov}\$ = √(\$K_n I_T\$)."],
     solution = """\$I_D\$ = \$I_T\$/2 = $(fmt(uconvert(u"μA", ID))), \$V_{ov}\$ = $(fmt(VOV)), \$V_S\$ = \$V_{CM}\$ − \$V_{th}\$ − \$V_{ov}\$ = $(fmt(VS)),
     \$g_m\$ = \$K_n V_{ov}\$ = $(fmt(gm)).""",
     figure = showfig(DIFFPAIR_ART, Dict("RD1" => "", "RD2" => "", "I1" => IT)),
     comment = "The source node follows the common-mode input: the tail current source must keep working down to \$V_{CM}\$ − \$V_{GS}\$.")
end

register!(:diffpair_gain, :differential, "Differential pair with resistive loads") do rng
    local IT, VCM, RD, VDD, VOV, gm
    for _ in 1:2000
        IT = pick(rng, [20, 50, 100, 200, 500]) * u"μA"
        VDD = pick(rng, [3.3, 5.0, 9.0]) * u"V"
        VCM = stepped(rng, 1.0, ustrip(u"V", VDD) / 2, 0.1) * u"V"
        RD = resistor(rng, 2e3, 200e3)
        VOV = sqrt(IT / KN); gm = KN * VOV
        VO = VDD - IT * RD / 2
        VO > VCM - VTH + 0.2u"V" && VO < VDD - 0.3u"V" && gm * RD >= 4 && break
    end
    VO = uconvert(u"V", VDD - IT * RD / 2)
    Ad = uconvert(NoUnits, -gm * RD)
    (statement = """The differential pair below has \$I_T\$ = $(fmt(IT)), \$R_D\$ = $(fmt(RD)) on each side and \$V_{DD}\$ = $(fmt(VDD)); its
     inputs sit at \$V_{CM}\$ = $(fmt(VCM)). Find the outputs' DC level, \$g_m\$, the differential gain \$A_d\$ = (\$v_{o1}\$ − \$v_{o2}\$)/\$v_d\$
     (with its sign, \$v_d\$ = \$v_{in1}\$ − \$v_{in2}\$) and the single-ended gain \$v_{o1}\$/\$v_d\$. $(pair_note())""",
     answers = (VO = Numeric(VO; rtol=0.01), gm = Numeric(uconvert(u"mS", gm); rtol=0.02),
                Ad = Numeric(Ad; rtol=0.02, errors=[-Ad => "\$v_{in1}\$ up means more current in \$R_{D1}\$, so \$v_{o1}\$ falls.", Ad / 2 => "that's one output; the difference swings twice as much."]),
                A1 = Numeric(Ad / 2; rtol=0.02, errors=[Ad => "a single output gets half of the differential gain."])),
     hints = ["Each side carries \$I_T\$/2 at balance.",
              "A small \$v_d\$ splits as +\$v_d\$/2 and −\$v_d\$/2 across the two gate-source voltages; the tail node doesn't move.",
              "So \$i_{d1}\$ = \$g_m v_d\$/2 = −\$i_{d2}\$, and \$A_d\$ = −\$g_m R_D\$.",
              "Check by simulation: `load_netlist(netlist(p)); simulate(:ac; start=100u\"Hz\", stop=1u\"kHz\", steps=2)`; the sources apply ±½ V, so `o1`'s magnitude is the single-ended gain."],
     solution = """\$V_O\$ = \$V_{DD}\$ − \$I_T R_D\$/2 = $(fmt(VO)); \$g_m\$ = √(\$K_n I_T\$) = $(fmt(uconvert(u"mS", gm))). The tail node is a virtual ground for
     differential signals, so \$A_d\$ = −\$g_m R_D\$ = $(fmtnum(Ad)) and \$v_{o1}\$/\$v_d\$ = $(fmtnum(Ad / 2)).""",
     figure = showfig(DIFFPAIR_ART, Dict("RD1" => RD, "RD2" => RD, "I1" => IT)),
     netlist = pair_netlist(DIFFPAIR_ART, Dict("RD1" => RD, "RD2" => RD, "I1" => IT, "N1" => NMOS1, "N2" => NMOS1),
                            [level1("nmos1", "nmos", VTH, KN, 0u"V^-1")], ac_inputs(VCM); VDD),
     comment = "The differential gain equals a common-source stage's, \$g_m R_D\$, using each transistor's \$g_m\$ at \$I_T\$/2.")
end

register!(:diffpair_steering, :differential, "Differential pair: large-signal steering") do rng
    IT = pick(rng, [20, 50, 100, 200, 500]) * u"μA"
    vmax = uconvert(u"mV", sqrt(2IT / KN))
    vd = round(ustrip(u"mV", vmax) * pick(rng, [0.2, 0.4, 0.5, 0.6, 0.8]), digits=0) * u"mV"
    Δi = uconvert(u"μA", KN * vd / 2 * sqrt(4IT / KN - vd^2))
    lin = uconvert(u"μA", sqrt(KN * IT) * vd)
    (statement = """A square-law differential pair has \$I_T\$ = $(fmt(IT)) and \$K_n\$ = $(fmt(KN)) per transistor. Find the current
     difference \$i_1\$ − \$i_2\$ for \$v_d\$ = $(fmt(vd)), compare it with the small-signal estimate \$g_m v_d\$, and find the
     \$v_d\$ that steers the whole tail current to one side.""",
     answers = (di = Numeric(Δi; rtol=0.02, errors=[lin => "that's the small-signal estimate; use the large-signal expression."]),
                linear = Numeric(lin; rtol=0.02), vd_max = Numeric(vmax; rtol=0.02, errors=[vmax / sqrt(2) => "that's \$V_{ov}\$ at balance; full steering needs √2 times it."])),
     hints = ["With \$i_1\$ + \$i_2\$ = \$I_T\$ and √\$i_1\$ − √\$i_2\$ = √(\$K_n\$/2) \$v_d\$, eliminate to get \$i_1\$ − \$i_2\$ = (\$K_n v_d\$/2)√(4\$I_T/K_n\$ − \$v_d^2\$).",
              "Small-signal: \$g_m\$ = √(\$K_n I_T\$).",
              "One side turns off when \$i_1\$ = \$I_T\$: ½\$K_n v_d^2\$ = \$I_T\$."],
     solution = """\$i_1\$ − \$i_2\$ = (\$K_n v_d\$/2)√(4\$I_T/K_n\$ − \$v_d^2\$) = $(fmt(Δi)), against \$g_m v_d\$ = $(fmt(lin)). The tail is fully steered at
     \$v_d\$ = √(2\$I_T/K_n\$) = $(fmt(vmax)) = √2 \$V_{ov}\$.""",
     comment = "Compared with the bipolar (tanh) pair, a MOSFET pair's linear range scales with \$V_{ov}\$ rather than \$U_T\$: more linear, but less \$g_m\$ per unit current.")
end

register!(:diffpair_cm_range, :differential, "Input common-mode range") do rng
    local IT, RD, VDD, Vtail, VOV, lo, hi
    for _ in 1:2000
        IT = pick(rng, [20, 50, 100, 200, 500]) * u"μA"
        VDD = pick(rng, [3.3, 5.0]) * u"V"
        RD = resistor(rng, 2e3, 100e3)
        Vtail = pick(rng, [0.2, 0.3, 0.5]) * u"V"
        VOV = sqrt(IT / KN)
        lo = VTH + VOV + Vtail
        hi = VDD - IT * RD / 2 + VTH
        hi - lo > 0.3u"V" && hi < VDD + 0.3u"V" && break
    end
    (statement = """In the resistively loaded pair below, \$I_T\$ = $(fmt(IT)), \$R_D\$ = $(fmt(RD)) and \$V_{DD}\$ = $(fmt(VDD)). The tail current
     source needs at least $(fmt(Vtail)) across it. Over what range of input common-mode voltage do the tail source and both
     transistors (in saturation) keep working? $(pair_note())""",
     answers = (VCM_min = Numeric(uconvert(u"V", lo); rtol=0.01, errors=[uconvert(u"V", VTH + VOV) => "add the tail source's minimum voltage."]),
                VCM_max = Numeric(uconvert(u"V", hi); rtol=0.01, errors=[uconvert(u"V", VDD - IT * RD / 2) => "the gate may sit up to \$V_{th}\$ above the drain in saturation."])),
     hints = ["Bottom: \$V_{CM}\$ − \$V_{GS}\$ ≥ \$V_{tail,min}\$.", "Top: saturation needs \$V_D\$ ≥ \$V_G\$ − \$V_{th}\$, with \$V_D\$ = \$V_{DD}\$ − \$I_T R_D\$/2."],
     solution = """\$V_{ov}\$ = $(fmt(uconvert(u"V", VOV))). Minimum: \$V_{th}\$ + \$V_{ov}\$ + $(fmt(Vtail)) = $(fmt(uconvert(u"V", lo))). Maximum:
     \$V_{DD}\$ − \$I_T R_D\$/2 + \$V_{th}\$ = $(fmt(uconvert(u"V", hi))).""",
     figure = showfig(DIFFPAIR_ART, Dict("RD1" => RD, "RD2" => RD, "I1" => IT)),
     comment = "More gain (larger \$I_T R_D\$) eats into the top of the common-mode range; a larger overdrive eats into the bottom.")
end

register!(:diffpair_cmrr, :differential, "Common-mode gain and CMRR") do rng
    gm = pick(rng, [0.1, 0.2, 0.5, 1.0]) * u"mS"
    RD = resistor(rng, 5e3, 100e3)
    RT = pick(rng, [100, 200, 500, 1000, 2000]) * u"kΩ"
    Ad1 = uconvert(NoUnits, gm * RD / 2)
    Acm = uconvert(NoUnits, -gm * RD / (1 + 2gm * RT))
    cmrr = 20log10(abs(Ad1 / Acm))
    (statement = """A differential pair's transistors each have \$g_m\$ = $(fmt(gm)) and drain loads \$R_D\$ = $(fmt(RD)); its tail current
     source has an output resistance \$R_T\$ = $(fmt(RT)). Ignoring \$r_o\$, find the single-ended differential gain |\$v_{o1}\$/\$v_d\$|,
     the single-ended common-mode gain \$v_{o1}\$/\$v_{cm}\$ (with its sign) and the CMRR in dB.""",
     answers = (Ad = Numeric(Ad1; rtol=0.02), Acm = Numeric(Acm; rtol=0.02, errors=[uconvert(NoUnits, -RD / (2RT)) => "close: that's the limit for large \$g_m R_T\$; keep the 1 in 1 + 2\$g_m R_T\$."]),
                CMRR_dB = Numeric(cmrr; atol=0.3, rtol=0.0)),
     hints = ["For a common-mode input both sides move together, so each half sees a degeneration of 2\$R_T\$.",
              "\$A_{cm}\$ = −\$g_m R_D\$/(1 + 2\$g_m R_T\$).", "CMRR = |\$A_d\$/\$A_{cm}\$|, in dB 20 log₁₀."],
     solution = """\$A_d\$ = \$g_m R_D\$/2 = $(fmtnum(Ad1)); splitting the tail into two halves of 2\$R_T\$ each, \$A_{cm}\$ = −\$g_m R_D\$/(1 + 2\$g_m R_T\$) =
     $(fmtnum(Acm)). CMRR = (1 + 2\$g_m R_T\$)/2 = $(fmtnum(abs(Ad1 / Acm))) = $(round(cmrr, digits=1)) dB.""",
     comment = "With differential outputs and perfect matching the common-mode gain cancels entirely; mismatch converts common mode into a differential error, which is why a high-resistance tail matters.")
end

register!(:diffpair_offset, :differential, "Input offset from mismatch") do rng
    IT = pick(rng, [20, 50, 100, 200, 500]) * u"μA"
    VOV = uconvert(u"mV", sqrt(IT / KN))
    ΔVth = pick(rng, [1, 2, 5, 10]) * u"mV"
    ΔR = pick(rng, [0.5, 1, 2, 5]) / 100
    VosR = uconvert(u"mV", VOV / 2 * ΔR)
    total = uconvert(u"mV", sqrt(ΔVth^2 + VosR^2))
    (statement = """A resistively loaded pair has \$I_T\$ = $(fmt(IT)) and \$K_n\$ = $(fmt(KN)). Its transistors' thresholds differ by
     $(fmt(ΔVth)) and its load resistors by $(round(100ΔR, digits=1)) %. Find the input offset caused by each mismatch alone, and the
     combined offset if they are independent random errors (added in quadrature).""",
     answers = (Vos_th = Numeric(ΔVth; rtol=0.01), Vos_R = Numeric(VosR; rtol=0.02, errors=[2VosR => "the offset is (\$V_{ov}\$/2)(Δ\$R/R\$): each side's overdrive is set by \$I_T\$/2."]),
                Vos = Numeric(total; rtol=0.02, errors=[uconvert(u"mV", ΔVth + VosR) => "independent random errors add in quadrature, not linearly."])),
     hints = ["A threshold mismatch appears directly at the input.",
              "Load mismatch: equal output voltages need the currents to differ by Δ\$R/R\$, which takes \$v_d\$ = (Δ\$I/I\$)(\$V_{ov}\$/2), since \$g_m\$ = 2\$I_D/V_{ov}\$."],
     solution = """\$V_{ov}\$ = √(\$I_T/K_n\$) = $(fmt(VOV)). Threshold: $(fmt(ΔVth)). Loads: (\$V_{ov}\$/2)(Δ\$R/R\$) = $(fmt(VosR)).
     Combined: √($(fmtnum(ustrip(u"mV", ΔVth)))² + $(fmtnum(ustrip(u"mV", VosR)))²) mV = $(fmt(total)).""",
     comment = "Load and \$K\$ mismatches scale with \$V_{ov}\$, so low-overdrive pairs (or bipolar pairs) have smaller offsets from them; threshold mismatch shrinks only with larger transistors.")
end

register!(:ota_gain, :differential, "Five-transistor OTA: gain") do rng
    local IT, VDD, λn, λp
    IT = pick(rng, [10, 20, 50, 100, 200]) * u"μA"
    VDD = 3.3u"V"
    λn = pick(rng, [0.01, 0.015, 0.02]) * u"V^-1"; λp = pick(rng, [0.01, 0.015, 0.02]) * u"V^-1"
    VCM = stepped(rng, 1.2, 1.8, 0.1) * u"V"
    Gm = uconvert(u"mS", sqrt(KN * IT))
    Rout = uconvert(u"kΩ", 2 / ((λn + λp) * IT))
    Av = uconvert(NoUnits, Gm * Rout)
    (statement = """The five-transistor OTA below has an ideal tail current \$I_T\$ = $(fmt(IT)), NMOS input transistors with \$K_n\$ = $(fmt(KN))
     and λ_n = $(fmt(λn)), and a PMOS current-mirror load with λ_p = $(fmt(λp)). Find its transconductance \$G_m\$ (output current per
     differential input voltage, output shorted), its output resistance and its open-loop voltage gain \$v_{out}\$/\$v_d\$.""",
     answers = (Gm = Numeric(Gm; rtol=0.02, errors=[Gm / 2 => "the mirror copies the left side's current change to the output, so both halves contribute: \$G_m\$ = \$g_{m1}\$."]),
                Rout = Numeric(Rout; rtol=0.02, errors=[Rout * 2 => "\$r_{o2}\$ and \$r_{o4}\$ are in parallel at the output.", Rout / 2 => "each transistor carries \$I_T\$/2, so \$r_o\$ = 1/(λ\$I_T\$/2)."]),
                Av = Numeric(Av; rtol=0.1)),
     hints = ["Each input transistor carries \$I_T\$/2, so \$g_{m1}\$ = √(\$K_n I_T\$).",
              "\$v_d\$ changes \$i_{d1}\$ by +\$g_{m1}v_d\$/2 and \$i_{d2}\$ by −\$g_{m1}v_d\$/2; the mirror copies the first to the output, so the output current is \$g_{m1}v_d\$.",
              "\$R_{out}\$ = \$r_{o2}\$ ∥ \$r_{o4}\$ with \$r_o\$ = 1/(λ\$I_T\$/2).",
              "Check by simulation: `load_netlist(netlist(p)); simulate(:ac; start=10u\"Hz\", stop=100u\"Hz\", steps=2)` and read `out`'s magnitude. Expect the simulation to come out a few percent higher: the level-1 model's (1 + λ\$V_{DS}\$) factor raises \$g_m\$ and \$r_o\$ a little, which the hand analysis ignores (answers within 10 % are accepted)."],
     solution = """\$G_m\$ = \$g_{m1}\$ = √(\$K_n I_T\$) = $(fmt(Gm)); \$R_{out}\$ = \$r_{o2}\$ ∥ \$r_{o4}\$ = 2/((λ_n + λ_p)\$I_T\$) = $(fmt(Rout)); \$A_v\$ = \$G_m R_{out}\$ = $(fmtnum(Av)).""",
     figure = showfig(OTA_ART, Dict("I1" => IT)),
     netlist = pair_netlist(OTA_ART, Dict("I1" => IT, "N1" => NMOS1, "N2" => NMOS1,
                                          "P3" => (model="pmos1", W=10e-6, L=10e-6), "P4" => (model="pmos1", W=10e-6, L=10e-6)),
                            [level1("nmos1", "nmos", VTH, KN, λn), level1("pmos1", "pmos", -VTH_P, KP_P, λp)], ac_inputs(VCM); VDD),
     comment = """The mirror turns the differential current into a single-ended output without losing half the gain.
     The gain, \$g_m r_o\$/2-ish, is set by λ: longer channels give more.""")
end

register!(:ota_dynamics, :differential, "OTA bandwidth and slew rate") do rng
    IT = pick(rng, [10, 20, 50, 100, 200]) * u"μA"
    CL = pick(rng, [1, 2, 5, 10, 20]) * u"pF"
    Gm = uconvert(u"mS", sqrt(KN * IT))
    GBW = uconvert(u"MHz", Gm / (2π * CL))
    SR = uconvert(u"V/μs", IT / CL)
    Vstep = uconvert(u"mV", IT / Gm)
    (statement = """An OTA with \$G_m\$ = $(fmt(Gm)) (from an NMOS pair with \$K_n\$ = $(fmt(KN)) and \$I_T\$ = $(fmt(IT))) drives a load
     capacitance \$C_L\$ = $(fmt(CL)), which sets its dominant pole. Find its gain-bandwidth product and its slew rate. Connected as a
     unity-gain buffer, above what input step does it slew instead of settling exponentially?""",
     answers = (GBW = Numeric(GBW; rtol=0.02, errors=[uconvert(u"MHz", Gm / CL) => "that's in rad/s; divide by 2π for Hz."]),
                SR = Numeric(SR; rtol=0.02, errors=[SR / 2 => "fully steered, the whole tail current \$I_T\$ reaches the output."]),
                Vstep = Numeric(Vstep; rtol=0.02)),
     hints = ["Unity-gain frequency: \$G_m\$/(2π\$C_L\$).", "Maximum output current is \$I_T\$, so SR = \$I_T/C_L\$.",
              "A step V in a follower first demands a slope V × 2π·GBW = V\$G_m/C_L\$; compare with SR."],
     solution = """GBW = \$G_m\$/(2π\$C_L\$) = $(fmt(GBW)); SR = \$I_T/C_L\$ = $(fmt(SR)). The initial slope of a step V is V\$G_m/C_L\$, which exceeds
     the slew rate for V > \$I_T/G_m\$ = $(fmt(Vstep)) — that is \$V_{ov}\$ (here $(fmt(uconvert(u"mV", sqrt(IT / KN))))).""",
     comment = "Steps larger than about \$V_{ov}\$ overdrive the pair: one side turns off and the output ramps at \$I_T/C_L\$.")
end

register!(:ota_design, :differential, "Design an OTA's tail current and transistor size") do rng
    CL = pick(rng, [1, 2, 5, 10]) * u"pF"
    SR = pick(rng, [1, 2, 5, 10, 20]) * u"V/μs"
    GBW = pick(rng, [1, 2, 5, 10, 20, 50]) * u"MHz"
    IT = uconvert(u"μA", SR * CL)
    Gm = uconvert(u"mS", 2π * GBW * CL)
    Kn = uconvert(u"μA/V^2", Gm^2 / IT)
    WL = uconvert(NoUnits, Kn / KN)
    VOV = uconvert(u"mV", IT / Gm)
    (statement = """Design a five-transistor OTA to drive \$C_L\$ = $(fmt(CL)) with a slew rate of $(fmt(SR)) and a gain-bandwidth
     product of $(fmt(GBW)). Find the tail current, the required \$G_m\$, the input transistors' \$K_n\$, their W/L (the process gives
     $(fmt(KN)) for W/L = 1), and their overdrive.""",
     answers = (IT = Numeric(IT; rtol=0.02), Gm = Numeric(Gm; rtol=0.02), Kn = Numeric(Kn; rtol=0.03), WL = Numeric(WL; rtol=0.03),
                VOV = Numeric(VOV; rtol=0.03)),
     hints = ["Slew rate sets \$I_T\$ = SR × \$C_L\$.", "GBW sets \$G_m\$ = 2π GBW \$C_L\$.", "\$G_m\$ = √(\$K_n I_T\$), so \$K_n\$ = \$G_m^2/I_T\$; \$V_{ov}\$ = \$I_T/G_m\$."],
     solution = """\$I_T\$ = $(fmt(IT)); \$G_m\$ = $(fmt(Gm)); \$K_n\$ = \$G_m^2/I_T\$ = $(fmt(Kn)), W/L = $(fmtnum(WL)); \$V_{ov}\$ = \$I_T/G_m\$ = $(fmt(VOV)).""",
     comment = """$(VOV < 100u"mV" ? "This overdrive is so small that the transistors would really be in weak inversion, where \$G_m\$ can't exceed about κ\$I_T\$/(2\$U_T\$): the square-law design is optimistic." : "A high GBW with a modest slew rate pushes the overdrive down and W/L up; below about 100 mV of overdrive the square law stops applying.")""")
end
