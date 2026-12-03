# ───────────────────────── single-transistor amplifiers ─────────────────────────
# From the "Small-Signal Analysis and Design" lecture and MOS_amplifier_configurations:
# g_m = √(2K I_D) = K V_ov, r_o = 1/(λ I_D), and the common-source, common-gate and
# source-follower gains and resistances. Circuit problems bias the gate with a source (DC
# plus AC 1 V), and their level-1 models have λ = 0, so the hand analysis is exact and an
# AC simulation reads the gain straight off the output node.

topic!(:amplifiers, "Single-transistor MOSFET amplifiers")

const CS_ART = """
             vdd
              |
              RD
              |
              *--@out
              |
     +------|N1
     |        |
     Vg      gnd
     |
    gnd
"""

const DEGEN_CS_ART = """
             vdd
              |
              RD
              |
              *--@out
              |
     +------|N1
     |        |
     Vg       *--@s
     |        |
    gnd       RS
              |
             gnd
"""

const SF_ART = """
             vdd
              |
     +------|N1
     |        |
     Vg       *--@out
     |        |
    gnd       RS
              |
             gnd
"""

const CG_ART = """
             vdd
              |
              RD
              |
              *--@out
              |
     +------|N1
     |        |
     Vb       Vin
     |        |
    gnd      gnd
"""

gate_source(V) = "DC $(float(ustrip(u"V", V))) AC 1"
amp_hint() = "Check by simulation: `load_netlist(netlist(p)); simulate(:ac; start=100u\"Hz\", stop=1u\"kHz\", steps=2)`; the gate source has an AC amplitude of 1 V, so the output's AC magnitude is the gain."
amp_note() = "Use \$K_n\$ = $(fmt(KN)), \$V_{th}\$ = $(fmt(VTH)), and ignore channel-length modulation and the body effect."

# A gate bias and drain resistor that keep the transistor saturated, with a gain in range
function cs_bias(rng; RS=0.0u"Ω", mingain=3)
    for _ in 1:5000
        VDD = pick(rng, [3.0, 5.0, 9.0, 12.0]) * u"V"
        VG = VTH + stepped(rng, 0.2, 1.5, 0.05) * u"V"
        RD = resistor(rng, 1e3, 100e3)
        v = ustrip(u"Ω", RS) == 0 ? VG - VTH : first(roots(0.5KN * RS, 1.0, -(VG - VTH)))
        ID = 0.5KN * v^2
        VS = ID * RS; VD = VDD - ID * RD
        KN * v * RD / (1 + KN * v * RS) >= mingain && VD - VS > v + 0.3u"V" && VD < VDD - 0.2u"V" && return (; VDD, VG, RD, VOV=uconvert(u"V", v),
            ID=uconvert(u"μA", ID), VD=uconvert(u"V", VD), gm=uconvert(u"mS", KN * v))
    end
    error("no bias found")
end

register!(:cs_gain, :amplifiers, "Common-source amplifier gain") do rng
    b = cs_bias(rng)
    Av = uconvert(NoUnits, -b.gm * b.RD)
    (statement = """In the common-source amplifier below, \$V_{DD}\$ = $(fmt(b.VDD)), the gate is biased at
     \$V_G\$ = $(fmt(b.VG)) and \$R_D\$ = $(fmt(b.RD)). Find the bias current \$I_D\$, the drain voltage \$V_D\$, the
     transconductance \$g_m\$ and the small-signal gain \$A_v\$ = \$v_{out}\$/\$v_g\$ (with its sign). $(amp_note())""",
     answers = (ID = Numeric(b.ID; rtol=0.02), VD = Numeric(b.VD; rtol=0.02),
                gm = Numeric(b.gm; rtol=0.02, errors=[uconvert(u"mS", 0.5KN * b.VOV) => "\$g_m\$ = d\$I_D\$/d\$V_{GS}\$ = \$K_n V_{ov}\$, without the ½."]),
                Av = Numeric(Av; rtol=0.02, errors=[-Av => "a common-source stage inverts: \$A_v\$ = −\$g_m R_D\$."])),
     hints = ["\$I_D\$ = ½\$K_n\$(\$V_G\$ − \$V_{th}\$)², and \$V_D\$ = \$V_{DD}\$ − \$I_D R_D\$; check \$V_D\$ > \$V_{ov}\$.",
              "\$g_m\$ = \$K_n V_{ov}\$ = √(2\$K_n I_D\$).",
              "\$A_v\$ = −\$g_m R_D\$ (with \$r_o\$ → ∞).", amp_hint()],
     solution = """\$V_{ov}\$ = $(fmt(b.VOV)), \$I_D\$ = $(fmt(b.ID)), \$V_D\$ = $(fmt(b.VD)) (saturated, since \$V_D\$ > \$V_{ov}\$).
     \$g_m\$ = \$K_n V_{ov}\$ = $(fmt(b.gm)), so \$A_v\$ = −\$g_m R_D\$ = $(fmtnum(Av)).""",
     figure = showfig(CS_ART, Dict("RD" => b.RD, "Vg" => "")),
     netlist = mos_netlist(CS_ART, Dict("RD" => b.RD, "Vg" => gate_source(b.VG), "N1" => NMOS1); VDD=b.VDD),
     comment = """\$g_m R_D\$ = 2\$I_D R_D/V_{ov}\$: the gain is twice the drop across \$R_D\$ divided by the overdrive. More gain
     needs more headroom or a smaller overdrive.""")
end

register!(:cs_degenerated, :amplifiers, "Common-source gain with source degeneration") do rng
    RS = resistor(rng, 100, 4.7e3)
    b = cs_bias(rng; RS, mingain=2)
    Av = uconvert(NoUnits, -b.gm * b.RD / (1 + b.gm * RS))
    (statement = """The common-source amplifier below has \$V_{DD}\$ = $(fmt(b.VDD)), \$V_G\$ = $(fmt(b.VG)),
     \$R_D\$ = $(fmt(b.RD)) and \$R_S\$ = $(fmt(RS)). Find \$I_D\$, \$g_m\$ and the gain \$A_v\$ = \$v_{out}\$/\$v_g\$. $(amp_note())""",
     answers = (ID = Numeric(b.ID; rtol=0.02, errors=[uconvert(u"μA", 0.5KN * (b.VG - VTH)^2) => "\$R_S\$ raises the source: \$V_{GS}\$ = \$V_G\$ − \$I_D R_S\$."]),
                gm = Numeric(b.gm; rtol=0.02),
                Av = Numeric(Av; rtol=0.02, errors=[uconvert(NoUnits, -b.gm * b.RD) => "the undegenerated gain; \$R_S\$ divides it by 1 + \$g_m R_S\$.",
                                                    uconvert(NoUnits, -b.RD / RS) => "−\$R_D/R_S\$ is the limit for large \$g_m R_S\$; here include 1/\$g_m\$: −\$R_D\$/(1/\$g_m\$ + \$R_S\$)."])),
     hints = ["Bias: solve ½\$K_n R_S V_{ov}^2\$ + \$V_{ov}\$ − (\$V_G\$ − \$V_{th}\$) = 0 for \$V_{ov}\$.",
              "\$A_v\$ = −\$g_m R_D\$/(1 + \$g_m R_S\$) = −\$R_D\$/(1/\$g_m\$ + \$R_S\$).", amp_hint()],
     solution = """\$V_{ov}\$ = $(fmt(b.VOV)), \$I_D\$ = $(fmt(b.ID)), \$g_m\$ = $(fmt(b.gm)) (1/\$g_m\$ = $(fmt(uconvert(u"kΩ", 1 / b.gm)))).
     \$A_v\$ = −\$R_D\$/(1/\$g_m\$ + \$R_S\$) = $(fmtnum(Av)).""",
     figure = showfig(DEGEN_CS_ART, Dict("RD" => b.RD, "RS" => RS, "Vg" => "")),
     netlist = mos_netlist(DEGEN_CS_ART, Dict("RD" => b.RD, "RS" => RS, "Vg" => gate_source(b.VG), "N1" => NMOS1); VDD=b.VDD),
     comment = "Degeneration trades gain for predictability: when \$g_m R_S\$ ≫ 1 the gain is just −\$R_D/R_S\$, set by resistors rather than the transistor.")
end

register!(:source_follower, :amplifiers, "Source follower") do rng
    local VDD, VG, RS, v, ID
    for _ in 1:5000
        VDD = pick(rng, [3.0, 5.0, 9.0, 12.0]) * u"V"
        VG = stepped(rng, 1.0, ustrip(u"V", VDD) - 0.5, 0.25) * u"V"
        RS = resistor(rng, 1e3, 100e3)
        v = first(roots(0.5KN * RS, 1.0, -(VG - VTH)))
        ID = 0.5KN * v^2
        v > 0.1u"V" && break
    end
    gm = uconvert(u"mS", KN * v); VS = uconvert(u"V", ID * RS)
    Av = uconvert(NoUnits, gm * RS / (1 + gm * RS))
    Rout = uconvert(u"kΩ", 1 / (gm + 1 / RS))
    (statement = """In the source follower below, \$V_{DD}\$ = $(fmt(VDD)), \$V_G\$ = $(fmt(VG)) and \$R_S\$ = $(fmt(RS)).
     Find the output's DC level \$V_S\$, the gain \$A_v\$ = \$v_{out}\$/\$v_g\$ and the output resistance. $(amp_note())""",
     answers = (VS = Numeric(VS; rtol=0.02, errors=[uconvert(u"V", VG - VTH) => "\$V_S\$ sits \$V_{th}\$ + \$V_{ov}\$ below the gate, not just \$V_{th}\$."]),
                Av = Numeric(Av; rtol=0.01, errors=[1.0 => "close, but the gain is \$g_m R_S\$/(1 + \$g_m R_S\$), a little below 1."]),
                Rout = Numeric(Rout; rtol=0.02, errors=[uconvert(u"kΩ", 1 / gm) => "1/\$g_m\$ is in parallel with \$R_S\$."])),
     hints = ["Bias: \$I_D\$ = ½\$K_n\$(\$V_G\$ − \$I_D R_S\$ − \$V_{th}\$)², a quadratic in \$V_{ov}\$.",
              "\$A_v\$ = \$g_m R_S\$/(1 + \$g_m R_S\$); looking into the source you see 1/\$g_m\$, in parallel with \$R_S\$.", amp_hint()],
     solution = """\$V_{ov}\$ = $(fmt(uconvert(u"V", v))), \$I_D\$ = $(fmt(uconvert(u"μA", ID))), \$V_S\$ = $(fmt(VS)), \$g_m\$ = $(fmt(gm)).
     \$A_v\$ = \$g_m R_S\$/(1 + \$g_m R_S\$) = $(fmtnum(Av)); \$R_{out}\$ = (1/\$g_m\$) ∥ \$R_S\$ = $(fmt(Rout)).""",
     figure = showfig(SF_ART, Dict("RS" => RS, "Vg" => "")),
     netlist = mos_netlist(SF_ART, Dict("RS" => RS, "Vg" => gate_source(VG), "N1" => NMOS1); VDD),
     comment = "A follower doesn't amplify voltage; it buffers: infinite input resistance, low output resistance. With the body effect its gain is lower still, at most 1/(1 + η).")
end

register!(:common_gate, :amplifiers, "Common-gate amplifier") do rng
    local VDD, VB, RD, v, ID, VD
    for _ in 1:5000
        VDD = pick(rng, [3.0, 5.0, 9.0, 12.0]) * u"V"
        VB = VTH + stepped(rng, 0.2, 1.2, 0.05) * u"V"
        RD = resistor(rng, 1e3, 100e3)
        v = VB - VTH; ID = 0.5KN * v^2; VD = VDD - ID * RD
        KN * v * RD >= 3 && VD > v + 0.3u"V" && VD < VDD - 0.2u"V" && break
    end
    gm = uconvert(u"mS", KN * v)
    Av = uconvert(NoUnits, gm * RD)
    Rin = uconvert(u"kΩ", 1 / gm)
    (statement = """In the common-gate amplifier below, \$V_{DD}\$ = $(fmt(VDD)), the gate is held at \$V_B\$ = $(fmt(VB)),
     \$R_D\$ = $(fmt(RD)), and the input source \$V_{in}\$ (0 V DC) drives the source terminal. Find \$g_m\$, the gain
     \$A_v\$ = \$v_{out}\$/\$v_{in}\$ (with its sign) and the input resistance seen by \$V_{in}\$. $(amp_note())""",
     answers = (gm = Numeric(gm; rtol=0.02), Av = Numeric(Av; rtol=0.02, errors=[-Av => "common gate doesn't invert: raising the source lowers \$V_{GS}\$, \$I_D\$ falls and the drain rises."]),
                Rin = Numeric(Rin; rtol=0.02)),
     hints = ["\$I_D\$ = ½\$K_n\$(\$V_B\$ − \$V_{th}\$)², \$g_m\$ = \$K_n V_{ov}\$.",
              "A rise \$v_{in}\$ at the source lowers \$I_D\$ by \$g_m v_{in}\$: \$A_v\$ = +\$g_m R_D\$ and \$R_{in}\$ = 1/\$g_m\$.",
              "Check by simulation: `load_netlist(netlist(p)); simulate(:ac; start=100u\"Hz\", stop=1u\"kHz\", steps=2)`; \$V_{in}\$ has AC amplitude 1 V, so `out`'s magnitude is the gain and the magnitude of \$V_{in}\$'s current is 1/\$R_{in}\$."],
     solution = """\$V_{ov}\$ = $(fmt(uconvert(u"V", v))), \$I_D\$ = $(fmt(uconvert(u"μA", ID))), \$g_m\$ = $(fmt(gm)). \$A_v\$ = \$g_m R_D\$ = $(fmtnum(Av)),
     \$R_{in}\$ = 1/\$g_m\$ = $(fmt(Rin)).""",
     figure = showfig(CG_ART, Dict("RD" => RD, "Vb" => VB, "Vin" => "")),
     netlist = mos_netlist(CG_ART, Dict("RD" => RD, "Vb" => VB, "Vin" => "DC 0 AC 1", "N1" => NMOS1); VDD),
     comment = "Same gain magnitude as common source, but a low input resistance: good for taking in a current (e.g. from a photodiode) or as the top of a cascode.")
end

register!(:intrinsic_gain, :amplifiers, "Common source with a current-source load") do rng
    ID = decade(rng, 1e-6, 1e-3; mantissas=(1, 2, 5)) * u"A"
    λ = pick(rng, [0.02, 0.05, LAMBDA / u"V^-1", 0.1]) * u"V^-1"
    gm = uconvert(u"mS", sqrt(2KN * ID)); ro = uconvert(u"kΩ", 1 / (λ * ID))
    Av = uconvert(NoUnits, -gm * ro)
    (statement = """A common-source NMOS amplifier is loaded by an ideal current source of $(fmt(ID)). With \$K_n\$ = $(fmt(KN))
     and λ = $(fmt(λ)), find \$g_m\$, \$r_o\$, the gain and the output resistance.""",
     answers = (gm = Numeric(gm; rtol=0.02), ro = Numeric(ro; rtol=0.02),
                Av = Numeric(Av; rtol=0.03, errors=[-Av => "common source inverts."]), Rout = Numeric(ro; rtol=0.02)),
     hints = ["An ideal current source is an open circuit for signals, so the only load is the transistor's own \$r_o\$.",
              "\$A_v\$ = −\$g_m r_o\$; \$R_{out}\$ = \$r_o\$."],
     solution = """\$g_m\$ = √(2\$K_n I_D\$) = $(fmt(gm)), \$r_o\$ = 1/(λ\$I_D\$) = $(fmt(ro)), so \$A_v\$ = −\$g_m r_o\$ = $(fmtnum(Av)) and \$R_{out}\$ = $(fmt(ro)).""",
     comment = "This is the most gain one transistor can give. Its huge output resistance means any real load will pull it down, which is why a follower often comes next.")
end

register!(:follower_body_effect, :amplifiers, "Source follower with the body effect") do rng
    gm = pick(rng, [0.2, 0.5, 1.0, 2.0]) * u"mS"
    RS = resistor(rng, 1e3, 100e3)
    η = pick(rng, [0.1, 0.15, 0.2, 0.25, 0.3])
    Av = uconvert(NoUnits, gm * RS / (1 + (1 + η) * gm * RS))
    Rout = uconvert(u"kΩ", 1 / ((1 + η) * gm + 1 / RS))
    (statement = """A source follower's transistor has \$g_m\$ = $(fmt(gm)) and body-effect factor η = $(η)
     (\$g_{mb}\$ = η\$g_m\$); its body is grounded and its source load is \$R_S\$ = $(fmt(RS)). Ignoring \$r_o\$, find the gain
     and the output resistance.""",
     answers = (Av = Numeric(Av; rtol=0.01, errors=[uconvert(NoUnits, gm * RS / (1 + gm * RS)) => "include \$g_{mb}\$: the source's own motion also changes the current."]),
                Rout = Numeric(Rout; rtol=0.02)),
     hints = ["The small-signal current is \$g_m\$(\$v_g\$ − \$v_s\$) − \$g_{mb} v_s\$, and it flows through \$R_S\$.",
              "\$A_v\$ = \$g_m R_S\$/(1 + (\$g_m\$ + \$g_{mb}\$)\$R_S\$); \$R_{out}\$ = \$R_S\$ ∥ 1/(\$g_m\$ + \$g_{mb}\$)."],
     solution = """\$A_v\$ = \$g_m R_S\$/(1 + (1 + η)\$g_m R_S\$) = $(fmtnum(Av)) (it can't exceed 1/(1 + η) = $(fmtnum(1 / (1 + η))));
     \$R_{out}\$ = \$R_S\$ ∥ 1/((1 + η)\$g_m\$) = $(fmt(Rout)).""",
     comment = "Tying the body to the source (possible for a PMOS in its own n-well) removes the body effect and brings the gain back toward 1.")
end

register!(:cs_design, :amplifiers, "Design a common-source stage") do rng
    local VDD, ID, A, RD, VOV, VD
    for _ in 1:5000
        VDD = pick(rng, [3.0, 5.0, 9.0, 12.0]) * u"V"
        ID = pick(rng, [20, 50, 100, 200, 500]) * u"μA"
        A = pick(rng, [5, 10, 15, 20, 30, 50])
        VOV = sqrt(2ID / KN)
        RD = A / (KN * VOV)
        VD = VDD - ID * RD
        VD > VOV + 0.3u"V" && break
    end
    VG = uconvert(u"V", VTH + VOV); RD = uconvert(u"kΩ", RD); VD = uconvert(u"V", VD)
    (statement = """Design the common-source amplifier below (\$V_{DD}\$ = $(fmt(VDD))) for a bias current of
     $(fmt(ID)) and a gain of −$(A) V/V: find the gate bias \$V_G\$ and \$R_D\$, and the resulting drain voltage. $(amp_note())""",
     answers = (VG = Numeric(VG; rtol=0.01), RD = Numeric(RD; rtol=0.02), VD = Numeric(VD; rtol=0.02)),
     hints = ["\$V_{ov}\$ = √(2\$I_D/K_n\$), and \$V_G\$ = \$V_{th}\$ + \$V_{ov}\$.",
              "\$|A_v|\$ = \$g_m R_D\$ with \$g_m\$ = 2\$I_D/V_{ov}\$.",
              "Check that \$V_D\$ = \$V_{DD}\$ − \$I_D R_D\$ stays above \$V_{ov}\$; then verify the design with `netlist` from the `:cs_gain` problem's circuit, or your own."],
     solution = """\$V_{ov}\$ = $(fmt(uconvert(u"V", VOV))) so \$V_G\$ = $(fmt(VG)); \$g_m\$ = $(fmt(uconvert(u"mS", KN * VOV))), \$R_D\$ = $(A)/\$g_m\$ = $(fmt(RD)),
     and \$V_D\$ = $(fmt(VD)) — saturated.""",
     figure = showfig(CS_ART, Dict("RD" => "R_D", "Vg" => "V_G")),
     comment = "In practice you'd pick the nearest standard resistor and adjust \$V_G\$; the gain depends on \$V_{ov}\$, so it is sensitive to \$V_{th}\$ unless the stage is degenerated.")
end

register!(:configuration_choice, :amplifiers, "Choosing a configuration") do rng
    case = pick(rng, [(:common_source, "an inverting voltage gain stage with high input resistance"),
                      (:source_follower, "a buffer that drives a low-resistance load from a high-resistance node"),
                      (:common_gate, "an input stage that takes in a current from a low-impedance source and turns it into a voltage"),
                      (:source_follower, "a level shifter that moves a signal down by about one \$V_{GS}\$ with nearly unity gain"),
                      (:common_source, "the stage with the most voltage gain from a single transistor"),
                      (:common_gate, "a non-inverting stage with gain \$g_m R_D\$ and input resistance about 1/\$g_m\$")])
    (statement = """Which single-transistor configuration fits best (`:common_source`, `:common_gate` or
     `:source_follower`)? Needed: $(case[2]).""",
     answers = (config = Choice(case[1], [:common_source, :common_gate, :source_follower];
                                explain = Dict(:common_source => "common source: high input resistance, inverting gain −\$g_m R_D\$, high output resistance.",
                                               :common_gate => "common gate: low input resistance 1/\$g_m\$, non-inverting gain \$g_m R_D\$.",
                                               :source_follower => "source follower: high input resistance, gain just under 1, low output resistance 1/\$g_m\$.")),),
     hints = ["Input at gate, output at drain: common source. Input at source: common gate. Output at source: follower.",
              "Compare the input and output resistances each one offers."],
     solution = """`:$(case[1])`.""",
     comment = "Real amplifiers chain these: e.g. a common-source gain stage followed by a source follower to drive the load.")
end

register!(:cs_lambda_bias, :amplifiers, "How much does (1 + λV_DS) matter?") do rng
    local VDD, VG, RD, λ, VOV, a, ID, VD
    for _ in 1:5000
        VDD = pick(rng, [5.0, 9.0, 12.0]) * u"V"
        VG = VTH + stepped(rng, 0.2, 1.0, 0.05) * u"V"
        RD = resistor(rng, 1e3, 100e3)
        λ = pick(rng, [0.05, 0.08, 0.1, 0.15, 0.2]) * u"V^-1"
        VOV = VG - VTH
        a = 0.5KN * VOV^2                                   # the current without the λ factor
        ID = a * (1 + λ * VDD) / (1 + a * λ * RD)           # with it: I = a(1 + λ(V_DD − I R_D))
        VD = VDD - ID * RD
        VD > VOV + 0.3u"V" && VDD - a * RD > VOV + 0.3u"V" && KN * VOV * RD >= 4 && break
    end
    a = uconvert(u"μA", a); ID = uconvert(u"μA", ID); VD = uconvert(u"V", VD)
    gm0 = uconvert(u"mS", KN * VOV); ro0 = uconvert(u"kΩ", 1 / (λ * a))
    Av0 = uconvert(NoUnits, -gm0 * RD * ro0 / (RD + ro0))
    gm = uconvert(u"mS", 2ID / VOV)                          # = K_n V_ov (1 + λV_DS)
    ro = uconvert(u"kΩ", 1 / (λ * a))                         # level-1: ∂I/∂V_DS = λ·½K_nV_ov²
    Av = uconvert(NoUnits, -gm * RD * ro / (RD + ro))
    VD0 = uconvert(u"V", VDD - a * RD)
    err = 100 * (abs(Av0) - abs(Av)) / abs(Av)
    (statement = """The common-source amplifier below has \$V_{DD}\$ = $(fmt(VDD)), \$V_G\$ = $(fmt(VG)) and \$R_D\$ = $(fmt(RD)). Its transistor
     follows the level-1 model \$I_D\$ = ½\$K_n\$(\$V_{GS}\$ − \$V_{th}\$)²(1 + λ\$V_{DS}\$) with \$K_n\$ = $(fmt(KN)), \$V_{th}\$ = $(fmt(VTH)) and
     a large λ = $(fmt(λ)).

     1. *Textbook shortcut:* ignore the (1 + λ\$V_{DS}\$) factor in the bias. Find \$I_{D0}\$, and the gain using \$g_m\$ = \$K_n V_{ov}\$ and
        \$r_o\$ = 1/(λ\$I_{D0}\$).
     2. *Consistent level-1 analysis:* include the factor. Find the bias current \$I_D\$ and drain voltage, then \$g_m\$ = ∂\$I_D\$/∂\$V_{GS}\$
        and \$r_o\$ = (∂\$I_D\$/∂\$V_{DS}\$)⁻¹ from the same equation, and the gain.

     By how many percent does the shortcut overstate (positive) or understate (negative) the gain's magnitude?""",
     answers = (ID0 = Numeric(a; rtol=0.01), Av0 = Numeric(Av0; rtol=0.02),
                ID = Numeric(ID; rtol=0.01, errors=[uconvert(u"μA", a * (1 + λ * VD0)) => "close, but \$V_{DS}\$ itself depends on \$I_D\$: solve \$I_D\$ = a(1 + λ(\$V_{DD}\$ − \$I_D R_D\$)) for \$I_D\$ rather than using the shortcut's \$V_{DS}\$ (or iterate until it settles)."]),
                VD = Numeric(VD; rtol=0.01),
                gm = Numeric(gm; rtol=0.01, errors=[gm0 => "that's the shortcut's \$K_n V_{ov}\$; differentiating the full equation keeps the (1 + λ\$V_{DS}\$) factor: \$g_m\$ = 2\$I_D/V_{ov}\$."]),
                ro = Numeric(ro; rtol=0.01, errors=[uconvert(u"kΩ", 1 / (λ * ID)) => "1/(λ\$I_D\$) is the usual approximation; the exact derivative is λ·½\$K_n V_{ov}^2\$ = λ\$I_D\$/(1 + λ\$V_{DS}\$)."]),
                Av = Numeric(Av; rtol=0.01),
                error_pct = Numeric(err; atol=1.0, rtol=0.0)),
     hints = ["Let a = ½\$K_n V_{ov}^2\$ (the shortcut's current). Then \$I_D\$ = a(1 + λ\$V_{DS}\$) with \$V_{DS}\$ = \$V_{DD}\$ − \$I_D R_D\$: linear in \$I_D\$, so \$I_D\$ = a(1 + λ\$V_{DD}\$)/(1 + aλ\$R_D\$).",
              "∂\$I_D\$/∂\$V_{GS}\$ = \$K_n V_{ov}\$(1 + λ\$V_{DS}\$) = 2\$I_D/V_{ov}\$; ∂\$I_D\$/∂\$V_{DS}\$ = λa.",
              "Gain: −\$g_m\$(\$R_D\$ ∥ \$r_o\$) in both cases, with each analysis's own \$g_m\$ and \$r_o\$.",
              "Check by simulation (the netlist uses this same level-1 model): `load_netlist(netlist(p)); simulate(:op)` for the bias, then `simulate(:ac; start=100u\"Hz\", stop=1u\"kHz\", steps=2)` for the gain."],
     solution = """*Shortcut:* \$I_{D0}\$ = a = ½\$K_n V_{ov}^2\$ = $(fmt(a)) (so \$V_D\$ ≈ $(fmt(VD0))), \$g_m\$ = $(fmt(gm0)), \$r_o\$ = $(fmt(ro0)), \$A_v\$ = $(fmtnum(Av0)).

     *Consistent:* \$I_D\$ = a(1 + λ\$V_{DD}\$)/(1 + aλ\$R_D\$) = $(fmt(ID)), \$V_D\$ = $(fmt(VD)) (\$V_{DS}\$ = \$V_D\$, so 1 + λ\$V_{DS}\$ = $(fmtnum(ustrip(NoUnits, 1 + λ * VD)))).
     \$g_m\$ = 2\$I_D/V_{ov}\$ = $(fmt(gm)); \$r_o\$ = 1/(λa) = $(fmt(ro)); \$A_v\$ = −\$g_m\$(\$R_D\$ ∥ \$r_o\$) = $(fmtnum(Av)).

     The shortcut's gain is off by $(round(err, digits=1)) %.""",
     figure = showfig(CS_ART, Dict("RD" => RD, "Vg" => "")),
     netlist = mos_netlist(CS_ART, Dict("RD" => RD, "Vg" => gate_source(VG), "N1" => NMOS1); VDD, lambda=λ),
     comment = """The factor raises the bias current (so \$V_D\$ drops, a lot when \$R_D\$ is large) and multiplies \$g_m\$ by
     (1 + λ\$V_{DS}\$). Curiously, the shortcut's \$r_o\$ = 1/(λ\$I_{D0}\$) is *exactly* the level-1 derivative 1/(λa), so the whole gain
     error comes from \$g_m\$: the shortcut understates the gain by roughly the factor 1 + λ\$V_{DS}\$. Simulators always include
     it, so expect hand and SPICE results to differ by about λ\$V_{DS}\$ — and treat a bigger gap as a sign of a real mistake.""")
end
