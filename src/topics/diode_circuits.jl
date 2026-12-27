# ───────────────────────── diode circuits ─────────────────────────
# Textbook chapter 3: switch and constant-drop models, the test-point and linearized
# iterations, rectifiers, envelope detector, regulators and the clamp. Ported and extended
# from the Octave bank's "diodes" assignment.

topic!(:diode_circuits, "Diode circuits")

const VF0 = 0.7u"V"
V(x) = float(x) * u"V"

const MAX_ART = """
   va---D1>---*
              |
   vb---D2>---*---vc
              |
              R1
              |
             gnd
"""
const MIN_ART = """
             vdd
              |
              R1
              |
   va---<D1---*---vc
              |
   vb---<D2---*
"""
register!(:diode_logic, :diode_circuits, "Which diode is on? The larger or smaller of two voltages") do rng
    mx = rand(rng, Bool); VDD = 10.0; R = resistor(rng, 1e3, 10e3)
    a = pick(rng, 2:0.5:8); b = pick(rng, [x for x in 2:0.5:8 if abs(x - a) >= 1])
    on = (mx ? a > b : a < b) ? :d1 : :d2; vc = mx ? max(a, b) - 0.7 : min(a, b) + 0.7
    I = uconvert(u"mA", (mx ? vc : VDD - vc) * u"V" / R); ideal = mx ? max(a, b) : min(a, b)
    (statement = """In the circuit below, \$v_A\$ = $(a) V and \$v_B\$ = $(b) V$(mx ? "" : ", \$V_{DD}\$ = 10 V") and \$R_1\$ = $(fmt(R)). Use the 0.7 V constant-drop model. Which diode conducts (`:d1`, `:d2` or `:both`)? Find \$v_C\$ and the current in \$R_1\$.""",
     answers = (on = Choice(on, [:d1, :d2, :both]; explain=Dict(:both => "if both conducted, \$v_C\$ would have to be 0.7 V from \$v_A\$ and from \$v_B\$ at once.")),
                vC = Numeric(V(vc); rtol=0.01, errors=[V(ideal) => "that's the ideal-switch answer. Include the 0.7 V drop.", V(mx ? ideal + 0.7 : ideal - 0.7) => "check the direction of the drop: current flows from anode to cathode, from the higher voltage to the lower."]),
                IR = Numeric(I; rtol=0.02)),
     hints = ["Start with ideal switches. Assume one diode is on, find \$v_C\$, and check whether the other one is really reverse biased.", mx ? "The highest anode wins." : "The lowest cathode wins.", "Then add the 0.7 V drop to the diode that is on."],
     solution = """The diode with the $(mx ? "higher anode" : "lower cathode") voltage conducts and reverse biases the other: $(uppercase(string(on))) is on. \$v_C\$ = $(ideal) V $(mx ? "−" : "+") 0.7 V = $(fmtnum(vc)) V, and the current is
     $(mx ? "\$v_C\$/\$R_1\$" : "(\$V_{DD}\$ − \$v_C\$)/\$R_1\$") = $(fmt(I)).""",
     figure = showfig(mx ? MAX_ART : MIN_ART, Dict("R1" => R)),
     comment = "This circuit computes the $(mx ? "maximum" : "minimum") of its inputs, $(mx ? "less" : "plus") a diode drop. With logic levels it is $(mx ? "an OR" : "an AND") gate.")
end

const REG_ART = """
   in---R1---*---out
             |
             D1v
             |
            gnd
"""
"The current through a diode with test point (V0, I0), ideality n, fed from VS through R."
function diode_solve(VS, R, V0, I0; n=1.0)
    lo, hi = 1e-12, ustrip(u"A", VS / R)
    f(i) = ustrip(u"V", VS) - i * ustrip(u"Ω", R) - ustrip(u"V", V0) - n * ustrip(u"V", UT) * log(i / ustrip(u"A", I0))
    for _ in 1:200
        m = (lo + hi) / 2
        f(m) > 0 ? (lo = m) : (hi = m)
    end
    I = lo * u"A"
    (uconvert(u"mA", I), VS - I * R |> u"V")
end

register!(:diode_test_point, :diode_circuits, "Test-point method with iteration") do rng
    V0 = V(stepped(rng, 0.6, 0.75, 0.01)); I0 = pick(rng, [0.5, 1, 2, 5, 10]) * u"mA"; n = pick(rng, [1.0, 1.2, 1.5, 1.8, 2.0]); VS = V(pick(rng, [1.2, 1.5, 1.8, 2.5, 3.3, 5.0])); R = resistor(rng, 220, 22e3)
    ID, VD = diode_solve(VS, R, V0, I0; n)
    I1 = uconvert(u"mA", (VS - V0) / R); V1 = uconvert(u"V", V0 + n * UT * log(ustrip(NoUnits, I1 / I0)))
    (statement = """A diode's data sheet gives one test point: \$V_0\$ = $(fmt(V0)) at \$I_0\$ = $(fmt(I0)), with ideality factor n = $(n). In the circuit below, \$v_{IN}\$ = $(fmt(VS)) and \$R_1\$ = $(fmt(R)). Starting from \$v_D\$ = \$V_0\$,
     iterate by hand until the diode voltage changes by less than 0.1 mV. Find the final diode voltage and current. Use \$U_T\$ = $(fmt(UT)).""",
     answers = (VD = Numeric(VD; rtol=0.002, errors=abs(V1 - VD) > 0.004VD ? [V1 => "that's after one round. Keep iterating."] : []), ID = Numeric(ID; rtol=0.01, errors=abs(I1 - ID) > 0.02ID ? [I1 => "that's the first estimate. Update \$v_D\$ and repeat."] : [])),
     hints = ["The two equations are \$i_D\$ = (\$v_{IN}\$ − \$v_D\$)/\$R_1\$ and \$v_D\$ = \$V_0\$ + n\$U_T\$ ln(\$i_D\$/\$I_0\$).", "You don't need \$I_S\$: the test point replaces it.", "In Julia, repeat `ID = (VIN - VD)/R; VD = V0 + n*UT*log(ID/I0)` until it settles."],
     solution = """Round 1: \$i_D\$ = $(fmt(I1)), \$v_D\$ = $(fmt(V1; sig=5)). It settles at \$v_D\$ = $(fmt(VD; sig=5)), \$i_D\$ = $(fmt(ID; sig=4)).""",
     figure = showfig(REG_ART, Dict("R1" => R)),
     comment = "Each round shrinks the error by roughly n\$U_T\$/(\$v_{IN}\$ − \$v_D\$), so the iteration is quick when the resistor drops much more than the thermal voltage.")
end

register!(:diode_linearized, :diode_circuits, "One round of the linearized iteration") do rng
    VS = V(pick(rng, [1.5, 2.0, 2.5, 3.0, 4.0, 5.0])); R = pick(rng, [0.68, 1.0, 1.2, 1.5, 1.8, 2.2, 2.7]) * u"kΩ"
    i0 = 1.0u"mA"; r0 = 26.0u"Ω"; Vth0 = VF0 - i0 * r0; i = (VS - Vth0) / (R + r0); v1 = uconvert(u"V", Vth0 + i * r0)
    i1 = uconvert(u"mA", i0 * exp(ustrip(NoUnits, (v1 - VF0) / UT))); r1 = uconvert(u"Ω", UT / i1); If, Vf = diode_solve(VS, R, VF0, i0)
    (statement = """A diode has \$v_D\$ = 0.7 V at \$i_D\$ = 1 mA, with n = 1 and \$U_T\$ = $(fmt(UT)). In the circuit below, \$v_{IN}\$ = $(fmt(VS)) and \$R_1\$ = $(fmt(R)). Start from the operating point (0.7 V, 1 mA), where \$r_d\$ = 26 Ω, and replace
     the diode with its linearized model. Solve that linear circuit for the new diode voltage \$v_D^{(1)}\$. Then use the diode's *exponential* equation to find the new current \$i_D^{(1)}\$ and the new small-signal resistance \$r_d^{(1)}\$.""",
     answers = (vD = Numeric(v1; rtol=0.001, errors=[Vf => "that's the final, converged answer. The question asks for the first round."]),
                iD = Numeric(i1; rtol=0.03, errors=[uconvert(u"mA", i) => "that's the current of the *linear* model. Put \$v_D^{(1)}\$ into the exponential."]), rd = Numeric(r1; rtol=0.03)),
     hints = ["The linearized diode is a voltage source \$V_D\$ − \$I_Dr_d\$ = 0.674 V in series with \$r_d\$ = 26 Ω.", "\$v_D^{(1)}\$ = 0.674 V + 26 Ω × (\$v_{IN}\$ − 0.674 V)/(\$R_1\$ + 26 Ω).", "\$i_D^{(1)}\$ = 1 mA × exp((\$v_D^{(1)}\$ − 0.7 V)/\$U_T\$), and \$r_d\$ = \$U_T\$/\$i_D\$."],
     solution = """The linear circuit gives \$v_D^{(1)}\$ = $(fmt(v1; sig=5)). Then \$i_D^{(1)}\$ = $(fmt(i1)) and \$r_d^{(1)}\$ = $(fmt(r1)). (Repeating converges to $(fmt(Vf; sig=5)), $(fmt(If; sig=4)).)""",
     figure = showfig(REG_ART, Dict("R1" => R)),
     comment = "This is Newton's method, and it is what SPICE does at every operating point: linearize, solve the linear circuit, re-linearize.")
end

const RECT_ART = """
   in---D1>---*---out
              |
              R1
              |
             gnd
"""
register!(:half_wave_rectifier, :diode_circuits, "Half-wave rectifier, plain and precision") do rng
    VP = pick(rng, [1.5, 2, 2.5, 3, 4, 5, 8, 10, 12]); R = resistor(rng, 1e3, 10e3)
    pk = VP - 0.7; frac = (180 - 2asind(0.7 / VP)) / 360 * 100
    (statement = """The half-wave rectifier below has \$R_1\$ = $(fmt(R)) and a sine input of amplitude $(VP) V. Using the 0.7 V model, find the peak output voltage, the peak diode current, the largest reverse voltage the diode has to withstand, and the percentage of
     each period during which the diode conducts. If the diode were placed in the feedback loop of an op amp (a precision rectifier), what would the peak output be?""",
     answers = (Vpeak = Numeric(V(pk); rtol=0.01, errors=[V(VP) => "subtract the diode drop."]), Ipeak = Numeric(uconvert(u"mA", V(pk) / R); rtol=0.02),
                PIV = Numeric(V(VP); rtol=0.01, errors=[V(pk) => "when the diode is off, no current flows, so the output is 0 and the whole input is across the diode."]),
                percent_on = Numeric(frac; rtol=0.0, atol=0.7, errors=[50.0 => "it conducts for a bit less than half the period: only while \$v_{IN}\$ > 0.7 V."]), Vprecision = Numeric(V(VP); rtol=0.01)),
     hints = ["\$v_{OUT}\$ = max(0, \$v_{IN}\$ − 0.7 V).", "The diode turns on at the angle where $(VP) sin θ = 0.7, and off at 180° − θ.", "In a precision rectifier the op amp's gain hides the diode drop."],
     solution = """The peak is $(VP) − 0.7 = $(fmtnum(pk)) V and the peak current is $(fmt(uconvert(u"mA", V(pk) / R))). At the negative peak the diode blocks $(VP) V. It turns on at θ = arcsin(0.7/$(VP)) = $(fmtnum(asind(0.7 / VP)))°, so it conducts for (180 − 2θ)/360 = $(fmtnum(frac))% of the period.
     The precision rectifier's peak is $(VP) V.""",
     figure = showfig(RECT_ART, Dict("R1" => R)),
     comment = "For signals below 0.7 V the plain rectifier gives nothing at all. That is when the precision rectifier earns its op amp.")
end

const ENV_ART = """
   in---D1>---*----*---out
              |    |
              R1   C1
              |    |
             gnd  gnd
"""
register!(:envelope_detector, :diode_circuits, "Envelope detector: droop and time constant") do rng
    VP = pick(rng, [2, 3, 5, 8, 10]); f = pick(rng, [1, 2, 5, 10, 20, 50, 100, 200, 500]) * u"kHz"; R = resistor(rng, 1e3, 100e3); m = pick(rng, [4, 5, 8, 10, 20])
    C = m / (f * R); C = round(typeof(1.0u"nF"), uconvert(u"nF", C); sigdigits=2); τ = uconvert(u"μs", R * C); T = 1 / f
    pk = VP - 0.7; droop = pk * (1 - exp(-ustrip(NoUnits, T / τ))); t10 = uconvert(u"μs", τ * log(10)); target = pick(rng, [1, 2, 5]); Cmin = uconvert(u"nF", T / (R * -log(1 - target / 100)))
    (statement = """The envelope detector below has \$R_1\$ = $(fmt(R)) and \$C_1\$ = $(fmt(C)). Its input is a $(fmt(f)) carrier with a peak of $(VP) V. Use the 0.7 V model, and assume that the capacitor charges to the peak once per period and discharges through \$R_1\$ for the *whole* period.
     By how much does the output droop in each period? If the carrier suddenly stops, how long does the output take to fall to 10% of its value? What \$C_1\$ would limit the droop to $(target)% of the peak output?""",
     answers = (droop = Numeric(V(droop); rtol=0.03, errors=[V(VP * (1 - exp(-ustrip(NoUnits, T / τ)))) => "the capacitor charges to one diode drop below the input's peak."]),
                t10 = Numeric(t10; rtol=0.02, errors=[τ => "after one time constant 37% is left. Solve \$e^{-t/RC}\$ = 0.1."]), C = Numeric(Cmin; rtol=0.03)),
     hints = ["The peak output is $(VP) V − 0.7 V.", "Discharge: \$v_{OUT}(t)\$ = \$v_{peak} e^{-t/R_1C_1}\$. Put in t = 1/f.", "For the last part, solve \$e^{-T/R_1C}\$ = $(1 - target / 100)."],
     solution = """\$R_1C_1\$ = $(fmt(τ)) and T = $(fmt(uconvert(u"μs", T))). The droop is $(fmtnum(pk)) V × (1 − \$e^{-T/RC}\$) = $(fmt(V(droop))). It falls to 10% after \$R_1C_1\$ ln 10 = $(fmt(t10)). For $(target)%, C = T/(−\$R_1\$ ln $(1 - target / 100)) = $(fmt(Cmin)).""",
     figure = showfig(ENV_ART, Dict("R1" => R, "C1" => C)),
     comment = "A longer time constant means less ripple, but a slower response when the envelope falls. An AM receiver has to balance the two.")
end

register!(:bridge_rectifier, :diode_circuits, "Full-wave bridge rectifier with a filter capacitor") do rng
    VP = pick(rng, [6, 8.5, 9, 10, 12, 12.6, 17]); f = pick(rng, [50, 60]) * u"Hz"; R = resistor(rng, 100, 2.2e3); pct = pick(rng, [2, 5, 10])
    pk = VP - 1.4; IL = uconvert(u"mA", V(pk) / R); dV = pk * pct / 100; C = uconvert(u"μF", IL / (2f * V(dV)))
    (statement = """A bridge rectifier is fed by a $(fmt(f)) sine of amplitude $(VP) V and drives a load of $(fmt(R)). Use the 0.7 V model. Find the peak output voltage, the largest reverse voltage across any one diode, and the ripple frequency at the output. A capacitor across the load should limit the
     peak-to-peak ripple to $(pct)% of the peak output: find C, assuming the load current stays at its peak value for the whole time between charging pulses.""",
     answers = (Vpeak = Numeric(V(pk); rtol=0.01, errors=[V(VP - 0.7) => "two diodes conduct in series."]),
                PIV = Numeric(V(VP - 0.7); rtol=0.01, errors=[V(2VP - 0.7) => "that's for a center-tapped rectifier. In a bridge, a blocking diode sees the output plus one drop."]),
                fripple = Numeric(2.0f; rtol=0.01, errors=[1.0f => "both half cycles charge the capacitor."]), C = Numeric(C; rtol=0.03, errors=[2C => "the capacitor is recharged twice per period."])),
     hints = ["The current passes through two diodes.", "Follow a loop from the input, through a blocking diode and a conducting one: the reverse voltage is the output plus 0.7 V.", "Between charging pulses the capacitor loses Q = I·t, with t = 1/(2f), so ΔV = I/(2fC)."],
     solution = """The peak output is $(VP) − 1.4 = $(fmtnum(pk)) V. An off diode sees $(fmtnum(pk)) + 0.7 = $(fmtnum(VP - 0.7)) V. Ripple is at 2f = $(fmt(2f)). The load current is $(fmt(IL)), so C = I/(2fΔV) = $(fmt(IL))/($(fmt(2f)) × $(fmt(V(dV)))) = $(fmt(C)).""",
     comment = "The constant-current assumption overestimates C slightly, so the real ripple is a bit smaller: a safe approximation.")
end

register!(:diode_regulator, :diode_circuits, "Multi-diode regulator: design and line regulation") do rng
    N = pick(rng, [2, 3, 4, 5]); I = pick(rng, [0.5, 1, 2, 5]) * u"mA"; VDD = pick(rng, [5, 6, 9, 10, 12, 15]); VDD - 0.7N < 1.5 && (VDD += 4)
    R = uconvert(u"kΩ", V(VDD - 0.7N) / I); rd = uconvert(u"Ω", UT / I); LR = ustrip(NoUnits, N * rd / (R + N * rd)); rip = pick(rng, [0.1, 0.2, 0.25, 0.5]); vo = uconvert(u"mV", V(rip) * LR)
    (statement = """A regulator is made from $(N) identical diodes in series, fed through a resistor R from \$V_{DD}\$ = $(VDD) V. Each diode has \$V_D\$ = 0.7 V at the design current of $(fmt(I)), with n = 1 and \$U_T\$ = $(fmt(UT)). Find R, and the line regulation \$LR\$ = Δ\$V_{OUT}\$/Δ\$V_{DD}\$ as a plain ratio.
     If \$V_{DD}\$ carries a ripple of amplitude $(fmt(V(rip))), what is the ripple amplitude at the output?""",
     answers = (R = Numeric(R; rtol=0.01, errors=[uconvert(u"kΩ", V(VDD) / I) => "the resistor only drops \$V_{DD}\$ − \$V_{OUT}\$."]), LR = Numeric(LR; rtol=0.03, errors=[ustrip(NoUnits, rd / (R + rd)) => "there are $(N) diodes in series, so $(N)\$r_d\$.", 0.7N / VDD => "that's the ratio of the DC values. Regulation is about small *changes*: use \$r_d\$."]), ripple = Numeric(vo; rtol=0.03)),
     hints = ["\$V_{OUT}\$ = $(N) × 0.7 V, and R carries the design current.", "Small-signal: each diode is \$r_d\$ = \$U_T\$/\$I_D\$, so the output is a divider of $(N)\$r_d\$ against R."],
     solution = """\$V_{OUT}\$ = $(fmtnum(0.7N)) V, so R = ($(VDD) − $(fmtnum(0.7N))) V/$(fmt(I)) = $(fmt(R)). \$r_d\$ = $(fmt(rd)), so LR = $(N)\$r_d\$/(R + $(N)\$r_d\$) = $(fmtnum(LR)), and the output ripple is $(fmt(vo)).""",
     comment = "Substituting R and \$r_d\$, LR ≈ N\$U_T\$/(\$V_{DD}\$ − \$V_{OUT}\$). The current cancels: only headroom improves the regulation of this circuit.")
end

const CLAMP_ART = """
   in---C1---*---out
             |
             D1^
             |
            gnd
"""
register!(:clamp, :diode_circuits, "DC restoration with a clamped capacitor") do rng
    VP = pick(rng, [2, 2.5, 3, 4, 5]); Vo = pick(rng, [-2.0, -1.0, 0.0, 0.5, 1.0]); Vo > VP - 1.2 && (Vo = 0.0); on = 0.6
    vmin = Vo - VP; Vc = -on - vmin
    (statement = """The clamp circuit below is driven by a sine of amplitude $(VP) V with a DC offset of $(Vo) V. The diode conducts very little below a forward voltage of 0.6 V, so treat it as a switch that turns on at 0.6 V. After many periods, find the lowest and highest values of \$v_{OUT}\$, and the
     DC voltage stored on the capacitor, \$V_C\$ = \$v_{OUT}\$ − \$v_{IN}\$.""",
     answers = (vmin = Numeric(V(-on); rtol=0.02, errors=[V(on) => "the diode's cathode is at the output, so it conducts when the output is *below* ground."]),
                vmax = Numeric(V(-on + 2VP); rtol=0.01, errors=[V(2VP) => "that's for an ideal diode. The lowest point sits at −0.6 V."]), VC = Numeric(V(Vc); rtol=0.01, errors=[V(-vmin) => "that's for an ideal diode; a real one stops charging 0.6 V sooner."])),
     hints = ["The capacitor charges only while the diode conducts, which is when \$v_{OUT}\$ < −0.6 V.", "After many periods the lowest point of the output just reaches −0.6 V.", "The capacitor adds a constant, so the output keeps the input's peak-to-peak swing of $(2VP) V."],
     solution = """The lowest point of the output settles at −0.6 V. The swing stays $(2VP) V, so the highest point is $(fmtnum(2VP - on)) V. The input's lowest point is $(fmtnum(vmin)) V, so \$V_C\$ = −0.6 − ($(fmtnum(vmin))) = $(fmtnum(Vc)) V.""",
     figure = showfig(CLAMP_ART, Dict("C1" => "")),
     comment = "The output no longer depends on the input's DC offset. Analog video used this trick to restore the black level of every line.")
end
