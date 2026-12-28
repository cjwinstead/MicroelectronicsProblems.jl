# ───────────────────────── carrier concentrations ─────────────────────────
# Ported from the course's Octave homework bank (cold.yaml, fixedcharge.yaml,
# netcharge.yaml, fermi.yaml, extrinsic.yaml, pweak.yaml, nholes.yaml, pholes.yaml,
# mixed.yaml), with more of each problem randomized.

topic!(:carriers, "Carrier concentrations and doping")

const DONORS = ["phosphorus", "arsenic", "antimony"]
const ACCEPTORS = ["boron", "aluminum", "gallium"]
cm3 = u"cm^-3"
ni_note(m=Si) = "nᵢ = $(fmt(m.ni)) for $(m.name) at room temperature"

register!(:cold, :carriers, "Cold semiconductor") do rng
    m = pick(rng, [Si, Ge, GaAs])
    (statement = """A piece of intrinsic $(m.name) is cooled toward absolute zero. As T → 0 K,
     what is the density of **mobile** carriers in the material (in cm⁻³)?""",
     answers = (n = Numeric(0.0cm3; atol=1.0cm3),),
     hints = ["Mobile carriers come from electrons excited across the bandgap. How much
              thermal energy is available at 0 K?"],
     solution = """At 0 K every electron is in the lowest available state: the valence band
     is full and the conduction band empty. A full band and an empty band carry no current,
     so there are no mobile carriers: n = p = 0.""",
     comment = """At absolute zero all the electrons are below the Fermi level. The
     conduction band is above it, so it must be empty.""")
end

register!(:fixed_charge, :carriers, "Non-mobile charge density") do rng
    NA = 1e13 * rand(rng, 1:100) * cm3
    dop = pick(rng, ACCEPTORS)
    (statement = """A piece of extrinsic single-crystal Si is doped with $dop at a
     concentration \$N_A\$ = $(fmt(NA)). What is the density of **non-mobile** electrons
     within the material at equilibrium (electrons per cm³)? $(ni_note()).""",
     answers = (n_fixed = Numeric(NA; rtol=0.05, errors=[Si.ni^2 / NA => "that is the density of *mobile* electrons (the minority carriers)."]),),
     hints = ["What does each $dop atom do to the electrons of its neighbours when it ionizes?",
              "An ionized acceptor has captured one electron. That electron stays bound at the acceptor's fixed position."],
     solution = """Each acceptor ionizes by capturing an electron from the valence band. That
     leaves a mobile hole and a **fixed** negative charge at the acceptor site. So the density
     of non-mobile electrons equals the acceptor density: $(fmt(NA)).""",
     comment = """Every acceptor adds a mobile carrier by becoming ionized. The ionization leaves
     an opposite charge at the dopant's fixed position in the crystal lattice.""")
end

register!(:net_charge, :carriers, "Net charge density") do rng
    NA = 1e13 * rand(rng, 1:100) * cm3
    dop = pick(rng, ACCEPTORS)
    (statement = """A piece of extrinsic single-crystal Si is doped with $dop at a
     concentration \$N_A\$ = $(fmt(NA)). What is the **net** charge density within the material at
     equilibrium (in C/cm³)? $(ni_note()), q = $(fmt(q)).""",
     answers = (rho = Numeric(0.0u"C/cm^3"; atol=1e-12u"C/cm^3",
                            errors=[q * NA => "that is the charge of the holes alone; what about the ionized acceptors?",
                                    -q * NA => "that is the charge of the ionized acceptors alone; what about the holes?"]),),
     hints = ["Count the charges: holes (+), ionized acceptors (−), electrons (−)."],
     solution = """The mobile holes (density ≈ \$N_A\$) carry +\$qN_A\$; the ionized acceptors carry
     −\$qN_A\$; the few electrons are negligible. Charge neutrality: ρ = q(p − n − \$N_A\$⁻) = 0.""",
     comment = """At equilibrium, in a uniformly doped region, the mobile charges are cancelled
     by fixed charges of opposite polarity, so the net charge density is zero.""")
end

register!(:degenerate, :carriers, "Doping for a Fermi level at the band edge") do rng
    m = pick(rng, [Si, Ge, GaAs])
    T = pick(rng, [293, 300]) * u"K"
    kT = uconvert(u"eV", kB * T)
    N = m.ni * exp(m.Eg / 2 / kT)
    (statement = """A semiconductor ($(m.name)) has bandgap \$E_g\$ = $(fmt(m.Eg)), and its
     intrinsic Fermi level Eᵢ is at the center of the gap. What doping concentration puts the
     Fermi level \$E_F\$ at the conduction band edge \$E_c\$? Use nᵢ = $(fmt(m.ni)),
     k = $(fmt(kB; sig=4)), T = $(round(Int, ustrip(T))) K.""",
     answers = (N = Numeric(uconvert(cm3, N); rtol=0.05, decades=0.03,
                            errors=[m.ni * exp(m.Eg / kT) => "\$E_c\$ is \$E_g\$/2 above Eᵢ, not \$E_g\$."]),),
     hints = ["n = nᵢ exp((\$E_F\$ − Eᵢ)/kT).", "With \$E_F\$ = \$E_c\$, \$E_F\$ − Eᵢ = \$E_g\$/2. Doping \$N_D\$ ≈ n."],
     solution = """\$\$n = \$n_i\$ \\exp\\frac{E_F - \$E_i\$}{kT} = \$n_i\$ \\exp\\frac{E_g}{2kT}\$\$
     with kT = $(fmt(kT; sig=4)): \$N_D\$ ≈ n = $(fmt(uconvert(cm3, N))).""",
     comment = """When the doping is so high that the Fermi level reaches the conduction band, the
     material is **degenerate**: it acts more like a metal, and the simple semiconductor
     equations start to fail. The dopant density is then a noticeable fraction of the density of
     atoms in the lattice.""")
end

register!(:extrinsic, :carriers, "Donors or acceptors?") do rng
    donor = rand(rng, Bool)
    dop = donor ? pick(rng, DONORS) : pick(rng, ACCEPTORS)
    N = decade(rng, 1e13, 1e18; mantissas=(1, 2, 3, 5)) * cm3
    ask_holes = rand(rng, Bool)
    maj, mino = N, Si.ni^2 / N
    val = (donor == ask_holes) ? mino : maj        # donor & holes → minority, etc.
    carrier = ask_holes ? "holes" : "electrons"
    (statement = """A piece of single-crystal Si is doped with $dop (it has
     $(donor ? 5 : 3) valence electrons) at a concentration of $(fmt(N)). What is the
     concentration of mobile **$carrier** in this material? $(ni_note()).""",
     answers = (doping = Choice(donor ? :n : :p, [:n, :p]; explain=Dict(donor ? :p => "$dop has 5 valence electrons: one more than Si, so it donates an electron." :
                                                                          :n => "$dop has 3 valence electrons: one fewer than Si, so it accepts an electron.")),
                conc = Numeric(val; rtol=0.05, errors=[(val == maj ? mino : maj) => "that is the concentration of the other carrier type."])),
     hints = ["Si has 4 valence electrons. A dopant with 5 is a donor; with 3, an acceptor.",
              "Majority carriers ≈ the dopant concentration; minority carriers follow from n·p = nᵢ²."],
     solution = """$dop is $(donor ? "a donor (5 valence electrons)" : "an acceptor (3 valence electrons)"),
     so the material is **$(donor ? "n" : "p")-type** with $(donor ? "n" : "p") ≈ $(fmt(N)).
     The $carrier are the $(val == maj ? "majority" : "minority") carriers:
     $(val == maj ? "$(fmt(N))" : "nᵢ²/N = $(fmt(mino))").""",
     comment = """The majority carrier concentration is set by the doping; the minority
     concentration by the mass-action law, n·p = nᵢ².""")
end

register!(:weak_doping, :carriers, "Very light doping") do rng
    NA = 1e4 * rand(rng, 1:1000) * cm3
    dop = pick(rng, ACCEPTORS)
    p = NA / 2 + sqrt((NA / 2)^2 + Si.ni^2)
    (statement = """A piece of Si is doped with $dop at a concentration \$N_A\$ = $(fmt(NA)).
     What is the equilibrium concentration of mobile holes at room temperature (carriers per
     cm³)? $(ni_note()).""",
     answers = (p = Numeric(uconvert(cm3, p); rtol=0.05, errors=[NA => "\$N_A\$ is far smaller than nᵢ here; is the doping significant?"]),),
     hints = ["Compare \$N_A\$ with nᵢ.", "When \$N_A\$ ≪ nᵢ, the thermally generated carriers dominate."],
     solution = """Charge neutrality with n = nᵢ²/p gives p = \$N_A\$/2 + √((\$N_A\$/2)² + nᵢ²) =
     $(fmt(uconvert(cm3, p))). Since \$N_A\$ ≪ nᵢ, p ≈ nᵢ: the material is essentially intrinsic.""",
     comment = """When the dopant concentration is much smaller than the intrinsic carrier
     concentration, the doping has a negligible effect.""")
end

register!(:minority, :carriers, "Minority carrier concentration") do rng
    ntype = rand(rng, Bool)
    N = rand(rng, 1:100) * 1e15 * cm3
    dop = ntype ? pick(rng, DONORS) : pick(rng, ACCEPTORS)
    carrier = ntype ? "holes" : "electrons"
    val = Si.ni^2 / N
    (statement = """A piece of Si is doped with $dop at a concentration of $(fmt(N)). What
     is the equilibrium concentration of mobile **$carrier** at room temperature (carriers per
     cm³)? $(ni_note()).""",
     answers = (conc = Numeric(uconvert(cm3, val); rtol=0.05, errors=[N => "that is the majority carrier concentration."]),),
     hints = ["Is $dop a donor or an acceptor? Are $carrier the majority or minority carriers?",
              "Mass action: n·p = nᵢ²."],
     solution = """$dop is $(ntype ? "a donor" : "an acceptor"), so $(ntype ? "n" : "p") ≈ $(fmt(N))
     and the $carrier are minority carriers: nᵢ²/N = $(fmt(uconvert(cm3, val))).""",
     comment = "The majority concentration is fixed by doping, so the minority one follows from nᵢ²/N.")
end

register!(:majority, :carriers, "Majority carrier concentration") do rng
    N = rand(rng, 1:20) * 1e15 * cm3
    dop = pick(rng, ACCEPTORS)
    (statement = """A piece of Si is doped with $dop at a concentration \$N_A\$ = $(fmt(N)).
     What is the equilibrium concentration of mobile holes at room temperature (carriers per
     cm³)? $(ni_note()).""",
     answers = (p = Numeric(N; rtol=0.05, errors=[Si.ni^2 / N => "that is the electron (minority) concentration."]),),
     hints = ["$dop is an acceptor: each atom contributes one hole."],
     solution = "Every acceptor is ionized at room temperature, so p ≈ \$N_A\$ = $(fmt(N)) (≫ nᵢ).",
     comment = "With \$N_A\$ ≫ nᵢ, the hole concentration is simply the acceptor concentration.")
end

register!(:compensated, :carriers, "Mixed dopant species") do rng
    big = decade(rng, 1e15, 1e17; mantissas=(1, 2, 5)) * cm3
    small = big / pick(rng, [2, 5, 10, 100, 1000])
    donors_win = rand(rng, Bool)
    ND, NA = donors_win ? (big, small) : (small, big)
    net = abs(ND - NA)
    p = donors_win ? Si.ni^2 / net : net
    a = pick(rng, ACCEPTORS); d = pick(rng, DONORS)
    (statement = """A piece of single-crystal Si is doped with $a at \$N_A\$ = $(fmt(NA)) and,
     at the same time, with $d at \$N_D\$ = $(fmt(ND)). What is the concentration of mobile
     **holes**? $(ni_note()).""",
     answers = (p = Numeric(uconvert(cm3, p); rtol=0.05,
                            errors=[(donors_win ? Si.ni^2 / ND : NA) => "the two dopants compensate: use the *net* doping |\$N_D\$ − \$N_A\$|."]),),
     hints = ["Donors and acceptors cancel each other: the net doping is |\$N_D\$ − \$N_A\$|.",
              "Which type dominates? The majority concentration is the net doping; the minority one follows from nᵢ²."],
     solution = """$(donors_win ? "Donors" : "Acceptors") dominate, with net doping $(fmt(net)).
     $(donors_win ? "n ≈ $(fmt(net)), so p = nᵢ²/n = $(fmt(uconvert(cm3, p)))." : "p ≈ \$N_A\$ − \$N_D\$ = $(fmt(net)).")""",
     comment = """The dopants compensate: what matters is the net doping. When one species is far
     more plentiful, the other makes little difference.""")
end
