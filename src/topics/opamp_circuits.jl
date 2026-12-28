# ───────────────────────── op-amp circuits by hand analysis ─────────────────────────
# Textbook chapter 2, in its notation: R₁ (input) and R₂ (feedback), ideal gain G*, error
# coefficient ε = A/(1 + A + R₂/R₁), finite rails ±V_R, bias current, offset voltage,
# integrators. Ported and extended from the Octave bank's two op-amp assignments.

topic!(:opamp_circuits, "Op-amp circuits and non-ideal behavior")

const INV_ART = """
                   gnd
                   |
                   OA1-----*---out
                   |       |
   in------R1---*--+       |
                |          |
                +----R2----+
"""
const NONINV_ART = """
   in------+
           |
           OA1-----*---out
           |       |
           |       R2
           |       |
           +-------*
                   |
                   R1
                   |
                  gnd
"""
const DIFFAMP_ART = """
   va---R3---*----+
             |    |
             R4   |
             |    |
            gnd   OA1-----*---out
                  |       |
                  |       |
   vb---R1---*----+       |
             |            |
             +----R2------+
"""
clampv(v, lo, hi) = min(max(v, lo), hi)
ratio(a, b) = ustrip(NoUnits, a / b)

register!(:finite_gain, :opamp_circuits, "Closed-loop gain with finite open-loop gain") do rng
    inv = rand(rng, Bool); R1 = resistor(rng, 1e3, 10e3); r = pick(rng, [2, 3, 4, 5, 10, 20, 50]); R2 = r * R1
    A = pick(rng, [50, 100, 200, 500, 1000]); Gs = inv ? -r : 1 + r; ε = A / (1 + A + r); G = Gs * ε
    name = inv ? "inverting" : "non-inverting"
    (statement = """The $name amplifier below has \$R_1\$ = $(fmt(R1)) and \$R_2\$ = $(fmt(R2)), and its op amp has a low open-loop gain of A = $(A) V/V.
     Find the ideal gain \$G^*\$, the error coefficient ε, and the actual closed-loop gain G (signs matter).""",
     answers = (Gideal = Numeric(float(Gs); rtol=0.005, errors=inv ? [float(r) => "the inverting configuration's gain is negative.", 1.0 + r => "that's the non-inverting gain."] : [float(r) => "the non-inverting gain is 1 + \$R_2\$/\$R_1\$."]),
                epsilon = Numeric(ε; rtol=0.003, errors=[A / (1 + A) => "that's for a voltage follower. The feedback divider matters: ε = A/(1 + A + \$R_2\$/\$R_1\$)."]),
                G = Numeric(G; rtol=0.004)),
     hints = [inv ? "\$G^*\$ = −\$R_2\$/\$R_1\$." : "\$G^*\$ = 1 + \$R_2\$/\$R_1\$.", "ε = A/(1 + A + \$R_2\$/\$R_1\$), the same for both configurations.", "G = \$G^*\$ε."],
     solution = """\$G^*\$ = $(vv(Gs)); ε = $(A)/(1 + $(A) + $(r)) = $(fmtnum(ε, 4)); G = \$G^*\$ε = $(fmtnum(G, 4)) V/V.""",
     figure = showfig(inv ? INV_ART : NONINV_ART, Dict("R1" => R1, "R2" => R2)),
     comment = "The error grows with the closed-loop gain: a circuit that asks for more gain leaves less of it to correct errors.")
end

register!(:gain_correction, :opamp_circuits, "Correct a gain error with the feedback resistor") do rng
    inv = rand(rng, Bool); R1 = resistor(rng, 1e3, 10e3); A = pick(rng, [50, 100, 150, 200, 500]); g = pick(rng, [2, 4, 5, 8, 10, 20])
    r = inv ? g * (1 + A) / (A - g) : (g * (1 + A) - A) / (A - g)
    r0 = inv ? g : g - 1; R2 = uconvert(u"kΩ", r * R1); err = 100 * (1 - A / (1 + A + r0))
    name = inv ? "inverting" : "non-inverting"
    (statement = """You need a closed-loop gain of exactly G = $(inv ? "−" : "+")$(g) V/V from $(inv ? "an" : "a") $name amplifier with \$R_1\$ = $(fmt(R1; sig=4)), but the op amp's open-loop
     gain is only A = $(A) V/V. First, if \$R_2\$ is chosen with the ideal formula, by what percentage does the gain fall short? Then find the value of \$R_2\$ that
     makes the actual gain exact.""",
     answers = (percent_low = Numeric(err; rtol=0.03, errors=[err / 100 => "give it in percent."]),
                R2 = Numeric(R2; rtol=0.002, errors=[uconvert(u"kΩ", r0 * R1) => "that's the ideal formula, which leaves the gain too small."])),
     hints = ["The shortfall is 1 − ε, with ε = A/(1 + A + \$R_2\$/\$R_1\$).",
              "Write x = \$R_2\$/\$R_1\$. Solve $(inv ? "x" : "(1 + x)")·A/(1 + A + x) = $(g) for x."],
     solution = """With the ideal ratio $(r0), ε = $(fmtnum(1 - err / 100, 4)), so the gain is $(fmtnum(err))% low. Solving $(inv ? "x" : "(1 + x)")·A/(1 + A + x) = $(g) gives
     x = \$R_2\$/\$R_1\$ = $(inv ? "$(g)(1 + A)/(A − $(g))" : "($(g)(1 + A) − A)/(A − $(g))") = $(fmtnum(r, 4)), so \$R_2\$ = $(fmt(R2; sig=4)).""",
     figure = showfig(inv ? INV_ART : NONINV_ART, Dict("R1" => R1, "R2" => "?")),
     comment = "Real designs trim \$R_2\$, or simply use an op amp with A ≥ 10⁵, where the correction is far below the resistor tolerance.")
end

register!(:opamp_rails, :opamp_circuits, "Output voltage with supply rails") do rng
    local inv, R1, r, VR, single, vin, v
    want = pick(rng, [:linear, :linear, :high, :low])
    for _ in 1:5000
        inv = rand(rng, Bool); R1 = resistor(rng, 1e3, 10e3); r = pick(rng, [1, 2, 3, 5, 10, 20]); single = rand(rng, Bool)
        VR = pick(rng, [3.3, 5, 9, 12, 15]); vin = stepped(rng, -1.5, 1.5, 0.05); v = (inv ? -r : 1 + r) * vin
        lo = single ? 0.0 : -VR
        st = v > VR * 1.05 ? :high : v < lo - 0.1 ? :low : lo + 0.1 < v < 0.95VR ? :linear : :none
        st == want && abs(v) > 0.1 && break
    end
    lo = single ? 0.0 : -VR; vo = clampv(v, lo, VR)
    st = v > VR ? :high : v < lo ? :low : :linear
    R2 = r * R1; vi = round(vin; digits=2) * u"V"; name = inv ? "inverting" : "non-inverting"
    v0 = (1 + r) * vin; v1 = -r * vin
    (statement = """The $name amplifier below has \$R_1\$ = $(fmt(R1)) and \$R_2\$ = $(fmt(R2)). Its op amp is ideal except for its supply rails, which are $(single ? "+$(VR) V and 0 V" : "+$(VR) V and −$(VR) V").
     The input is \$v_{IN}\$ = $(fmt(vi)) (DC). Is the output in its `:linear` range, or stuck at the `:high` or `:low` rail? What is \$v_{OUT}\$?""",
     answers = (state = Choice(st, [:linear, :high, :low]),
                vout = Numeric(vo * u"V"; rtol=0.01, atol=0.01u"V", errors=st == :linear ? [(inv ? v0 : v1) * u"V" => "check which configuration this is: where does the input go?"] : [v * u"V" => "the output can't go beyond the rails."])),
     hints = ["First ignore the rails and find the ideal output.", "Then compare it with both rails. $(single ? "With a single supply the low rail is 0 V." : "")"],
     solution = """Ideally \$v_{OUT}\$ = $(inv ? "−\$R_2\$/\$R_1\$" : "1 + \$R_2\$/\$R_1\$ times") × $(fmt(vi)) = $(fmtnum(v)) V. $(st == :linear ? "That is between the rails, so the output is linear." : "That is beyond the $(st) rail, so the output stops at $(fmtnum(vo)) V.")""",
     figure = showfig(inv ? INV_ART : NONINV_ART, Dict("R1" => R1, "R2" => R2)),
     comment = "When the output is stuck at a rail the virtual short is gone: \$v^-\$ no longer equals \$v^+\$.")
end

const CURRENT_FB_ART = """
                    gnd
                    |
   +----*----*---+  OA1-----*---out
   |    |    |   |  |       |
  Isig^ RSIG |   +--+       |
   |    |    |              |
  gnd  gnd   +------RF------+
"""
register!(:photodiode_amplifier, :opamp_circuits, "Transresistance amplifier from an op amp") do rng
    RF = resistor(rng, 10e3, 1e6); VR = pick(rng, [3.3, 5.0, 9.0, 12.0]); frac = pick(rng, [0.2, 0.3, 0.4, 0.5, 0.6, 0.8])
    I = round(typeof(1.0u"μA"), uconvert(u"μA", frac * VR * u"V" / RF); sigdigits=2); Rsig = pick(rng, [100, 200, 500, 1000]) * u"kΩ"
    vo = uconvert(u"V", -I * RF); Imax = uconvert(u"μA", VR * u"V" / RF)
    (statement = """A photodiode (signal current \$i_{SIG}\$ = $(fmt(I)) with \$R_{sig}\$ = $(fmt(Rsig)) in parallel) drives the inverting input of an ideal op amp with \$R_F\$ = $(fmt(RF)) and rails at
     ±$(VR) V. The current flows *into* the node at the inverting input. Find the output voltage (with its sign) and how much of the photocurrent flows in \$R_{sig}\$ (`:none`, `:some` or `:all`), and the largest photocurrent
     the circuit can handle.""",
     answers = (vout = Numeric(vo; rtol=0.02, errors=[-vo => "the current flows from the input node through \$R_F\$ *toward* the output, so the output is below ground.", uconvert(u"V", -I * par(RF, Rsig)) => "no current flows in \$R_{sig}\$: the virtual short holds its voltage at zero."]),
                in_Rsig = Choice(:none, [:none, :some, :all]; explain=Dict(:some => "what is the voltage across \$R_{sig}\$?", :all => "then nothing would reach \$R_F\$.")), Imax = Numeric(Imax; rtol=0.02)),
     hints = ["The virtual short holds the inverting input at 0 V. What is the voltage across \$R_{sig}\$?", "All of \$i_{SIG}\$ must therefore flow through \$R_F\$.", "The limit is reached when |\$v_{OUT}\$| = \$V_R\$."],
     solution = """\$v^-\$ = 0, so \$R_{sig}\$ has no voltage across it and carries no current. All of \$i_{SIG}\$ goes through \$R_F\$, so \$v_{OUT}\$ = −\$i_{SIG}R_F\$ = $(fmt(vo)). The limit is
     \$V_R\$/\$R_F\$ = $(fmt(Imax)).""",
     figure = ampfig(CURRENT_FB_ART, Dict("RF" => RF, "RSIG" => Rsig), Dict("Isig" => raw"$i_{SIG}$", "RSIG" => raw"$R_{sig}$")),
     comment = "The virtual short gives this amplifier an input resistance near zero, which is just what a current source wants to see.")
end

register!(:follower_buffer, :opamp_circuits, "Buffer a high-resistance source") do rng
    Rsig = pick(rng, [10, 20, 50, 100, 200, 500]) * u"kΩ"; RL = resistor(rng, 1e3, 10e3); A = pick(rng, [100, 200, 500, 1000, 2000]); Vs = pick(rng, [0.5, 1, 2, 3]) * u"V"
    direct = uconvert(u"mV", Vs * RL / (RL + Rsig)); ε = A / (1 + A); buf = uconvert(u"V", Vs * ε)
    (statement = """A sensor with an open-circuit voltage of $(fmt(Vs)) and \$R_{sig}\$ = $(fmt(Rsig)) must drive a load of $(fmt(RL)). Find the load voltage if the sensor is connected
     directly. Then a voltage follower is placed between them; its op amp has open-loop gain A = $(A) V/V, infinite input resistance and zero output resistance.
     Find the load voltage now, and the error of the buffered voltage relative to $(fmt(Vs)), in percent.""",
     answers = (direct = Numeric(direct; rtol=0.02), buffered = Numeric(buf; rtol=0.0004, errors=[Vs => "that's the ideal op amp. Include the finite gain: ε = A/(1 + A)."]),
                percent_error = Numeric(100 / (1 + A); rtol=0.05)),
     hints = ["Directly: a voltage divider.", "The follower's input draws no current, so its input is the full open-circuit voltage.", "A follower's gain is A/(1 + A)."],
     solution = """Directly: $(fmt(Vs)) × \$R_L\$/(\$R_L\$ + \$R_{sig}\$) = $(fmt(direct)). Buffered: $(fmt(Vs)) × $(A)/$(A + 1) = $(fmt(buf; sig=5)), an error of $(fmtnum(100 / (1 + A)))%.""",
     comment = "A gain of 1 can be the most valuable gain of all: the follower's job is to change resistances, not voltages.")
end

register!(:difference_amplifier, :opamp_circuits, "Difference amplifier with source resistance") do rng
    R1 = resistor(rng, 1e3, 20e3); r = pick(rng, [2, 3, 5, 10, 20]); R2 = r * R1; Rsig = pick(rng, [0.05, 0.1, 0.2, 0.25]) * R1
    vcm = pick(rng, [-2.0, -1.0, 1.0, 2.0, 3.0]); vd = pick(rng, [-1, 1]) * pick(rng, [0.02, 0.05, 0.1, 0.2]); va = vcm + vd / 2; vb = vcm - vd / 2
    vo = r * vd; GL = ustrip(NoUnits, R2 / (R1 + Rsig))
    (statement = """The difference amplifier below is balanced: \$R_1\$ = \$R_3\$ = $(fmt(R1)) and \$R_2\$ = \$R_4\$ = $(fmt(R2)), with an ideal op amp. The inputs are \$v_a\$ = $(fmtnum(va, 4)) V and
     \$v_b\$ = $(fmtnum(vb, 4)) V. Find the output voltage. Then both sources turn out to have an internal resistance of $(fmt(Rsig)). Find the actual differential gain (a positive number), and the
     differential input resistance of the amplifier, seen between \$v_a\$ and \$v_b\$.""",
     answers = (vout = Numeric(vo * u"V"; rtol=0.02, errors=[-vo * u"V" => "\$v_a\$ goes to the non-inverting side, so \$v_{OUT}\$ = +(\$R_2\$/\$R_1\$)(\$v_a\$ − \$v_b\$)."]),
                GL = Numeric(GL; rtol=0.01, errors=[float(r) => "\$R_{sig}\$ is in series with \$R_1\$ and with \$R_3\$."]),
                Rid = Numeric(uconvert(u"kΩ", 2R1); rtol=0.01, errors=[uconvert(u"kΩ", R1 + R1 + R2) => "that's \$R_1\$ + \$R_3\$ + \$R_4\$. For a differential signal, use the virtual short between the op amp's inputs."])),
     hints = ["Balanced: \$v_{OUT}\$ = (\$R_2\$/\$R_1\$)(\$v_a\$ − \$v_b\$). The common-mode part cancels.", "With source resistance, replace \$R_1\$ by \$R_1\$ + \$R_{sig}\$ on both sides.",
              "Between the inputs, current flows through \$R_3\$, across the virtual short, and back through \$R_1\$."],
     solution = """\$v_{OUT}\$ = $(r) × ($(fmtnum(va, 4)) − $(fmtnum(vb, 4))) V = $(fmtnum(vo)) V. With the sources, the gain is \$R_2\$/(\$R_1\$ + \$R_{sig}\$) = $(vv(GL)). The differential input resistance is
     \$R_1\$ + \$R_3\$ = $(fmt(uconvert(u"kΩ", 2R1))).""",
     figure = showfig(DIFFAMP_ART, Dict("R1" => R1, "R3" => R1, "R2" => R2, "R4" => R2)),
     comment = "The modest input resistance is this circuit's weakness, and the reason the instrumentation amplifier puts followers in front of it.")
end

register!(:cmrr_mismatch, :opamp_circuits, "CMRR of a mismatched difference amplifier") do rng
    local R, Gi, Gni, Acm, Ad, cmrr
    for _ in 1:1000
        n = pick(rng, [1, 2, 3, 5, 10]); t() = 1 + pick(rng, [-0.05, -0.02, -0.01, 0.01, 0.02, 0.05])
        R = round.([10t(), 10n * t(), 10t(), 10n * t()]; digits=2)
        Gi = R[2] / R[1]; Gni = (1 + Gi) * R[4] / (R[3] + R[4]); Acm = Gni - Gi; Ad = (Gni + Gi) / 2; cmrr = db(Ad / Acm)
        abs(Acm) > 0.004 && break
    end
    vcm = pick(rng, [1, 2, 5]); vo = uconvert(u"mV", abs(Acm) * vcm * u"V")
    (statement = """The resistors of the difference amplifier below are not quite matched: \$R_1\$ = $(R[1]) kΩ, \$R_2\$ = $(R[2]) kΩ, \$R_3\$ = $(R[3]) kΩ and \$R_4\$ = $(R[4]) kΩ. The op amp is ideal.
     Find the magnitudes of the differential gain \$A_d\$ and the common-mode gain \$A_{CM}\$, the CMRR in dB, and the output amplitude caused by a
     $(vcm) V amplitude common-mode sine.""",
     answers = (Ad = Numeric(Ad; rtol=0.01), Acm = Numeric(abs(Acm); rtol=0.04), CMRR = Numeric(cmrr; rtol=0.0, atol=0.5, errors=[cmrr / 2 => "CMRR is a ratio of voltage gains: use 20 log₁₀."]),
                vout = Numeric(vo; rtol=0.04)),
     hints = ["By superposition, \$|G_i|\$ = \$R_2\$/\$R_1\$ and \$G_{ni}\$ = (1 + \$R_2\$/\$R_1\$) \$R_4\$/(\$R_3\$ + \$R_4\$).",
              "\$A_{CM}\$ = \$G_{ni}\$ − |\$G_i\$| and \$A_d\$ = ½(\$G_{ni}\$ + |\$G_i\$|). Keep at least five digits: \$A_{CM}\$ is a small difference of large numbers.", "CMRR = 20 log₁₀(\$A_d\$/|\$A_{CM}\$|)."],
     solution = """|\$G_i\$| = $(fmtnum(Gi, 5)) and \$G_{ni}\$ = $(fmtnum(Gni, 5)), so \$A_d\$ = $(fmtnum(Ad, 4)), |\$A_{CM}\$| = $(fmtnum(abs(Acm))) and the CMRR is $(fmtdb(cmrr)).
     The common-mode output is $(fmtnum(abs(Acm))) × $(vcm) V = $(fmt(vo)).""",
     figure = showfig(DIFFAMP_ART, Dict("R1" => R[1] * u"kΩ", "R2" => R[2] * u"kΩ", "R3" => R[3] * u"kΩ", "R4" => R[4] * u"kΩ")),
     comment = "Resistors good to 1% limit the CMRR to roughly 40 to 60 dB, however good the op amp is.")
end

register!(:instrumentation_amplifier, :opamp_circuits, "Instrumentation amplifier") do rng
    R1 = resistor(rng, 100, 2e3); r = pick(rng, [4, 5, 9, 10, 19, 20, 49, 50, 99]); R2 = r * R1; r2 = pick(rng, [1, 2, 5, 10])
    base = pick(rng, [40, 46, 50, 54, 60]); AD = (1 + r) * r2; vd = pick(rng, [1, 2, 5]) * 10.0^-(AD > 200 ? 3 : 2) * u"V"; vd = uconvert(u"mV", vd / 2); vcm = pick(rng, [1, 2, 2.5]) * u"V"
    vx = uconvert(u"V", vcm + (1 + r) * vd / 2)
    (statement = """An instrumentation amplifier has pre-amplifier resistors \$2R_1\$ = $(fmt(2R1)) (the shared one) and \$R_2\$ = $(fmt(R2)), followed by a difference amplifier with \$R_4\$/\$R_3\$ = $(r2) whose
     own CMRR is $(base) dB. Find the overall differential gain \$A_D\$ and the overall CMRR in dB. For a differential input \$v_{I1}\$ − \$v_{I2}\$ = $(fmt(vd)) on a common-mode voltage of $(fmt(vcm)), find the
     voltage \$v_X\$ at the output of the first op amp (the one driven by \$v_{I1}\$).""",
     answers = (AD = Numeric(float(AD); rtol=0.01, errors=[float((1 + 2r) * r2) => "the shared resistor is 2\$R_1\$, so the pre-amplifier gain is 1 + 2\$R_2\$/(2\$R_1\$) = 1 + \$R_2\$/\$R_1\$.", float(1 + r) => "also include the difference amplifier's gain."]),
                CMRR = Numeric(base + db(1 + r); rtol=0.0, atol=0.3, errors=[base + db(AD) => "only the *pre-amplifier* gain adds to the CMRR."]),
                vX = Numeric(vx; rtol=0.004, errors=[uconvert(u"V", (1 + r) * (vcm + vd / 2)) => "the common-mode voltage passes through the pre-amplifier with a gain of 1."])),
     hints = ["The pre-amplifier's gain is 1 + \$R_2\$/\$R_1\$, for differential signals only.", "It passes the common mode with a gain of 1, so the CMRR improves by the pre-amplifier's gain.",
              "\$v_X\$ = \$v_{CM}\$ + ½(1 + \$R_2\$/\$R_1\$)(\$v_{I1}\$ − \$v_{I2}\$)."],
     solution = """The pre-amplifier gain is 1 + $(r) = $(1 + r), so \$A_D\$ = $(1 + r) × $(r2) = $(AD) V/V, and the CMRR is $(base) + 20 log₁₀($(1 + r)) = $(fmtdb(base + db(1 + r))).
     \$v_X\$ = $(fmt(vcm)) + ½ × $(1 + r) × $(fmt(vd)) = $(fmt(vx; sig=4)).""",
     comment = "One resistor sets the gain, both inputs have a very high resistance, and the CMRR improves with the gain. That is why this circuit is sold as a single chip.")
end

register!(:bias_current_limit, :opamp_circuits, "Bias current and the largest feedback resistor") do rng
    local Ib, R2, VR, g, VA, vofs
    for _ in 1:1000
        Ib = pick(rng, [0.1, 0.2, 0.5, 1, 2, 5]) * u"μA"; g = pick(rng, [5, 10, 20, 50]); VR = pick(rng, [5.0, 9.0, 12.0]) * u"V"
        VA = pick(rng, [20, 50, 100, 200]) * u"mV"; R2 = resistor(rng, 47e3, 2e6)
        vofs = uconvert(u"V", Ib * R2); g * VA < 0.8VR && 0.05u"V" < vofs < 0.9VR && break
    end
    R2max = uconvert(u"kΩ", (VR - g * VA) / Ib)
    (statement = """An inverting amplifier with gain G = −$(g) V/V uses an op amp that draws a bias current \$I_{bias}\$ = $(fmt(Ib)) into each input. The rails are ±$(fmt(VR)). With \$R_2\$ = $(fmt(R2)) and no
     input signal, what is the output voltage? For an input sine of amplitude $(fmt(VA)), what is the largest \$R_2\$ that keeps the output from clipping?""",
     answers = (Vofs = Numeric(vofs; rtol=0.02, errors=[-vofs => "the current is drawn *out of* the node at the inverting input, through \$R_2\$ from the output, so the output is positive."]),
                R2max = Numeric(R2max; rtol=0.02, errors=[uconvert(u"kΩ", VR / Ib) => "leave room for the signal's own amplitude at the output."])),
     hints = ["With the input grounded, the virtual short puts 0 V across \$R_1\$, so it carries no current.", "All of the bias current comes through \$R_2\$: \$V_{OUT}\$ = \$I_{bias}R_2\$.", "The highest output is \$I_{bias}R_2\$ + |G|\$V_A\$, and it must stay below \$V_R\$."],
     solution = """\$V_{OUT}\$ = \$I_{bias}R_2\$ = $(fmt(vofs)). The signal needs |G|\$V_A\$ = $(fmt(uconvert(u"V", g * VA))), which leaves $(fmt(uconvert(u"V", VR - g * VA))) for the offset: \$R_2\$ < $(fmt(R2max)).""",
     figure = showfig(INV_ART, Dict("R1" => "", "R2" => R2)),
     comment = "A resistor equal to \$R_1\$ ∥ \$R_2\$ in series with the non-inverting input cancels most of this offset, because both bias currents are nearly equal.")
end

register!(:offset_superposition, :opamp_circuits, "Offset voltage, bias current and clipping") do rng
    local inv, R1, r, Vofs, Ib, VR, VA, dc, amp
    for _ in 1:5000
        inv = rand(rng, Bool); R1 = resistor(rng, 1e3, 10e3); r = pick(rng, [20, 50, 100, 200]); Vofs = pick(rng, [-1, 1]) * pick(rng, [2, 4, 5, 6, 8, 10]); Ib = pick(rng, [0.1, 0.2, 0.5, 1.0])
        VR = pick(rng, [5.0, 9.0, 12.0]); VA = pick(rng, [10, 20, 25, 40, 50])
        dc = ((1 + r) * Vofs * 1e-3 + Ib * 1e-6 * r * ustrip(u"Ω", R1)); amp = (inv ? r : 1 + r) * VA * 1e-3
        amp < 0.95VR && abs(abs(dc) + amp - VR) > 0.15VR && abs(dc) > 0.15 && abs(Ib * 1e-6 * r * ustrip(u"Ω", R1)) > 0.05abs(dc) && break
    end
    clips = abs(dc) + amp > VR; R2 = r * R1; pk = min(dc + amp, VR)
    a = (1 + r) * Vofs * 1e-3; b = Ib * 1e-6 * r * ustrip(u"Ω", R1)
    (statement = """$(inv ? "An inverting" : "A non-inverting") amplifier has \$R_1\$ = $(fmt(R1)), \$R_2\$ = $(fmt(R2)) and rails at ±$(fmt(VR * u"V")). Its op amp has an input offset voltage \$V_{ofs}\$ = $(Vofs) mV, modeled as in the textbook
     by \$v_{OUT}\$ = A(\$v^+\$ − \$v^-\$ + \$V_{ofs}\$), and draws a bias current of $(fmt(Ib * u"μA")) into each input. The input is a sine of amplitude $(VA) mV with no DC offset. Find the DC offset at the output, the
     highest voltage the output reaches, and whether the waveform is clipped (`:clipped`, at either rail) or not (`:clean`).""",
     answers = (VOFF = Numeric(dc * u"V"; rtol=0.02, errors=[a * u"V" => "add the bias current's contribution, \$I_{bias}R_2\$.", (r * Vofs * 1e-3 + b) * u"V" => "the offset acts at the non-inverting input, so it is amplified by 1 + \$R_2\$/\$R_1\$ in either configuration."]),
                vmax = Numeric(pk * u"V"; rtol=0.02, atol=0.02u"V", errors=dc + amp > VR ? [(dc + amp) * u"V" => "the output can't go above the rail."] : []),
                waveform = Choice(clips ? :clipped : :clean, [:clipped, :clean])),
     hints = ["Use superposition: the offset voltage, the bias current and the signal each contribute.", "The offset is amplified by 1 + \$R_2\$/\$R_1\$, even in an inverting amplifier.", "The bias current adds +\$I_{bias}R_2\$. Then check both extremes, DC ± amplitude, against the rails."],
     solution = """\$V_{ofs}\$ contributes (1 + $(r)) × $(Vofs) mV = $(fmtnum(a)) V and the bias current \$I_{bias}R_2\$ = $(fmtnum(b)) V, so the DC offset is $(fmtnum(dc)) V. The signal's amplitude is
     $(fmtnum(amp)) V, so the output would swing from $(fmtnum(dc - amp)) V to $(fmtnum(dc + amp)) V: $(clips ? "it clips" : "it stays inside the rails").""",
     figure = showfig(inv ? INV_ART : NONINV_ART, Dict("R1" => R1, "R2" => R2)),
     comment = "In high-gain DC amplifiers the offset is often larger than the signal. AC coupling, trimming or auto-zeroing gets rid of it.")
end

register!(:gain_bandwidth_design, :opamp_circuits, "Gain-bandwidth trade-off") do rng
    A0 = pick(rng, [80, 90, 100, 106, 110, 120]); fc = pick(rng, [1, 2, 5, 10, 20, 50]) * u"Hz"; ft = uconvert(u"MHz", fc * 10^(A0 / 20))
    inv = rand(rng, Bool); r = pick(rng, [4, 9, 10, 19, 20, 49, 50, 99, 100]); fcl = uconvert(u"kHz", ft / (1 + r)); fneed = pick(rng, [20, 50, 100, 200]) * u"kHz"
    rmax = ustrip(NoUnits, ft / fneed) - 1; g = inv ? r : 1 + r
    while rmax < 1
        fneed /= 10; rmax = ustrip(NoUnits, ft / fneed) - 1
    end
    (statement = """An op amp has a DC open-loop gain of $(A0) dB and an open-loop cutoff frequency of $(fmt(fc)). Find its unity-gain frequency \$f_t\$. It is used in $(inv ? "an inverting" : "a non-inverting") amplifier with
     \$R_2\$/\$R_1\$ = $(r): find the closed-loop bandwidth \$f_{CL}\$. If the application needs a bandwidth of at least $(fmt(fneed)), what is the largest gain magnitude this configuration can have?""",
     answers = (ft = Numeric(ft; rtol=0.03, errors=[uconvert(u"MHz", fc * A0) => "convert the gain from dB to V/V first."]),
                fCL = Numeric(fcl; rtol=0.03, errors=inv ? [uconvert(u"kHz", ft / r) => "use 1 + \$R_2\$/\$R_1\$, for the inverting configuration too."] : [uconvert(u"kHz", ft / r) => "use 1 + \$R_2\$/\$R_1\$."]),
                Gmax = Numeric(inv ? rmax : rmax + 1; rtol=0.03)),
     hints = ["\$f_t\$ = \$A_0f_c\$, with \$A_0\$ in V/V.", "\$f_{CL}\$ = \$f_t\$/(1 + \$R_2\$/\$R_1\$) for both configurations.", "Set \$f_{CL}\$ to the required bandwidth and solve for \$R_2\$/\$R_1\$, then turn it into a gain."],
     solution = """\$A_0\$ = $(fmtnum(10^(A0 / 20))) V/V, so \$f_t\$ = $(fmt(ft)) and \$f_{CL}\$ = $(fmt(ft))/$(1 + r) = $(fmt(fcl)). For $(fmt(fneed)), 1 + \$R_2\$/\$R_1\$ = $(fmtnum(rmax + 1)), so |G| is at most
     $(fmtnum(inv ? rmax : rmax + 1)) V/V.""",
     comment = "Need more gain at that bandwidth? Use two stages: each one runs at a lower gain and so keeps more bandwidth.")
end

register!(:full_power_bandwidth, :opamp_circuits, "Slew rate and full-power bandwidth") do rng
    SR = pick(rng, [0.5, 1, 2, 5, 10, 13, 20]) * u"V/μs"; VR = pick(rng, [5, 9, 12, 15]) * u"V"; G = pick(rng, [2, 5, 10, 11, 20])
    fp = uconvert(u"kHz", SR / (2π * VR)); m = pick(rng, [2, 3, 5]); f = round(typeof(1.0u"kHz"), fp * m; sigdigits=2); Vo = uconvert(u"V", SR / (2π * f)); VA = uconvert(u"mV", Vo / G)
    (statement = """An op amp has rails at ±$(fmt(VR)) and a slew rate of $(fmt(ustrip(SR))) V/μs. Find its full-power bandwidth. It is used in an amplifier with a gain of $(G) V/V. At $(fmt(f)), what is the
     largest *input* amplitude that gives an undistorted output? If a larger sine is applied so that the output is fully slew-limited, what waveform appears: `:sine`, `:square` or `:triangle`?""",
     answers = (FPBW = Numeric(fp; rtol=0.03, errors=[uconvert(u"kHz", SR / VR) => "include 2π: the steepest slope of a sine is 2πf times its amplitude."]),
                VAmax = Numeric(VA; rtol=0.03, errors=[uconvert(u"mV", Vo) => "that's the largest *output* amplitude; refer it to the input."]),
                wave = Choice(:triangle, [:sine, :square, :triangle]; explain=Dict(:square => "that's clipping at the rails, a different limit."))),
     hints = ["The steepest slope of \$V_O\$ sin(2πft) is 2πf\$V_O\$.", "FPBW = SR/(2π\$V_R\$).", "At a higher frequency the output amplitude is limited to SR/(2πf). Divide by the gain."],
     solution = """FPBW = SR/(2π\$V_R\$) = $(fmt(fp)). At $(fmt(f)) the output is limited to SR/(2πf) = $(fmt(Vo)), so the input can be at most $(fmt(VA)). Beyond that the output ramps up and down at the slew rate: a triangle.""",
     comment = "Bandwidth and slew rate are separate limits. Small fast signals run into the bandwidth, and large fast signals into the slew rate.")
end

const MILLER_ART = """
                   gnd
                   |
                   OA1-----*---out
                   |       |
   in------R1---*--+       |
                |          |
                +----C2----*
                |          |
                +----RF----+
"""
register!(:miller_integrator, :opamp_circuits, "Miller integrator with a bypass resistor") do rng
    R1 = resistor(rng, 1e3, 47e3); k = pick(rng, [20, 50, 100, 200]); RF = k * R1; C2 = pick(rng, [1, 2.2, 4.7, 10, 22, 47, 100]) * u"nF"
    f1 = uconvert(u"Hz", 1 / (2π * RF * C2)); fu = uconvert(u"kHz", 1 / (2π * R1 * C2)); Vofs = pick(rng, [1, 2, 3, 5]) * u"mV"; m = pick(rng, [0.2, 0.25, 0.5, 2, 4])
    f = round(typeof(1.0u"kHz"), fu * m; sigdigits=2); G = ustrip(NoUnits, fu / f); vof = uconvert(u"V", (1 + k) * Vofs)
    (statement = """The Miller integrator below has \$R_1\$ = $(fmt(R1)), \$C_2\$ = $(fmt(C2)) and a bypass resistor \$R_F\$ = $(fmt(RF)). Above what frequency does it act as an integrator (the corner where \$C_2\$ takes over from \$R_F\$)?
     Find the magnitude of its gain at $(fmt(f)). The op amp has an offset voltage of $(fmt(Vofs)): what DC output does it cause? And if \$R_F\$ were left out, would the DC output be
     `:zero`, the `:same`, or would it drift until it is `:saturated`?""",
     answers = (fcorner = Numeric(f1; rtol=0.03, errors=[uconvert(u"Hz", fu) => "that's the frequency where the gain is 1. The corner is set by \$R_F\$ and \$C_2\$."]),
                gain = Numeric(G; rtol=0.05, errors=[2π * G => "f is in Hz; ω = 2πf.", float(k) => "that's the DC gain."]),
                VOFF = Numeric(vof; rtol=0.02, errors=[uconvert(u"V", k * Vofs) => "the offset sees the non-inverting gain, 1 + \$R_F\$/\$R_1\$."]),
                without = Choice(:saturated, [:zero, :same, :saturated]; explain=Dict(:zero => "the offset acts like a constant input, and an integrator adds it up forever.", :same => "without \$R_F\$ nothing discharges \$C_2\$ at DC."))),
     hints = ["The corner is where 1/(2πf\$C_2\$) = \$R_F\$.", "Well above the corner, |gain| = 1/(2πf\$R_1C_2\$).", "At DC the capacitor is open and the circuit is an inverting amplifier with \$R_F\$. An offset is amplified by 1 + \$R_F\$/\$R_1\$."],
     solution = """The corner is 1/(2π\$R_FC_2\$) = $(fmt(f1)). At $(fmt(f)), |gain| = 1/(2πf\$R_1C_2\$) = $(vv(G)). At DC, \$V_{OUT}\$ = (1 + $(k)) × $(fmt(Vofs)) = $(fmt(vof)). Without \$R_F\$ the offset
     charges \$C_2\$ until the output reaches a rail.""",
     figure = showfig(MILLER_ART, Dict("R1" => R1, "C2" => C2, "RF" => RF)),
     comment = "\$R_F\$ is a compromise: large enough to leave the integration alone, small enough to keep the offset under control.")
end

register!(:switched_capacitor, :opamp_circuits, "Auto-zeroed switched-capacitor amplifier") do rng
    C2 = pick(rng, [0.5, 1, 2]) * u"pF"; g = pick(rng, [2, 4, 5, 8, 10]); C1 = g * C2; Vofs = pick(rng, [-8, -5, -3, 3, 5, 8]) * u"mV"; vin = pick(rng, [-1, 1]) * pick(rng, [0.1, 0.15, 0.2, 0.25]) * u"V"
    Q = uconvert(u"fC", C1 * vin); vo = uconvert(u"V", -g * vin)
    (statement = """An auto-zeroing amplifier works in two phases. In phase 1 the switch across \$C_2\$ is closed and the left side of \$C_1\$ is grounded. In phase 2 the switch across \$C_2\$ opens and the left side of
     \$C_1\$ is connected to \$v_{IN}\$. The op amp has an offset \$V_{OFS}\$ = $(fmt(Vofs)), modeled as a source at its non-inverting input. With \$C_1\$ = $(fmt(C1)), \$C_2\$ = $(fmt(C2)) and \$v_{IN}\$ = $(fmt(vin)), find: the
     voltage of node \$v_n\$ (the inverting input) during phase 1; the charge that \$v_{IN}\$ pushes into the left plate of \$C_1\$ in phase 2 (with its sign); and the change in \$v_{OUT}\$ from phase 1 to phase 2.""",
     answers = (vn = Numeric(uconvert(u"mV", Vofs); rtol=0.01, errors=[0.0u"mV" => "the virtual short makes \$v_n\$ equal to the non-inverting input, which sits at \$V_{OFS}\$."]),
                dQ = Numeric(Q; rtol=0.01, errors=[uconvert(u"fC", C1 * (vin - Vofs)) => "both plates matter: the right plate stays at \$V_{OFS}\$ in both phases, so only the change on the left counts."]),
                dVout = Numeric(vo; rtol=0.01, errors=[-vo => "pushing positive charge into \$C_1\$ pulls the output down.", uconvert(u"V", -(1 + g) * vin) => "the ratio is \$C_1\$/\$C_2\$."])),
     hints = ["With \$C_2\$ shorted, the op amp is a voltage follower.", "\$v_n\$ stays at \$V_{OFS}\$ in phase 2 as well, so the charge moved is \$C_1\$ times the change on the left plate.", "Node \$v_n\$ floats, so the same charge has to pass through \$C_2\$: Δ\$v_{OUT}\$ = −\$C_1v_{IN}\$/\$C_2\$."],
     solution = """In phase 1, \$v_n\$ = \$V_{OFS}\$ = $(fmt(uconvert(u"mV", Vofs))). In phase 2 the left plate moves from 0 to $(fmt(vin)), so ΔQ = \$C_1v_{IN}\$ = $(fmt(Q)). That charge moves through \$C_2\$: Δ\$v_{OUT}\$ = −(\$C_1\$/\$C_2\$)\$v_{IN}\$ = $(fmt(vo)).
     The offset doesn't appear in it.""",
     comment = "The gain is a ratio of capacitors, which chips can match to better than 0.1%, and the offset cancels itself every cycle.")
end
