# ───────────────────────── MOSFET models ─────────────────────────
# From the "Field Effect Transistors" lecture: oxide capacitance, threshold and body effect,
# triode and saturation (square law), channel-length modulation, and weak inversion
# I = I₀ exp((κV_G − V_S)/U_T)(1 − exp(−V_DS/U_T)).

topic!(:mosfet_models, "MOSFET models: strong and weak inversion")

const εOX = 3.9ε0

register!(:oxide_capacitance, :mosfet_models, "Oxide capacitance and the process parameter") do rng
    tox = pick(rng, [2, 4, 5, 7.5, 10, 15, 20]) * u"nm"
    μ = pick(rng, [300, 400, 450, 500]) * u"cm^2/(V*s)"
    W = pick(rng, [1, 2, 5, 10, 20]) * u"μm"; L = pick(rng, [0.5, 1, 2]) * u"μm"
    Cox = uconvert(u"fF/μm^2", εOX / tox)
    K = uconvert(u"μA/V^2", μ * Cox * W / L)
    (statement = """A MOSFET has a gate oxide $(fmt(tox)) thick, electron mobility \$μ_n\$ = $(fmt(μ)), W = $(fmt(W))
     and L = $(fmt(L)). Find \$C'_{ox}\$ (per unit area) and \$K_n\$ = \$μ_n C'_{ox}\$ W/L. \$ε_{ox}\$ = 3.9 ε₀, ε₀ = $(fmt(ε0)).""",
     answers = (Cox = Numeric(Cox; rtol=0.02, errors=[uconvert(u"fF/μm^2", ε0 / tox) => "use the oxide's permittivity, 3.9 ε₀."]),
                Kn = Numeric(K; rtol=0.02, errors=[uconvert(u"μA/V^2", μ * Cox) => "multiply by the aspect ratio W/L."])),
     hints = ["\$C'_{ox}\$ = \$ε_{ox}\$/\$t_{ox}\$.",
              "\$K_n\$ = \$μ_n C'_{ox}\$ (W/L)."],
     solution = """\$C'_{ox}\$ = 3.9 × $(fmt(ε0)) / $(fmt(tox)) = $(fmt(Cox)), and \$K_n\$ = \$μ_n C'_{ox}\$ W/L = $(fmt(K)).""",
     comment = "Thinner oxide means more gate charge per volt, so more current: one reason oxides shrank with every process generation.")
end

register!(:threshold_body_effect, :mosfet_models, "Body effect on the threshold") do rng
    NA = decade(rng, 1e15, 1e17) * u"cm^-3"
    VT0 = pick(rng, [0.4, 0.5, 0.6, 0.7]) * u"V"
    γ = pick(rng, [0.3, 0.4, 0.5, 0.6, 0.8]) * u"V^(1/2)"
    VSB = pick(rng, [0.5, 1.0, 1.5, 2.0, 3.0]) * u"V"
    ϕb = uconvert(u"V", UT * log(NA / Si.ni))
    Vth = uconvert(u"V", VT0 + γ * (sqrt(2ϕb + VSB) - sqrt(2ϕb)))
    η = uconvert(NoUnits, γ / (2sqrt(2ϕb + VSB)))
    (statement = """An NMOS transistor in a p substrate with \$N_A\$ = $(fmt(NA)) has \$V_{T0}\$ = $(fmt(VT0)) and
     γ = $(fmtnum(ustrip(γ))) V^½. Its source sits $(fmt(VSB)) above the body. Find \$ϕ_b\$, the threshold voltage, and
     η = ∂\$V_{th}\$/∂\$v_{SB}\$ (the body-effect factor, \$g_{mb}\$ = η\$g_m\$). $(constants_note())""",
     answers = (phi_b = Numeric(ϕb; rtol=0.02), Vth = Numeric(Vth; rtol=0.01), eta = Numeric(η; rtol=0.03)),
     hints = ["\$ϕ_b\$ = \$U_T\$ ln(\$N_A\$/\$n_i\$).",
              "\$V_{th}\$ = \$V_{T0}\$ + γ(√(2\$ϕ_b\$ + \$V_{SB}\$) − √(2\$ϕ_b\$)).",
              "η = γ/(2√(2\$ϕ_b\$ + \$V_{SB}\$))."],
     solution = """\$ϕ_b\$ = $(fmt(UT)) × ln($(fmtnum(ustrip(NoUnits, NA / Si.ni)))) = $(fmt(ϕb)). \$V_{th}\$ = $(fmt(VT0)) +
     $(fmtnum(ustrip(γ)))(√$(fmtnum(ustrip(u"V", 2ϕb + VSB))) − √$(fmtnum(ustrip(u"V", 2ϕb)))) = $(fmt(Vth)), and η = $(fmtnum(η)).""",
     comment = """A source above the body raises the threshold. In a source follower this costs gain: its
     best gain is 1/(1 + η) instead of 1.""")
end

register!(:triode_current, :mosfet_models, "Triode-region current") do rng
    VGS = VTH + stepped(rng, 0.3, 1.5, 0.1) * u"V"
    VOV = VGS - VTH
    VDS = round(ustrip(u"V", VOV * pick(rng, [0.1, 0.2, 0.3, 0.5, 0.7])), digits=2) * u"V"
    ID = uconvert(u"μA", KN * (VOV * VDS - VDS^2 / 2))
    Ron = uconvert(u"kΩ", 1 / (KN * VOV))
    (statement = """An NMOS transistor has \$V_{GS}\$ = $(fmt(VGS)) and \$V_{DS}\$ = $(fmt(VDS)). Which region is it in
     (`:cutoff`, `:triode` or `:saturation`)? Find \$I_D\$, and the small-\$V_{DS}\$ channel resistance
     \$R_{on}\$ = 1/(\$K_n\$\$V_{ov}\$). $(mos_note())""",
     answers = (region = Choice(:triode, [:cutoff, :triode, :saturation]; explain=Dict(:saturation => "\$V_{DS}\$ < \$V_{GS}\$ − \$V_{th}\$: the channel isn't pinched off.")),
                ID = Numeric(ID; rtol=0.02, errors=[uconvert(u"μA", 0.5KN * VOV^2) => "that's the saturation current; in triode use \$K_n\$[\$V_{ov}\$\$V_{DS}\$ − \$V_{DS}^2\$/2].",
                                                  uconvert(u"μA", KN * VOV * VDS) => "don't drop the −\$V_{DS}^2\$/2 term."]),
                Ron = Numeric(Ron; rtol=0.02)),
     hints = ["Triode when \$V_{DS}\$ < \$V_{ov}\$ = \$V_{GS}\$ − \$V_{th}\$.",
              "\$I_D\$ = \$K_n\$[\$V_{ov}\$\$V_{DS}\$ − ½\$V_{DS}^2\$]."],
     solution = """\$V_{ov}\$ = $(fmt(VOV)) > \$V_{DS}\$, so triode. \$I_D\$ = \$K_n\$[\$V_{ov}\$\$V_{DS}\$ − ½\$V_{DS}^2\$] = $(fmt(ID)).
     For small \$V_{DS}\$ the channel is a resistor of 1/(\$K_n\$\$V_{ov}\$) = $(fmt(Ron)).""",
     comment = "This voltage-controlled resistance is how a MOSFET works as a switch, e.g. a transmission gate or a DRAM access transistor.")
end

register!(:output_resistance, :mosfet_models, "Output resistance and intrinsic gain") do rng
    ID = decade(rng, 1e-5, 1e-3) * u"A"
    λ = pick(rng, [0.02, 0.05, 0.06, 0.1]) * u"V^-1"
    ro = uconvert(u"kΩ", 1 / (λ * ID))
    gm = uconvert(u"mS", sqrt(2KN * ID))
    A = uconvert(NoUnits, gm * ro)
    (statement = """An NMOS transistor in saturation carries \$I_D\$ = $(fmt(ID)), with \$K_n\$ = $(fmt(KN)) and λ = $(fmt(λ)).
     Find its transconductance \$g_m\$, its output resistance \$r_o\$, and its intrinsic gain \$g_m r_o\$.""",
     answers = (gm = Numeric(gm; rtol=0.02, errors=[uconvert(u"mS", sqrt(KN * ID)) => "\$g_m\$ = √(2\$K_n I_D\$)."]),
                ro = Numeric(ro; rtol=0.02), A = Numeric(A; rtol=0.03)),
     hints = ["\$g_m\$ = √(2\$K_n I_D\$) = \$K_n V_{ov}\$.", "\$r_o\$ = 1/(λ\$I_D\$)."],
     solution = """\$g_m\$ = √(2\$K_n I_D\$) = $(fmt(gm)); \$r_o\$ = 1/(λ\$I_D\$) = $(fmt(ro)); \$g_m r_o\$ = $(fmtnum(A)).""",
     comment = "Intrinsic gain falls as \$I_D\$ rises (as 1/√\$I_D\$): the largest gain per transistor comes at low current.")
end

register!(:weak_inversion_current, :mosfet_models, "Weak-inversion current") do rng
    I0 = decade(rng, 1e-16, 1e-14) * u"A"
    κ = pick(rng, [0.6, 0.65, 0.7, 0.75, 0.8])
    VG = stepped(rng, 0.3, 0.6, 0.02) * u"V"
    VS = 0.0u"V"
    VDS = pick(rng, [25, 50, 500]) * u"mV"
    sat = exp(-VDS / UT)
    I = uconvert(u"nA", I0 * exp((κ * VG - VS) / UT) * (1 - sat))
    Isat = uconvert(u"nA", I0 * exp((κ * VG - VS) / UT))
    (statement = """An NMOS transistor in weak inversion has \$I_0\$ = $(fmt(I0)) and κ = $(κ). Its source and body are
     grounded, \$V_G\$ = $(fmt(VG)) and \$V_{DS}\$ = $(fmt(VDS)). Find its drain current. Use \$U_T\$ = $(fmt(UT)) and
     I = \$I_0\$ exp((κ\$V_G\$ − \$V_S\$)/\$U_T\$)(1 − exp(−\$V_{DS}\$/\$U_T\$)).""",
     answers = (I = Numeric(I; rtol=0.03, errors=VDS < 100u"mV" ? [Isat => "with \$V_{DS}\$ this small the drain term (1 − exp(−\$V_{DS}\$/\$U_T\$)) matters."] :
                                                               [uconvert(u"nA", I0 * exp(VG / UT)) => "the gate acts through the capacitive divider: use κ\$V_G\$."]),),
     hints = ["Compute exp(κ\$V_G\$/\$U_T\$) first.",
              "Weak inversion saturates once \$V_{DS}\$ is above about 4\$U_T\$ ≈ 100 mV; below that keep the drain term."],
     solution = """I = $(fmt(I0)) × exp($(κ) × $(fmt(VG))/$(fmt(UT))) × (1 − exp(−$(fmt(VDS))/$(fmt(UT)))) = $(fmt(I))$(VDS < 100u"mV" ? "" : " (the drain term is ≈ 1: saturated)").""",
     comment = "Weak-inversion currents are tiny (pA–nA) but exponential in \$V_G\$, like a BJT or diode, which makes them useful for very low-power circuits.")
end

register!(:subthreshold_slope, :mosfet_models, "Subthreshold slope") do rng
    κ = pick(rng, [0.6, 0.65, 0.7, 0.75, 0.8, 0.9])
    S = uconvert(u"mV", UT * log(10) / κ)
    ratio = pick(rng, [10, 100, 1000])
    ΔV = uconvert(u"mV", UT * log(ratio) / κ)
    (statement = """A MOSFET in weak inversion has κ = $(κ). What is its subthreshold slope (gate-voltage change per
     decade of current), and how much must \$V_G\$ change to change the current by a factor of $(ratio)? Use \$U_T\$ = $(fmt(UT)).""",
     answers = (S = Numeric(S; rtol=0.02, errors=[uconvert(u"mV", UT * log(10) * κ) => "divide by κ: the gate's control is weaker than the source's."]),
                dV = Numeric(ΔV; rtol=0.02)),
     hints = ["I ∝ exp(κ\$V_G\$/\$U_T\$): a decade needs κΔ\$V_G\$ = \$U_T\$ ln 10."],
     solution = """S = \$U_T\$ ln 10/κ = $(fmt(S)) per decade; for a factor of $(ratio), Δ\$V_G\$ = \$U_T\$ ln($(ratio))/κ = $(fmt(ΔV)).""",
     comment = "No MOSFET at room temperature can beat 60 mV/decade (κ = 1). This limits how far the supply voltage can scale, since the off current must stay small.")
end

register!(:gm_comparison, :mosfet_models, "Transconductance: weak vs strong inversion") do rng
    ID = decade(rng, 1e-7, 1e-5) * u"A"
    κ = pick(rng, [0.6, 0.7, 0.8])
    gw = uconvert(u"μS", κ * ID / UT)
    gs = uconvert(u"μS", sqrt(2KN * ID))
    VOV = uconvert(u"mV", 2ID / gs)
    (statement = """At \$I_D\$ = $(fmt(ID)), compare a transistor's transconductance if it is in weak inversion
     (κ = $(κ)) with what the square law predicts (\$K_n\$ = $(fmt(KN))). Find both, and the overdrive the square law
     implies. Is the square law trustworthy here (is its \$g_m\$ below the weak-inversion limit) (`:yes` or `:no`)? Use \$U_T\$ = $(fmt(UT)).""",
     answers = (gm_weak = Numeric(gw; rtol=0.02), gm_square = Numeric(gs; rtol=0.02), VOV = Numeric(VOV; rtol=0.02),
                trust = Choice(gs < gw ? :yes : :no, [:yes, :no];
                               explain = Dict(:yes => "the square law's \$g_m\$ exceeds κ\$I_D\$/\$U_T\$, the most any MOSFET can give: the transistor is in weak inversion.",
                                              :no => "the square law's \$g_m\$ is below κ\$I_D\$/\$U_T\$, so strong inversion is consistent."))),
     hints = ["Weak inversion: \$g_m\$ = κ\$I_D\$/\$U_T\$.", "Square law: \$g_m\$ = √(2\$K_n I_D\$) and \$V_{ov}\$ = 2\$I_D\$/\$g_m\$."],
     solution = """Weak: κ\$I_D\$/\$U_T\$ = $(fmt(gw)). Square law: √(2\$K_n I_D\$) = $(fmt(gs)) with \$V_{ov}\$ = $(fmt(VOV)).
     $(gs < gw ? "The square law predicts less than the weak-inversion limit κ\$I_D\$/\$U_T\$, so the transistor is in strong inversion and the square law is reasonable." : "The square law predicts more than κ\$I_D\$/\$U_T\$, which no MOSFET can exceed: the transistor is really in weak inversion and the square law doesn't apply.")""",
     comment = "\$g_m/I_D\$ peaks at κ/\$U_T\$ in weak inversion and falls as 2/\$V_{ov}\$ in strong inversion: a key trade-off between power and speed.")
end
