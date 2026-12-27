# ───────────────────────── MOSFET amplifier stages with r_o ─────────────────────────
# Textbook chapter 5, second half: gain as an open-circuit gain times a coupling ratio,
# resistance into the drain and the source, active bias, mirrors, feedback bias, and the
# high-frequency limits of the common-source stage.

topic!(:amplifier_stages, "MOSFET amplifier stages, bias and bandwidth")

const DEV = (k = 500.0u"μA/V^2", Vth = 0.5u"V")
rdrain(gm, ro, RS) = uconvert(u"kΩ", RS + ro + ustrip(NoUnits, gm * ro) * RS)
rsource(gm, ro, RD) = uconvert(u"kΩ", (RD + ro) / (1 + ustrip(NoUnits, gm * ro)))

const CSDEG_ART = """
             vdd
              |
              RD
              |
              *---out
              |
   in--------|N1
              |
              *----+
              |    |
              RS   CB
              |    |
             gnd  gnd
"""
register!(:cs_degeneration_bypass, :amplifier_stages, "Degenerated common source, with and without bypass") do rng
    local VDD, k, Vth, λ, RD, RS, VG, ID, VD, VS, VOV
    for _ in 1:20000
        VDD = pick(rng, [3.3, 5.0, 9.0]); k = kval(rng); Vth = vthval(rng); λ = pick(rng, [0.01, 0.02, 0.04, 0.05]) * u"V^-1"; RD = resistor(rng, 4.7e3, 100e3); RS = resistor(rng, 1e3, 47e3); VG = stepped(rng, 1.0, 3.0, 0.05)
        VG - ustrip(u"V", Vth) > 0.2 || continue
        ID = degen_ID(k, RS, V(VG) - Vth); VD = V(VDD) - uconvert(u"V", ID * RD); VS = uconvert(u"V", ID * RS); VOV = V(VG) - Vth - VS
        VD - VS > 1.5VOV && λ * (VD - VS) < 0.13 && VOV > 0.1u"V" && V(0.8VDD) > VD > V(0.25VDD) && RS < RD && break
    end
    gm = gmof(k, ID); ro = roof(λ, ID); A0 = ustrip(NoUnits, gm * ro); Rd = rdrain(gm, ro, RS); A1 = -A0 * ratio(RD, RD + Rd); A2 = -A0 * ratio(RD, RD + ro)
    (statement = """The amplifier below has \$V_{DD}\$ = $(VDD) V, \$R_D\$ = $(fmt(RD)), \$R_S\$ = $(fmt(RS)) and a DC gate voltage of \$V_{IN}\$ = $(fmtnum(VG)) V. The device has k = $(fmt(k)), \$V_{th}\$ = $(fmt(Vth)) and λ = $(fmt(λ)). Ignoring λ in the DC analysis, find \$I_D\$ and the DC output voltage. Then find the small-signal gain at low
     frequency, where \$C_B\$ is an open circuit, and at high frequency, where it is a short. Include \$r_o\$.""",
     answers = (ID = Numeric(ID; rtol=0.02, errors=[uA(k * (V(VG) - Vth)^2 / 2) => "\$R_S\$ raises the source voltage: \$V_{OV}\$ = \$V_G\$ − \$I_DR_S\$ − \$V_{th}\$."]), VOUT = Numeric(VD; rtol=0.02),
                Alow = Numeric(A1; rtol=0.03, errors=[A2 => "that's the bypassed gain.", -A1 => "a common-source stage inverts."]), Ahigh = Numeric(A2; rtol=0.03, errors=[-A2 => "a common-source stage inverts."])),
     hints = ["Bias: with x = √\$I_D\$, x = (−1 + √(1 + 2k\$R_S\$(\$V_G\$ − \$V_{th}\$)))/(\$R_S\$√(2k)).", "\$g_m\$ = √(2k\$I_D\$) and \$r_o\$ = 1/(λ\$I_D\$).", "The gain is −\$g_mr_o\$ × \$R_D\$/(\$R_D\$ + \$R_{down}\$), where \$R_{down}\$ = \$R_S\$ + \$r_o\$ + \$g_mr_oR_S\$, or just \$r_o\$ when \$R_S\$ is bypassed."],
     solution = """\$I_D\$ = $(fmt(ID)) and \$V_{OUT}\$ = $(fmt(VD)) (saturated: \$V_{DS}\$ = $(fmt(VD - VS)) > \$V_{OV}\$ = $(fmt(VOV))). \$g_m\$ = $(fmt(gm)), \$r_o\$ = $(fmt(ro)), \$g_mr_o\$ = $(fmtnum(A0)). Without bypass \$R_{down}\$ = $(fmt(Rd)) and the gain is $(vv(A1)). With bypass \$R_{down}\$ = \$r_o\$ and the
     gain is $(vv(A2)).""",
     figure = showfig(CSDEG_ART, Dict("RD" => RD, "RS" => RS, "CB" => "")),
     netlist = mos_netlist(CSDEG_ART, Dict("RD" => RD, "RS" => RS, "CB" => 1.0u"mF", "N1" => NMOS1); VDD=V(VDD), kn=k, vth=Vth, lambda=λ) |> n -> replace(n, r"^\.end"m => "VIN in 0 DC $(float(VG)) AC 1\n.end"),
     comment = "The bypass capacitor gives you both: a bias point steadied by \$R_S\$ at DC, and the full gain for signals.")
end

const CSACT_ART = """
             vdd
              |
   vb--------|P1
              |
              *---out
              |
   in--------|N1
              |
             gnd
"""
register!(:cs_active_load, :amplifier_stages, "Common source with a PMOS current-source load") do rng
    k = kval(rng); λn, λp = pick(rng, [(0.02, 0.04), (0.05, 0.1), (0.04, 0.05), (0.05, 0.08), (0.1, 0.2), (0.1, 0.1)]); ID = pick(rng, [10, 20, 40, 50, 100, 200]) * u"μA"; RL = pick(rng, [100, 220, 470, 1000]) * u"kΩ"
    gm = gmof(k, ID); rn = roof(λn * u"V^-1", ID); rp = roof(λp * u"V^-1", ID); Ro = par(rn, rp); A0 = -ustrip(NoUnits, gm * rn); A = -ustrip(NoUnits, gm * Ro); AL = A * ratio(RL, RL + Ro)
    (statement = """In the amplifier below the PMOS device supplies the bias current \$I_D\$ = $(fmt(ID)). The NMOS device has k = $(fmt(k)) and \$λ_n\$ = $(λn) V⁻¹; the PMOS device has \$λ_p\$ = $(λp) V⁻¹. Both are saturated. Find the gain if the PMOS device were an *ideal* current source, the actual gain and output resistance, and the gain when a load of $(fmt(RL)) is
     connected (through a large capacitor).""",
     answers = (Aideal = Numeric(A0; rtol=0.02, errors=[-A0 => "the stage inverts."]), Avo = Numeric(A; rtol=0.02, errors=[-A => "the stage inverts."]), Rout = Numeric(Ro; rtol=0.02, errors=[uconvert(u"kΩ", rn + rp) => "for signals \$V_{DD}\$ is ground, so the two output resistances are in parallel."]), AL = Numeric(AL; rtol=0.03, errors=[-AL => "the stage inverts."])),
     hints = ["\$g_m\$ = √(2k\$I_D\$) of the NMOS device; its gate is the input.", "The output sees \$r_{on}\$ looking down and \$r_{op}\$ looking up.", "A load adds a voltage divider with \$R_{out}\$."],
     solution = """\$g_m\$ = $(fmt(gm)), \$r_{on}\$ = $(fmt(rn)), \$r_{op}\$ = $(fmt(rp)). Ideal source: −\$g_mr_{on}\$ = $(vv(A0)). Actual: \$R_{out}\$ = \$r_{on}\$ ∥ \$r_{op}\$ = $(fmt(Ro)) and \$A_{vo}\$ = $(vv(A)). With the load: $(vv(AL)).""",
     figure = showfig(CSACT_ART, Dict()),
     comment = "High gain comes with high output resistance. Such a stage can drive a gate easily, but a resistor ruins it, and that is what source followers are for.")
end

register!(:terminal_resistances, :amplifier_stages, "Resistance looking into the drain and the source") do rng
    ID = pick(rng, [20, 50, 100, 200, 500]) * u"μA"; k = kval(rng); λ = pick(rng, [0.02, 0.05, 0.1]) * u"V^-1"; gm = gmof(k, ID); ro = roof(λ, ID); A = ustrip(NoUnits, gm * ro)
    RS = resistor(rng, 470, 10e3); RD = pick(rng, [0.1, 0.5, 1, 2]) * ro; RD = round(typeof(1.0u"kΩ"), RD; sigdigits=2)
    r1 = rdrain(gm, ro, RS); r2 = rsource(gm, ro, RD); rc = rdrain(gm, ro, ro)
    (statement = """A saturated NMOS device carries $(fmt(ID)) and has k = $(fmt(k)) and λ = $(fmt(λ)). Its gate is at signal ground. Find the small-signal resistance looking into its drain when a resistance of $(fmt(RS)) connects its source to ground, and the resistance looking into its source when a resistance of $(fmt(RD)) connects its drain to
     signal ground. In a *cascode*, the resistor under the source is replaced by a second, identical device with its gate and source at signal ground. What is the resistance looking into the drain of the top device?""",
     answers = (Rdrain = Numeric(r1; rtol=0.02, errors=[uconvert(u"kΩ", ro + RS) => "the voltage across the source resistor also acts on \$v_{gs}\$: include the \$g_mr_oR_S\$ term."]),
                Rsource = Numeric(r2; rtol=0.03, errors=[uconvert(u"kΩ", 1 / gm) => "1/\$g_m\$ is right only when the drain resistance is much less than \$r_o\$. Use (\$R_D\$ + \$r_o\$)/(1 + \$g_mr_o\$)."]),
                Rcascode = Numeric(rc; rtol=0.03, errors=[uconvert(u"kΩ", 2ro) => "the top device multiplies the resistance under it by its intrinsic gain."])),
     hints = ["\$g_m\$ = √(2k\$I_D\$), \$r_o\$ = 1/(λ\$I_D\$).", "\$R_{drain}\$ = \$R_S\$ + \$r_o\$ + \$g_mr_oR_S\$ and \$R_{source}\$ = (\$R_D\$ + \$r_o\$)/(1 + \$g_mr_o\$).", "In the cascode, the resistance under the source is the lower device's own \$r_o\$."],
     solution = """\$g_m\$ = $(fmt(gm)), \$r_o\$ = $(fmt(ro)), \$g_mr_o\$ = $(fmtnum(A)). \$R_{drain}\$ = $(fmt(r1)); \$R_{source}\$ = $(fmt(r2)). The cascode has \$R_S\$ = \$r_o\$, so \$R_{drain}\$ = 2\$r_o\$ + \$g_mr_o^2\$ = $(fmt(rc)).""",
     comment = "With these two formulas you can find the gain and output resistance of nearly any stage by inspection.")
end

const CGSTAGE_ART = """
             vdd
              |
              RD
              |
              *---out
              |
   vg--------|N1
              |
              *---RS---in
"""
register!(:cg_stage, :amplifier_stages, "Common-gate amplifier with source resistance") do rng
    local VDD, k, Vth, λ, RD, RS, VG, VIN, ID, VD, VS, VOV
    for _ in 1:20000
        VDD = pick(rng, [3.3, 5.0]); k = kval(rng); Vth = vthval(rng); λ = pick(rng, [0.01, 0.02, 0.04, 0.05]) * u"V^-1"; RD = resistor(rng, 10e3, 100e3); RS = resistor(rng, 1e3, 10e3); VG = pick(rng, [1.5, 1.8, 2.0, 2.5]); VIN = stepped(rng, 0.2, 1.6, 0.05)
        x = V(VG - VIN) - Vth; x > 0.15u"V" || continue
        ID = degen_ID(k, RS, x); VS = V(VIN) + uconvert(u"V", ID * RS); VD = V(VDD) - uconvert(u"V", ID * RD); VOV = x - uconvert(u"V", ID * RS)
        VD - VS > 1.3VOV && λ * (VD - VS) < 0.13 && VOV > 0.08u"V" && VD < V(0.9VDD) && break
    end
    gm = gmof(k, ID); ro = roof(λ, ID); A = ustrip(NoUnits, gm * ro); Rd = rdrain(gm, ro, RS); Av = (1 + A) * ratio(RD, RD + Rd); Ab = (1 + A) * ratio(RD, RD + ro); Rin = rsource(gm, ro, RD)
    (statement = """The common-gate amplifier below has \$V_{DD}\$ = $(VDD) V, \$V_G\$ = $(VG) V, \$R_D\$ = $(fmt(RD)), \$R_S\$ = $(fmt(RS)) and a DC input of \$V_{IN}\$ = $(fmtnum(VIN)) V. The device has k = $(fmt(k)), \$V_{th}\$ = $(fmt(Vth)) and λ = $(fmt(λ)). Find \$I_D\$ (ignoring λ), the gain \$v_{out}\$/\$v_{in}\$ including \$r_o\$, and the small-signal resistance looking
     into the source terminal of the device. If the signal were coupled straight to the source through a large capacitor, so that \$R_S\$ is bypassed, what would the gain be?""",
     answers = (ID = Numeric(ID; rtol=0.02, errors=[uA(k * (V(VG - VIN) - Vth)^2 / 2) => "include the voltage drop across \$R_S\$."]), Av = Numeric(Av; rtol=0.03, errors=[-Av => "a common-gate stage doesn't invert.", Ab => "that's the bypassed gain."]),
                Rsource = Numeric(Rin; rtol=0.03), Abypass = Numeric(Ab; rtol=0.03)),
     hints = ["Bias: \$V_{OV}\$ = \$V_G\$ − \$V_{IN}\$ − \$I_DR_S\$ − \$V_{th}\$. It's the same quadratic as for source degeneration.", "Open-circuit gain 1 + \$g_mr_o\$, then the divider \$R_D\$/(\$R_D\$ + \$R_{drain}\$) with \$R_{drain}\$ = \$R_S\$ + \$r_o\$ + \$g_mr_oR_S\$.", "\$R_{source}\$ = (\$R_D\$ + \$r_o\$)/(1 + \$g_mr_o\$). With \$R_S\$ bypassed, \$R_{drain}\$ = \$r_o\$."],
     solution = """\$I_D\$ = $(fmt(ID)), \$g_m\$ = $(fmt(gm)), \$r_o\$ = $(fmt(ro)). \$R_{drain}\$ = $(fmt(Rd)), so the gain is $(fmtnum(1 + A)) × \$R_D\$/(\$R_D\$ + \$R_{drain}\$) = $(vv(Av)). \$R_{source}\$ = $(fmt(Rin)). Bypassed, the gain is $(vv(Ab)).""",
     figure = showfig(CGSTAGE_ART, Dict("RD" => RD, "RS" => RS)),
     netlist = mos_netlist(CGSTAGE_ART, Dict("RD" => RD, "RS" => RS, "N1" => NMOS1); VDD=V(VDD), kn=k, vth=Vth, lambda=λ) |> n -> replace(n, r"^\.end"m => "VIN in 0 DC $(float(VIN)) AC 1\nVG vg 0 DC $(float(VG))\n.end"),
     comment = "The low input resistance (close to 1/\$g_m\$) suits current signals, which is why common-gate stages sit on top of common-source stages in a cascode.")
end

register!(:follower_as_buffer, :amplifier_stages, "Source follower as an output buffer") do rng
    A1 = pick(rng, [20, 30, 40, 50, 80, 100]); R1 = pick(rng, [100, 200, 300, 500]) * u"kΩ"; RL = pick(rng, [1, 2, 5, 10]) * u"kΩ"; gm = pick(rng, [0.2, 0.5, 1, 2, 5]) * u"mS"; ro = pick(rng, [50, 100, 200]) * u"kΩ"
    d = A1 * ratio(RL, RL + R1); x = ustrip(NoUnits, gm * par(ro, RL)); g = x / (1 + x); A = A1 * g; Ro = uconvert(u"Ω", par(1 / gm, ro)); need = 0.9 / 0.1; gmn = uconvert(u"mS", need / par(ro, RL))
    (statement = """A common-source stage has an open-circuit gain of $(A1) V/V (magnitude) and an output resistance of $(fmt(R1)). It has to drive a load of $(fmt(RL)). Find the magnitude of the gain if the load is connected directly. Then a source follower with \$g_m\$ = $(fmt(gm)) and \$r_o\$ = $(fmt(ro)) is inserted; the load itself is the follower's source
     resistor. Find the overall gain magnitude now, and the follower's own output resistance (without the load). What \$g_m\$ would the follower need for its gain to reach 0.9?""",
     answers = (direct = Numeric(d; rtol=0.02), buffered = Numeric(A; rtol=0.02, errors=[float(A1) => "the follower's gain is below 1: \$g_mR\$/(1 + \$g_mR\$)."]), Rout = Numeric(Ro; rtol=0.03), gm_needed = Numeric(gmn; rtol=0.03)),
     hints = ["Directly: the load divider \$R_L\$/(\$R_L\$ + \$R_{out}\$).", "The follower's gate draws no signal current, so the first stage is not loaded. The follower's gain is \$g_mR\$/(1 + \$g_mR\$) with R = \$r_o\$ ∥ \$R_L\$.", "Its output resistance is (1/\$g_m\$) ∥ \$r_o\$. For a gain of 0.9, \$g_mR\$ = 9."],
     solution = """Directly: $(A1) × $(fmt(RL))/$(fmt(RL + R1)) = $(vv(d)). \$g_m\$(\$r_o\$ ∥ \$R_L\$) = $(fmtnum(x)), so the follower's gain is $(fmtnum(g)) and the overall gain is $(vv(A)). \$R_{out}\$ = $(fmt(Ro)). For 0.9, \$g_m\$ = 9/(\$r_o\$ ∥ \$R_L\$) = $(fmt(gmn)).""",
     comment = "The buffered stage has $(fmtnum(A / d)) times the gain of the direct connection. A gain of less than 1 can be a bargain.")
end

register!(:mirror_bias, :amplifier_stages, "Amplifier biased by current mirrors") do rng
    VDD = pick(rng, [3.3, 5.0]); kn = pick(rng, [1, 2, 4, 5]) * u"mA/V^2"; kp = pick(rng, [0.5, 1, 2, 3]) * u"mA/V^2"; Vt = pick(rng, [0.4, 0.5, 0.6, 0.7]); λn, λp = pick(rng, [(0.02, 0.05), (0.05, 0.1), (0.04, 0.08)]); R = pick(rng, [10, 15, 22, 33, 47, 50, 68, 100]) * u"kΩ"
    ID = degen_ID(kn, R, V(VDD - Vt)); vgsn = uconvert(u"V", V(Vt) + sqrt(2ID / kn)); vgsp = uconvert(u"V", V(Vt) + sqrt(2ID / kp)); vx = V(VDD) - vgsp; gm = gmof(kn, ID); Ro = par(roof(λn * u"V^-1", ID), roof(λp * u"V^-1", ID)); A = -ustrip(NoUnits, gm * Ro)
    (statement = """A reference current is made by a resistor \$R_{ref}\$ = $(fmt(R)) from \$V_{DD}\$ = $(VDD) V into a diode-connected NMOS device. NMOS mirrors copy it into the diode-connected input of a PMOS mirror and into a common-source amplifier, and the PMOS mirror supplies the amplifier's bias current. All NMOS devices match, and all PMOS devices match:
     \$k_n\$ = $(fmt(kn)), \$k_p\$ = $(fmt(kp)), \$V_{thn}\$ = |\$V_{thp}\$| = $(Vt) V, \$λ_n\$ = $(λn) V⁻¹ and \$λ_p\$ = $(λp) V⁻¹. Find \$I_D\$ and the NMOS gate voltage (ignore λ), the DC output voltage \$V_X\$ of the amplifier by the symmetry argument, and the amplifier's small-signal gain.""",
     answers = (ID = Numeric(ID; rtol=0.02), VGSn = Numeric(vgsn; rtol=0.01), VX = Numeric(vx; rtol=0.01, errors=[V(VDD / 2) => "nothing in this circuit forces mid-supply. The two PMOS devices are in the same state, so their drains match."]), Av = Numeric(A; rtol=0.03, errors=[-A => "a common-source stage inverts."])),
     hints = ["The reference branch is the diode-connected circuit: \$I_D\$ = (−1 + √(1 + 2k\$R\$(\$V_{DD}\$ − \$V_{th}\$)))²/(2k\$R^2\$).", "\$V_{GS}\$ = \$V_{th}\$ + √(2\$I_D\$/k), for each type of device.", "By symmetry \$V_X\$ equals the drain voltage of the PMOS mirror's input device, \$V_{DD}\$ − |\$V_{GSp}\$|.", "The gain is −\$g_{mn}\$(\$r_{on}\$ ∥ \$r_{op}\$)."],
     solution = """\$I_D\$ = $(fmt(ID)); \$V_{GSn}\$ = $(fmt(vgsn)); |\$V_{GSp}\$| = $(fmt(vgsp)), so \$V_X\$ = $(fmt(vx)). \$g_m\$ = $(fmt(gm)) and \$r_{on}\$ ∥ \$r_{op}\$ = $(fmt(Ro)), so the gain is $(vv(A)).""",
     comment = "The bias point lands wherever symmetry puts it. To center the output, change a device width or add feedback, which is the next topic in the book.")
end

register!(:feedback_bias, :amplifier_stages, "Feedback bias with an error amplifier") do rng
    VDD = pick(rng, [5.0, 6.0]); kp = pick(rng, [0.5, 1, 2, 3]) * u"mA/V^2"; Vt = pick(rng, [0.4, 0.5, 0.6, 0.7]); ID = pick(rng, [20, 50, 100, 200]) * u"μA"; VX = pick(rng, [2.0, 2.5, 3.0]); vo = uconvert(u"V", sqrt(2ID / kp)); Vreg = V(VX + Vt) + vo; vz = V(VDD - Vt) - vo; A = pick(rng, [50, 100, 200, 500]); dv = pick(rng, [50, 100, 200]) * u"mV"
    (statement = """A common-source amplifier is biased by the folded PMOS error amplifier in the textbook, where the loop drives the output \$v_X\$ to the target \$V_X^*\$. The supply is $(VDD) V, the PMOS devices have \$k_p\$ = $(fmt(kp)) and |\$V_{thp}\$| = $(Vt) V, and every branch carries \$I_D\$ = $(fmt(ID)). Find the gate voltage \$v_Z\$ of the PMOS device that supplies the amplifier, and the
     control voltage \$V_{reg}\$ needed for \$V_X^*\$ = $(VX) V: first exactly, then with the approximation that ignores the overdrive voltage. Without feedback, a bias error would move the output by $(fmt(dv)). If the loop gain is $(A), how far does it move with feedback?""",
     answers = (vZ = Numeric(vz; rtol=0.01), Vreg = Numeric(Vreg; rtol=0.005, errors=vo > 0.05u"V" ? [V(VX + Vt) => "that's the approximation. The exact value also includes √(2\$I_D\$/\$k_p\$)."] : []), Vapprox = Numeric(V(VX + Vt); rtol=0.005), error = Numeric(uconvert(u"mV", dv / (1 + A)); rtol=0.03)),
     hints = ["The PMOS device carrying \$I_D\$ needs \$V_{SG}\$ = |\$V_{thp}\$| + √(2\$I_D\$/\$k_p\$).", "\$V_{reg}\$ = \$V_X^*\$ + |\$V_{thp}\$| + √(2\$I_D\$/\$k_p\$).", "Feedback divides an error by 1 + (loop gain)."],
     solution = """The overdrive is √(2\$I_D\$/\$k_p\$) = $(fmt(vo)). \$v_Z\$ = $(VDD) − $(Vt) − $(fmtnum(ustrip(vo))) = $(fmt(vz)). \$V_{reg}\$ = $(VX) + $(Vt) + $(fmtnum(ustrip(vo))) = $(fmt(Vreg)), or about $(fmtnum(VX + Vt)) V. With feedback the error is $(fmt(dv))/$(A + 1) = $(fmt(uconvert(u"mV", dv / (1 + A)))).""",
     comment = "The loop doesn't need an accurate model of the transistors. It measures the output and corrects it, and that is the whole point.")
end

register!(:miller_input_pole, :amplifier_stages, "Input pole and the Miller effect") do rng
    Rsig = pick(rng, [1, 2, 5, 10, 20, 50, 100]) * u"kΩ"; Cin = pick(rng, [20, 50, 100, 200, 500]) * u"fF"; Cfb = pick(rng, [2, 5, 10, 20]) * u"fF"; A = pick(rng, [10, 20, 50, 80, 100]); Rout = pick(rng, [5, 10, 20, 50]) * u"kΩ"; Cout = pick(rng, [20, 50, 100, 200, 500]) * u"fF"
    Ct = Cin + (1 + A) * Cfb; fin = uconvert(u"MHz", 1 / (2π * Rsig * Ct)); fout = uconvert(u"MHz", 1 / (2π * Rout * Cout)); r = ustrip(NoUnits, fin / fout); if 1 / 3 < r < 3
        Rsig *= r > 1 ? 0.1 : 10; fin = uconvert(u"MHz", 1 / (2π * Rsig * Ct))
    end
    dom = fin < fout ? :input : :output; f0 = uconvert(u"MHz", 1 / (2π * Rsig * Cin))
    (statement = """A common-source amplifier has a mid-band gain of −$(A) V/V, and its gate is driven by a source with \$R_{sig}\$ = $(fmt(Rsig)). The capacitance from gate to ground is \$C_{in}\$ = $(fmt(Cin)), and a small capacitance \$C_{fb}\$ = $(fmt(Cfb)) bridges gate and drain. The output has \$R_{out}\$ = $(fmt(Rout)) and \$C_{out}\$ = $(fmt(Cout)). Find the total effective input capacitance, the input pole
     and the output pole (in Hz), and say which pole is dominant, `:input` or `:output`.""",
     answers = (Ctotal = Numeric(uconvert(u"fF", Ct); rtol=0.02, errors=[Cin + Cfb => "the gain multiplies \$C_{fb}\$: the Miller effect.", Cin + A * Cfb => "the multiplier is 1 + |\$A_v\$|."]), fin = Numeric(fin; rtol=0.03, errors=[f0 => "add the Miller capacitance to \$C_{in}\$."]), fout = Numeric(fout; rtol=0.03), dominant = Choice(dom, [:input, :output]; explain=Dict((dom == :input ? :output : :input) => "the *lower* frequency limits the bandwidth."))),
     hints = ["When the gate rises by v, the drain falls by |\$A_v\$|v, so \$C_{fb}\$ sees (1 + |\$A_v\$|)v.", "\$C_{total}\$ = \$C_{in}\$ + (1 + |\$A_v\$|)\$C_{fb}\$, and it is driven through \$R_{sig}\$."],
     solution = """\$C_{total}\$ = $(fmt(Cin)) + $(1 + A) × $(fmt(Cfb)) = $(fmt(uconvert(u"fF", Ct))). \$f_{in}\$ = 1/(2π\$R_{sig}C_{total}\$) = $(fmt(fin)) and \$f_{out}\$ = 1/(2π\$R_{out}C_{out}\$) = $(fmt(fout)). The $(dom) pole is lower, so it dominates.""",
     comment = "A few femtofarads across an inverting amplifier act like $(1 + A) times as much. Cascodes and common-gate stages avoid this by keeping the drain from swinging.")
end

register!(:cs_gain_bandwidth, :amplifier_stages, "Gain, bandwidth and bias current") do rng
    k = kval(rng); λ = pick(rng, [0.02, 0.05, 0.1]) * u"V^-1"; ID = pick(rng, [10, 20, 40, 50, 100]) * u"μA"; C = pick(rng, [50, 100, 200, 500, 1000]) * u"fF"; m = pick(rng, [4, 9, 16])
    gm = gmof(k, ID); ro = roof(λ, ID); A = ustrip(NoUnits, gm * ro); fc = uconvert(u"MHz", 1 / (2π * ro * C)); gbw = uconvert(u"MHz", gm / (2π * C)); k2(x) = fmtnum(x)
    (statement = """A common-source amplifier with an ideal current-source bias has k = $(fmt(k)), λ = $(fmt(λ)), \$I_D\$ = $(fmt(ID)) and \$C_{out}\$ = $(fmt(C)); its output pole is dominant. Find the magnitude of its open-circuit gain, its 3 dB bandwidth and its gain-bandwidth product. If \$I_D\$ is raised by a factor of $(m), by what factors are the gain and the bandwidth multiplied?""",
     answers = (gain = Numeric(A; rtol=0.02), fc = Numeric(fc; rtol=0.03, errors=[uconvert(u"MHz", 1 / (ro * C)) => "divide by 2π to get Hz."]), GBW = Numeric(gbw; rtol=0.03), gain_factor = Numeric(1 / sqrt(m); rtol=0.02, errors=[sqrt(m) => "the gain falls.", 1 / m => "\$r_o\$ falls by $(m), but \$g_m\$ rises by √$(m)."]), fc_factor = Numeric(float(m); rtol=0.02)),
     hints = ["Gain \$g_mr_o\$, bandwidth 1/(2π\$r_oC_{out}\$).", "Their product is \$g_m\$/(2π\$C_{out}\$): \$r_o\$ cancels.", "\$g_m\$ goes as √\$I_D\$ and \$r_o\$ as 1/\$I_D\$."],
     solution = """\$g_m\$ = $(fmt(gm)) and \$r_o\$ = $(fmt(ro)), so the gain is $(vv(A)), \$f_c\$ = $(fmt(fc)) and GBW = $(fmt(gbw)). Raising \$I_D\$ by $(m) divides the gain by √$(m) = $(fmtnum(sqrt(m))) and multiplies the bandwidth by $(m).""",
     comment = "More current buys bandwidth. The GBW rises only as √\$I_D\$, so each doubling of speed costs four times the power.")
end

register!(:load_for_bandwidth, :amplifier_stages, "Trade gain for bandwidth with a load resistor") do rng
    A0 = pick(rng, [40, 50, 80, 100, 150, 200]); Ro = pick(rng, [100, 200, 500, 1000]) * u"kΩ"; C = pick(rng, [50, 100, 200, 500]) * u"fF"; m = pick(rng, [x for x in (5, 10, 20, 50) if 4x <= A0]); f0 = uconvert(u"MHz", 1 / (2π * Ro * C)); fw = round(typeof(1.0u"MHz"), m * f0; sigdigits=2)
    Rp = uconvert(u"kΩ", 1 / (2π * fw * C)); RL = uconvert(u"kΩ", 1 / (1 / Rp - 1 / Ro)); A = A0 * ratio(RL, RL + Ro); G = uconvert(u"MHz", A0 * f0)
    (statement = """An amplifier has an open-circuit gain of $(A0) V/V (magnitude), \$R_{out}\$ = $(fmt(Ro)) and \$C_{out}\$ = $(fmt(C)), and its output pole is dominant. Find its bandwidth without a load. The application needs a bandwidth of $(fmt(fw)). What load resistance \$R_L\$ gives exactly that, and what is the gain then? What is the gain-bandwidth product with the load?""",
     answers = (f0 = Numeric(f0; rtol=0.03), RL = Numeric(RL; rtol=0.03, errors=abs(Rp / RL - 1) > 0.04 ? [Rp => "that's \$R_{out}\$ ∥ \$R_L\$. Solve for \$R_L\$."] : []), gain = Numeric(A; rtol=0.03), GBW = Numeric(G; rtol=0.03)),
     hints = ["The pole sees \$R_{out}\$ ∥ \$R_L\$.", "Find the parallel resistance the bandwidth needs, then \$R_L\$ from 1/\$R_L\$ = 1/\$R_p\$ − 1/\$R_{out}\$.", "The gain falls by \$R_L\$/(\$R_L\$ + \$R_{out}\$)."],
     solution = """Unloaded: $(fmt(f0)). For $(fmt(fw)), \$R_{out}\$ ∥ \$R_L\$ must be $(fmt(Rp)), so \$R_L\$ = $(fmt(RL)). The gain is then $(vv(A)), and GBW = $(fmt(uconvert(u"MHz", A * fw))), the same as without the load.""",
     comment = "The load trades gain for bandwidth one for one. The product, \$g_m\$/(2π\$C_{out}\$), belongs to the transistor and the capacitance, not to the load.")
end
