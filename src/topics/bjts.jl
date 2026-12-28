# ───────────────────────── bipolar junction transistors ─────────────────────────
# Textbook chapter 6: the active mode, four-resistor bias, common-emitter and follower
# stages, and the current mirror. V_BE = 0.7 V for bias, U_T = 26 mV.

topic!(:bjts, "Bipolar junction transistors")

const CE_ART = """
        vcc            vcc
         |              |
         R1             RC
         |              |
         |              *---out
         |              |
   in-CC-*-------------|Q1
         |              |
         R2             *----+
         |              |    |
        gnd             RE   CE
                        |    |
                       gnd  gnd
"""
const EF_ART = """
              vcc
               |
   in---RSIG--|Q1
               |
               *---out
               |
               RE
               |
              gnd
"""
"A four-resistor bias in the active mode."
function bjt_bias(rng)
    for _ in 1:50000
        VCC = pick(rng, [5.0, 9.0, 12.0]); R1 = resistor(rng, 10e3, 100e3); R2 = resistor(rng, 3.3e3, 47e3); RC = resistor(rng, 1e3, 10e3); RE = resistor(rng, 330, 3.3e3); β = pick(rng, [80, 100, 120, 150, 200])
        VBB = VCC * ratio(R2, R1 + R2); RBB = par(R1, R2); VBB > 1.0 || continue
        IC = uconvert(u"mA", β * V(VBB - 0.7) / (RBB + (β + 1) * RE)); VC = V(VCC) - uconvert(u"V", IC * RC); VE = uconvert(u"V", IC * (β + 1) / β * RE)
        0.1u"mA" < IC < 5u"mA" && VC - VE > 1.0u"V" && VC < V(0.85VCC) && return (; VCC, R1, R2, RC, RE, β, VBB, RBB, IC, VC, VE)
    end
    error("no bias found")
end
bjt_parts(b) = Dict("R1" => b.R1, "R2" => b.R2, "RC" => b.RC, "RE" => b.RE)
bjt_card(β, VA) = ".model npn1 NPN(IS=6e-15 BF=$β VAF=$VA)"

register!(:bjt_active, :bjts, "BJT currents and small-signal parameters") do rng
    IS = pick(rng, [1, 2, 5, 8]) * 10.0^-pick(rng, [15, 16]) * u"A"; IC = pick(rng, [0.1, 0.2, 0.5, 1, 2, 5]) * u"mA"; β = pick(rng, [50, 80, 100, 150, 200, 250]); VA = pick(rng, [50, 75, 100])
    VBE = uconvert(u"V", UT * log(ustrip(NoUnits, IC / IS))); gm = uconvert(u"mS", IC / UT); rπ = uconvert(u"kΩ", β / gm); ro = uconvert(u"kΩ", V(VA) / IC); m = pick(rng, [2, 3, 5, 10]); dv = uconvert(u"mV", UT * log(m))
    (statement = """An NPN transistor in the active mode has \$I_S\$ = $(fmt(IS)), β = $(β) and \$V_A\$ = $(VA) V. It carries \$I_C\$ = $(fmt(IC)). With \$U_T\$ = $(fmt(UT)) (and ignoring the Early effect in the DC part), find \$V_{BE}\$, the base current, \$g_m\$, \$r_π\$ and \$r_o\$. By how much must \$V_{BE}\$ rise to multiply the current by $(m)?""",
     answers = (VBE = Numeric(VBE; rtol=0.005), IB = Numeric(uA(IC / β); rtol=0.02), gm = Numeric(gm; rtol=0.02), rpi = Numeric(rπ; rtol=0.02, errors=[uconvert(u"Ω", 1 / gm) => "that's the resistance looking into the *emitter*. The base sees β times more."]), ro = Numeric(ro; rtol=0.02), dVBE = Numeric(dv; rtol=0.02)),
     hints = ["\$I_C\$ = \$I_S\$ exp(\$V_{BE}\$/\$U_T\$).", "\$g_m\$ = \$I_C\$/\$U_T\$, \$r_π\$ = β/\$g_m\$, \$r_o\$ = \$V_A\$/\$I_C\$.", "A ratio of currents needs Δ\$V_{BE}\$ = \$U_T\$ ln(ratio)."],
     solution = """\$V_{BE}\$ = \$U_T\$ ln(\$I_C\$/\$I_S\$) = $(fmt(VBE)); \$I_B\$ = $(fmt(uA(IC / β))); \$g_m\$ = $(fmt(gm)); \$r_π\$ = $(fmt(rπ)); \$r_o\$ = $(fmt(ro)); Δ\$V_{BE}\$ = \$U_T\$ ln $(m) = $(fmt(dv)).""",
     comment = "\$g_m\$ depends only on the current, not on the size of the device or the process. For the same current it is far larger than a MOSFET's.")
end

register!(:bjt_four_resistor, :bjts, "Four-resistor bias network") do rng
    b = bjt_bias(rng); I2 = uconvert(u"mA", 2b.β * V(b.VBB - 0.7) / (b.RBB + (2b.β + 1) * b.RE)); pct = 100 * (ratio(I2, b.IC) - 1); naive = uconvert(u"mA", V(b.VBB - 0.7) / b.RE)
    (statement = """The amplifier below has \$V_{CC}\$ = $(b.VCC) V, \$R_1\$ = $(fmt(b.R1)), \$R_2\$ = $(fmt(b.R2)), \$R_C\$ = $(fmt(b.RC)), \$R_E\$ = $(fmt(b.RE)) and β = $(b.β). Use \$V_{BE}\$ = 0.7 V and include the base current. Find \$I_C\$, \$V_C\$ and \$V_{CE}\$, and state the mode of operation (`:active`, `:saturation` or `:cutoff`). If β were twice as large, by what percentage would \$I_C\$ rise?""",
     answers = (IC = Numeric(b.IC; rtol=0.015, errors=abs(ratio(naive, b.IC) - 1) > 0.03 ? [naive => "that ignores the base current: include \$R_{BB}\$ = \$R_1\$ ∥ \$R_2\$."] : []), VC = Numeric(b.VC; rtol=0.02), VCE = Numeric(b.VC - b.VE; rtol=0.03, errors=[b.VC => "that's \$V_C\$ to ground; subtract \$V_E\$."]), mode = Choice(:active, [:active, :saturation, :cutoff]), change = Numeric(pct; rtol=0.05, atol=0.1)),
     hints = ["Thévenin: \$V_{BB}\$ = \$V_{CC}R_2\$/(\$R_1\$ + \$R_2\$) and \$R_{BB}\$ = \$R_1\$ ∥ \$R_2\$.", "\$I_C\$ = β(\$V_{BB}\$ − \$V_{BE}\$)/(\$R_{BB}\$ + (β + 1)\$R_E\$).", "\$V_E\$ = \$I_ER_E\$ with \$I_E\$ = \$I_C\$(β + 1)/β. It is active if \$V_{CE}\$ > 0.2 V."],
     solution = """\$V_{BB}\$ = $(fmtnum(b.VBB)) V and \$R_{BB}\$ = $(fmt(uconvert(u"kΩ", b.RBB))), so \$I_C\$ = $(fmt(b.IC)), \$V_C\$ = $(fmt(b.VC)), \$V_E\$ = $(fmt(b.VE)) and \$V_{CE}\$ = $(fmt(b.VC - b.VE)) > 0.2 V: active. With β = $(2b.β), \$I_C\$ = $(fmt(I2)), a rise of $(fmtnum(pct))%.""",
     figure = showfig(CE_ART, bjt_parts(b)),
     netlist = card_netlist(CE_ART, merge(bjt_parts(b), Dict("CC" => 1.0u"mF", "CE" => 1.0u"mF", "Q1" => "npn1")), bjt_card(b.β, 100), "VIN in 0 DC 0 AC 1", TEMP_CARD; VCC=V(b.VCC)),
     comment = "Doubling β hardly changes the current. A bias that depended on β would be useless, because β varies by a factor of three between parts from the same bag.")
end

register!(:ce_amplifier, :bjts, "Common-emitter amplifier") do rng
    b = bjt_bias(rng); VA = pick(rng, [50, 75, 100]); gm = uconvert(u"mS", b.IC / UT); rπ = uconvert(u"kΩ", b.β / gm); ro = uconvert(u"kΩ", V(VA) / b.IC); A = -ustrip(NoUnits, gm * par(b.RC, ro)); Rin = uconvert(u"kΩ", par(b.RBB, rπ))
    A2 = -ustrip(NoUnits, b.β * b.RC / (rπ + (b.β + 1) * b.RE)); R2 = uconvert(u"kΩ", par(b.RBB, rπ + (b.β + 1) * b.RE)); IC = round(typeof(1.0u"mA"), b.IC; sigdigits=4)
    (statement = """The amplifier below has \$R_1\$ = $(fmt(b.R1)), \$R_2\$ = $(fmt(b.R2)), \$R_C\$ = $(fmt(b.RC)) and \$R_E\$ = $(fmt(b.RE)). The transistor has β = $(b.β) and \$V_A\$ = $(VA) V, and it is biased at \$I_C\$ = $(fmt(IC; sig=4)). In mid-band, where \$C_C\$ and \$C_E\$ are short circuits, find the gain (include \$r_o\$) and the input resistance seen by the source (include the bias
     resistors). Then \$C_E\$ is removed: find both again, ignoring \$r_o\$.""",
     answers = (Av = Numeric(A; rtol=0.02, errors=[-A => "a common-emitter stage inverts.", A2 => "that's the gain without \$C_E\$."]), Rin = Numeric(Rin; rtol=0.02, errors=[rπ => "the bias resistors are in parallel with \$r_π\$."]), Av_noCE = Numeric(A2; rtol=0.03, errors=[-A2 => "it still inverts."]), Rin_noCE = Numeric(R2; rtol=0.03, errors=[uconvert(u"kΩ", par(b.RBB, rπ + b.RE)) => "looking into the base, \$R_E\$ appears multiplied by β + 1."])),
     hints = ["\$g_m\$ = \$I_C\$/\$U_T\$ with \$U_T\$ = 26 mV, \$r_π\$ = β/\$g_m\$, \$r_o\$ = \$V_A\$/\$I_C\$.", "With \$C_E\$: gain −\$g_m\$(\$R_C\$ ∥ \$r_o\$) and \$R_{in}\$ = \$R_1\$ ∥ \$R_2\$ ∥ \$r_π\$.", "Without: gain −β\$R_C\$/(\$r_π\$ + (β + 1)\$R_E\$), and the base sees \$r_π\$ + (β + 1)\$R_E\$."],
     solution = """\$g_m\$ = $(fmt(gm)), \$r_π\$ = $(fmt(rπ)), \$r_o\$ = $(fmt(ro)). With \$C_E\$: $(vv(A)) and $(fmt(Rin)). Without: $(vv(A2)) and $(fmt(R2)).""",
     figure = showfig(CE_ART, bjt_parts(b)),
     comment = "Bypassing \$R_E\$ gives $(fmtnum(A / A2)) times the gain. The unbypassed gain is close to −\$R_C\$/\$R_E\$, set by resistors alone.")
end

register!(:emitter_follower, :bjts, "Emitter follower") do rng
    IC = pick(rng, [0.2, 0.5, 1, 2, 5]) * u"mA"; β = pick(rng, [80, 100, 150, 200]); RE = resistor(rng, 470, 10e3); Rsig = resistor(rng, 1e3, 100e3); gm = uconvert(u"mS", IC / UT); rπ = uconvert(u"kΩ", β / gm)
    Rin = uconvert(u"kΩ", rπ + (β + 1) * RE); A = ratio((β + 1) * RE, rπ + (β + 1) * RE); Av = A * ratio(Rin, Rin + Rsig); Ro = uconvert(u"Ω", par(RE, (rπ + Rsig) / (β + 1)))
    (statement = """The emitter follower below has \$I_C\$ = $(fmt(IC)), β = $(β), \$R_E\$ = $(fmt(RE)) and \$R_{sig}\$ = $(fmt(Rsig)). Take \$U_T\$ = 26 mV and ignore \$r_o\$. Find the resistance looking into the base, the overall gain from the source to the output (including the loss in \$R_{sig}\$), and the output resistance.""",
     answers = (Rin = Numeric(Rin; rtol=0.02, errors=[uconvert(u"kΩ", rπ + RE) => "looking into the base, \$R_E\$ is multiplied by β + 1."]), Av = Numeric(Av; rtol=0.01, errors=abs(A / Av - 1) > 0.02 ? [A => "also include the divider formed by \$R_{sig}\$ and \$R_{in}\$."] : []), Rout = Numeric(Ro; rtol=0.03, errors=[uconvert(u"Ω", par(RE, rπ / (β + 1))) => "\$R_{sig}\$ is also seen through the emitter, divided by β + 1."])),
     hints = ["Resistance reflection: into the base, multiply emitter resistances by β + 1.", "Into the emitter, divide base resistances by β + 1.", "The gain is a divider: (β + 1)\$R_E\$ against \$r_π\$ + \$R_{sig}\$."],
     solution = """\$r_π\$ = β\$U_T\$/\$I_C\$ = $(fmt(rπ)). \$R_{in}\$ = \$r_π\$ + (β + 1)\$R_E\$ = $(fmt(Rin)). The overall gain is (β + 1)\$R_E\$/(\$R_{sig}\$ + \$R_{in}\$) = $(fmtnum(Av)). \$R_{out}\$ = \$R_E\$ ∥ (\$r_π\$ + \$R_{sig}\$)/(β + 1) = $(fmt(Ro)).""",
     figure = ampfig(EF_ART, Dict("RSIG" => Rsig, "RE" => RE), Dict("RSIG" => raw"$R_{sig}$")),
     comment = "The follower turned $(fmt(Rsig)) of source resistance into $(fmt(Ro)), with almost no loss of voltage. That is an impedance transformer made from one transistor.")
end

register!(:bjt_mirror, :bjts, "BJT current mirror, compared with a MOSFET") do rng
    VCC = pick(rng, [5.0, 9.0, 12.0]); R = resistor(rng, 2.2e3, 47e3); β = pick(rng, [50, 80, 100, 150, 200]); N = pick(rng, [1, 1, 2, 3, 4]); Iref = uconvert(u"mA", V(VCC - 0.7) / R); Io = uconvert(u"mA", Iref / (1 + (N + 1) / β)); err = 100 * (1 - ratio(Io, Iref)); k = kval(rng)
    gb = uconvert(u"mS", Io / UT); gM = gmof(k, Io)
    (statement = """A resistor of $(fmt(R)) from \$V_{CC}\$ = $(VCC) V feeds the diode-connected input of an NPN current mirror. The reference device and $(N == 1 ? "one identical output device" : "$(N) identical output devices") share the same base and emitter connections. β = $(β); ignore the Early effect and use \$V_{BE}\$ = 0.7 V. Find the reference current, the collector current of
     $(N == 1 ? "the" : "each") output device, and the error (in percent) relative to the reference. Then compare transconductances: find \$g_m\$ of an output device, and \$g_m\$ of a MOSFET with k = $(fmt(k)) carrying the same current.""",
     answers = (Iref = Numeric(Iref; rtol=0.02), Iout = Numeric(Io; rtol=0.003, errors=[Iref => "the reference current also supplies $(N + 1) base currents."]), percent_error = Numeric(err; rtol=0.05), gm_bjt = Numeric(gb; rtol=0.02), gm_mos = Numeric(gM; rtol=0.02)),
     hints = ["\$I_{ref}\$ = (\$V_{CC}\$ − 0.7 V)/R.", "KCL at the reference collector: \$I_{ref}\$ = \$I_C\$ + $(N + 1)\$I_C\$/β.", "BJT: \$g_m\$ = \$I_C\$/\$U_T\$. MOSFET: \$g_m\$ = √(2k\$I_D\$)."],
     solution = """\$I_{ref}\$ = $(fmt(Iref)). \$I_{out}\$ = \$I_{ref}\$/(1 + $(N + 1)/β) = $(fmt(Io; sig=4)), an error of $(fmtnum(err))%. \$g_m\$ = $(fmt(gb)) for the BJT and $(fmt(gM)) for the MOSFET, a ratio of $(fmtnum(ratio(gb, gM))).""",
     comment = "Base currents are the price of the BJT's large transconductance. A MOSFET mirror has no such error, because its gates draw no current.")
end
