# ───────────────────────── pn junctions at equilibrium and reverse bias ─────────────────────────

topic!(:junctions, "pn junctions: equilibrium and reverse bias")

const VT300 = UT

builtin(NA, ND; m=Si) = uconvert(u"V", VT300 * log(NA * ND / m.ni^2))
function depletion(NA, ND, V; m=Si)        # V = total junction voltage (Vbi + VR)
    εs = permittivity(m)
    W = uconvert(u"μm", sqrt(2εs * V / q * (NA + ND) / (NA * ND)))
    xn = W * NA / (NA + ND)
    xp = W * ND / (NA + ND)
    Emax = uconvert(u"V/cm", q * ND * xn / εs)
    (; W, xn, xp, Emax)
end
dopings(rng; lo=1e14, hi=1e18) = (decade(rng, lo, hi) * cm3, decade(rng, lo, hi) * cm3)

register!(:builtin_potential, :junctions, "Built-in potential") do rng
    NA, ND = dopings(rng)
    Vbi = builtin(NA, ND)
    (statement = """An abrupt Si pn junction has \$N_A\$ = $(fmt(NA)) on the p side and
     \$N_D\$ = $(fmt(ND)) on the n side. Find the built-in potential \$V_{bi}\$.
     $(constants_note())""",
     answers = (Vbi = Numeric(Vbi; rtol=0.02,
                              errors=[VT300 * log10(NA * ND / Si.ni^2) => "check the logarithm: the formula uses the natural log.",
                                      VT300 * log(ustrip(u"cm^-3", NA * ND / Si.ni)) => "the argument of the log is \$N_A\$ \$N_D\$ / nᵢ² (nᵢ squared)."]),),
     hints = ["\$V_{bi}\$ = (kT/q) ln(\$N_A\$ \$N_D\$ / nᵢ²).", "kT/q = $(fmt(VT300)) at 300 K."],
     solution = """\$V_{bi}\$ = (kT/q) ln(\$N_A\$ \$N_D\$/nᵢ²) = $(fmt(VT300)) × ln($(fmtnum(ustrip(NA * ND / Si.ni^2)))) = $(fmt(Vbi)).""",
     comment = """\$V_{bi}\$ grows only logarithmically with doping: every factor of 10 in \$N_A\$ \$N_D\$ adds
     about 60 mV. That's why it stays within a few tenths of a volt of 0.8 V in Si.""")
end

register!(:depletion_width, :junctions, "Depletion width and peak field") do rng
    NA, ND = dopings(rng; lo=1e14, hi=1e17)
    VR = pick(rng, [0, 1, 2, 3, 5, 10]) * u"V"
    Vbi = builtin(NA, ND)
    d = depletion(NA, ND, Vbi + VR)
    nobi = depletion(NA, ND, VR == 0u"V" ? Vbi : VR)
    biasnote = VR == 0u"V" ? "at equilibrium (no applied bias)" : "with a reverse bias \$V_R\$ = $(fmt(VR))"
    (statement = """An abrupt Si pn junction has \$N_A\$ = $(fmt(NA)) and \$N_D\$ = $(fmt(ND)). Find,
     $biasnote: the depletion width W, its extents \$x_n\$ (into the n side) and \$x_p\$ (into the
     p side), and the peak electric field \$E_{max}\$. $(constants_note())""",
     answers = (W = Numeric(d.W; rtol=0.03, errors=VR == 0u"V" ? [] : [nobi.W => "include the built-in potential: the junction voltage is \$V_{bi}\$ + \$V_R\$."]),
                xn = Numeric(d.xn; rtol=0.03, errors=[d.xp => "that's \$x_p\$: the depletion region extends further into the *lightly* doped side."]),
                xp = Numeric(d.xp; rtol=0.03, errors=[d.xn => "that's \$x_n\$: the depletion region extends further into the *lightly* doped side."]),
                Emax = Numeric(d.Emax; rtol=0.03)),
     hints = ["First find \$V_{bi}\$ = (kT/q) ln(\$N_A\$ \$N_D\$/nᵢ²).",
              "W = √(2\$ε_s\$ (\$V_{bi}\$ + \$V_R\$)/q · (1/\$N_A\$ + 1/\$N_D\$)).",
              "Charge balance: \$N_A\$ \$x_p\$ = \$N_D\$ \$x_n\$, with \$x_n\$ + \$x_p\$ = W.",
              "The field peaks at the metallurgical junction: \$E_{max}\$ = q \$N_D\$ \$x_n\$ / \$ε_s\$."],
     solution = """\$V_{bi}\$ = $(fmt(Vbi)); the junction voltage is \$V_{bi}\$ + \$V_R\$ = $(fmt(Vbi + VR)).

     W = √(2\$ε_s\$ (\$V_{bi}\$ + \$V_R\$)/q · (1/\$N_A\$ + 1/\$N_D\$)) = $(fmt(d.W)).

     \$x_n\$ = W \$N_A\$/(\$N_A\$ + \$N_D\$) = $(fmt(d.xn)), \$x_p\$ = W \$N_D\$/(\$N_A\$ + \$N_D\$) = $(fmt(d.xp)).

     \$E_{max}\$ = q \$N_D\$ \$x_n\$/\$ε_s\$ = $(fmt(d.Emax)).""",
     comment = """The depletion region extends mostly into the lightly doped side, and W grows
     as the square root of the junction voltage.""")
end

register!(:one_sided, :junctions, "One-sided junction") do rng
    heavy = decade(rng, 1e18, 1e19) * cm3
    light = decade(rng, 1e14, 1e16) * cm3
    pplus = rand(rng, Bool)
    NA, ND = pplus ? (heavy, light) : (light, heavy)
    VR = pick(rng, [1, 2, 5, 10]) * u"V"
    Vbi = builtin(NA, ND)
    d = depletion(NA, ND, Vbi + VR)
    frac = (pplus ? d.xn : d.xp) / d.W
    (statement = """A $(pplus ? "p⁺n" : "n⁺p") Si junction has \$N_A\$ = $(fmt(NA)) and
     \$N_D\$ = $(fmt(ND)), reverse biased at \$V_R\$ = $(fmt(VR)). On which side (`:p` or `:n`) does
     most of the depletion region lie? Find the depletion width W. $(constants_note())""",
     answers = (side = Choice(pplus ? :n : :p, [:p, :n]; explain=Dict((pplus ? :p : :n) => "the depletion region extends into the *lightly* doped side, where more volume is needed to uncover the same charge.")),
                W = Numeric(d.W; rtol=0.03)),
     hints = ["Charge balance: \$N_A\$ \$x_p\$ = \$N_D\$ \$x_n\$. Which x must be larger?",
              "One-sided approximation: W ≈ √(2\$ε_s\$ (\$V_{bi}\$ + \$V_R\$)/(q \$N_{light}\$))."],
     solution = """The $(pplus ? "n" : "p") side is $(fmtnum(ustrip(heavy / light))) times lighter
     doped, so it holds $(round(100frac; digits=2))% of W. \$V_{bi}\$ = $(fmt(Vbi)) and
     W ≈ √(2\$ε_s\$(\$V_{bi}\$ + \$V_R\$)/(q \$N_{light}\$)) = $(fmt(d.W)).""",
     comment = """In a one-sided junction the lightly doped side sets W, the capacitance and the
     breakdown voltage; the heavy side barely matters.""")
end

register!(:junction_capacitance, :junctions, "Junction capacitance") do rng
    NA, ND = dopings(rng; lo=1e15, hi=1e18)
    side = pick(rng, [20, 50, 100, 200]) * u"μm"
    A = uconvert(u"cm^2", side^2)
    VR = pick(rng, [1, 2, 3, 5, 10]) * u"V"
    Vbi = builtin(NA, ND)
    εs = permittivity(Si)
    C(V) = uconvert(u"pF", εs * A / depletion(NA, ND, V).W)
    C0, C1 = C(Vbi), C(Vbi + VR)
    (statement = """A Si pn diode has \$N_A\$ = $(fmt(NA)), \$N_D\$ = $(fmt(ND)) and a square junction
     $(fmt(side)) on a side. Find its junction capacitance at zero bias (C0) and at a reverse
     bias of $(fmt(VR)) (C1). $(constants_note())""",
     answers = (C0 = Numeric(C0; rtol=0.03), C1 = Numeric(C1; rtol=0.03,
                errors=[C(VR) => "include the built-in potential: the junction voltage is \$V_{bi}\$ + \$V_R\$."])),
     hints = ["The depletion region acts as a parallel-plate capacitor: C = \$ε_s\$ A / W.",
              "Find W at \$V_{bi}\$ (zero bias) and at \$V_{bi}\$ + \$V_R\$.",
              "A = $(fmt(side))² = $(fmt(A))."],
     solution = """\$V_{bi}\$ = $(fmt(Vbi)). W(0) = $(fmt(depletion(NA, ND, Vbi).W)) and
     W(\$V_R\$) = $(fmt(depletion(NA, ND, Vbi + VR).W)). C = \$ε_s\$ A/W gives C0 = $(fmt(C0)) and
     C1 = $(fmt(C1)): C ∝ 1/√(\$V_{bi}\$ + \$V_R\$).""",
     comment = """Reverse bias widens the depletion region and lowers the capacitance: the
     principle of the varactor diode, used for voltage-tuned oscillators.""")
end

register!(:bias_for_width, :junctions, "Reverse bias for a given depletion width") do rng
    NA, ND = dopings(rng; lo=1e14, hi=1e17)
    Vbi = builtin(NA, ND)
    W0 = depletion(NA, ND, Vbi).W
    Wt = round(u"μm", W0 * pick(rng, [1.5, 2, 2.5, 3, 4]); sigdigits=2)
    Vtot = uconvert(u"V", q * Wt^2 / (2 * permittivity(Si)) * NA * ND / (NA + ND))
    VR = Vtot - Vbi
    (statement = """An abrupt Si pn junction has \$N_A\$ = $(fmt(NA)) and \$N_D\$ = $(fmt(ND)). What
     reverse bias \$V_R\$ makes the depletion width W = $(fmt(Wt))? $(constants_note())""",
     answers = (VR = Numeric(VR; rtol=0.03, errors=[Vtot => "that is \$V_{bi}\$ + \$V_R\$, the total junction voltage; subtract \$V_{bi}\$."]),),
     hints = ["Invert W = √(2\$ε_s\$ (\$V_{bi}\$ + \$V_R\$)/q · (1/\$N_A\$ + 1/\$N_D\$)) for \$V_{bi}\$ + \$V_R\$.",
              "Then subtract \$V_{bi}\$ = (kT/q) ln(\$N_A\$ \$N_D\$/nᵢ²)."],
     solution = """\$V_{bi}\$ + \$V_R\$ = q W² /(2\$ε_s\$) · \$N_A\$ \$N_D\$/(\$N_A\$ + \$N_D\$) = $(fmt(Vtot)); with
     \$V_{bi}\$ = $(fmt(Vbi)), \$V_R\$ = $(fmt(VR)).""",
     comment = "Doubling W takes four times the junction voltage: W ∝ √(\$V_{bi}\$ + \$V_R\$).")
end

# ───────── breakdown ─────────

topic!(:breakdown, "Zener and avalanche breakdown")

# Empirical breakdown voltage of a one-sided abrupt Si junction (Sze & Gibbons).
vbr(N) = 60.0u"V" * (ustrip(cm3, N) / 1e16)^(-3 / 4)

register!(:breakdown_mechanism, :breakdown, "Breakdown voltage and mechanism") do rng
    N = decade(rng, 1e15, 2e18; mantissas=(1, 2, 3, 5)) * cm3
    V = vbr(N)
    Eg = Si.Eg
    mech = V < 4 * ustrip(u"eV", Eg) * u"V" ? :zener : V > 6 * ustrip(u"eV", Eg) * u"V" ? :avalanche : :both
    tc = Dict(:zener => :negative, :avalanche => :positive, :both => :near_zero)[mech]
    pplus = rand(rng, Bool)
    (statement = """A $(pplus ? "p⁺n" : "n⁺p") Si junction has a lightly doped side of
     $(fmt(N)). Estimate its breakdown voltage with the empirical one-sided result
     \$V_{BR}\$ ≈ 60 V × (N/10¹⁶ cm⁻³)^(−3/4). Which mechanism dominates (`:zener`, `:avalanche` or
     `:both`)? Does the breakdown voltage increase or decrease with temperature
     (`:positive`, `:negative` or `:near_zero` temperature coefficient)?
     Rule of thumb: Zener (tunneling) below about 4\$E_g\$/q, avalanche above about 6\$E_g\$/q, with
     \$E_g\$ = $(fmt(Eg)).""",
     answers = (VBR = Numeric(V; rtol=0.03),
                mechanism = Choice(mech, [:zener, :avalanche, :both]),
                tempco = Choice(tc, [:positive, :negative, :near_zero];
                                explain=Dict(:positive => "a positive tempco belongs to avalanche: hotter lattices scatter carriers more, so they need a higher field to gain the ionizing energy.",
                                             :negative => "a negative tempco belongs to Zener tunneling: the bandgap shrinks as temperature rises, making tunneling easier.",
                                             :near_zero => "near-zero tempco happens only around 5–6 V, where both mechanisms contribute."))),
     hints = ["Heavier doping → narrower depletion region → higher field at a lower voltage.",
              "Compare \$V_{BR}\$ with 4\$E_g\$/q ≈ $(fmt(4 * ustrip(u"eV", Eg) * u"V")) and 6\$E_g\$/q ≈ $(fmt(6 * ustrip(u"eV", Eg) * u"V")).",
              "Tunneling gets easier as \$E_g\$ shrinks with temperature; avalanche gets harder as phonon scattering increases."],
     solution = """\$V_{BR}\$ ≈ 60 V × ($(fmtnum(ustrip(cm3, N) / 1e16)))^(−3/4) = $(fmt(V)).
     That is $(mech == :zener ? "below 4\$E_g\$/q, so tunneling (Zener) breakdown dominates" :
               mech == :avalanche ? "above 6\$E_g\$/q, so avalanche breakdown dominates" :
               "between 4\$E_g\$/q and 6\$E_g\$/q, so both mechanisms contribute"), and the temperature
     coefficient is $(replace(string(tc), "_" => " ")).""",
     comment = """Zener diodes near 5–6 V have the most stable breakdown voltage, because the
     opposite temperature coefficients of the two mechanisms cancel.""")
end

register!(:critical_field, :breakdown, "Critical field from a breakdown measurement") do rng
    N = decade(rng, 1e15, 1e17; mantissas=(1, 2, 5)) * cm3
    V = round(u"V", vbr(N) * (0.9 + 0.2rand(rng)); sigdigits=2)
    E = uconvert(u"V/cm", sqrt(2q * N * V / permittivity(Si)))
    (statement = """A one-sided Si junction whose lightly doped side has N = $(fmt(N)) breaks
     down at \$V_R\$ = $(fmt(V)). Estimate the critical (peak) field at breakdown, neglecting \$V_{bi}\$.
     Use \$ε_s\$ = $(Si.εr) ε₀, ε₀ = $(fmt(ε0)), q = $(fmt(q)).""",
     answers = (Ecrit = Numeric(E; rtol=0.03, errors=[E / sqrt(2) => "for a triangular field profile, V = \$E_{max}\$ W/2 (not \$E_{max}\$ W)."]),),
     hints = ["One-sided: W = √(2\$ε_s\$ V/(qN)) and \$E_{max}\$ = qN W/\$ε_s\$.",
              "Combine them: \$E_{max}\$ = √(2qNV/\$ε_s\$)."],
     solution = "\$E_{crit}\$ = √(2 q N \$V_{BR}\$/\$ε_s\$) = $(fmt(E)).",
     comment = """The critical field rises only slowly with doping (a few × 10⁵ V/cm in Si), so the
     breakdown voltage falls roughly as 1/N.""")
end
