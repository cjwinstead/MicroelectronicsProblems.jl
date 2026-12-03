# ───────────────────────── conductivity, drift and diffusion ─────────────────────────
# Includes problems ported from the course's Octave bank (sires.yaml, efield.yaml,
# diffusion.yaml, totalcurrent.yaml).

topic!(:transport, "Conductivity, drift and diffusion")

register!(:intrinsic_resistance, :transport, "Resistance of intrinsic Si") do rng
    L = pick(rng, [1, 2, 5]) * u"mm"
    W = rand(rng, 50:150) * u"μm"
    t = rand(rng, 50:200) * u"μm"
    μn = rand(rng, 900:1400) * u"cm^2/(V*s)"
    μp = rand(rng, 350:700) * u"cm^2/(V*s)"
    ρ = uconvert(u"Ω*cm", 1 / (q * Si.ni * (μn + μp)))
    R = uconvert(u"MΩ", ρ * L / (W * t))
    (statement = """A bar of intrinsic single-crystal Si is $(fmt(L)) long, $(fmt(W)) wide
     and $(fmt(t)) thick. A voltage is applied along its length. Find the resistivity ρ and
     the resistance R. Use nᵢ = $(fmt(Si.ni)), \$μ_n\$ = $(fmt(μn)), \$μ_p\$ = $(fmt(μp)),
     q = $(fmt(q)). (Careful with the units.)""",
     answers = (rho = Numeric(ρ; rtol=0.05, errors=[1 / (q * Si.ni * μn) => "intrinsic Si has holes as well as electrons: σ = q nᵢ (\$μ_n\$ + \$μ_p\$)."]),
                R = Numeric(R; rtol=0.05)),
     hints = ["σ = q(n \$μ_n\$ + p \$μ_p\$), and n = p = nᵢ in intrinsic material.",
              "R = ρ L/(W t). Convert everything to cm first."],
     solution = """σ = q nᵢ (\$μ_n\$ + \$μ_p\$), so ρ = 1/σ = $(fmt(ρ)). With L/(W t) =
     $(fmt(uconvert(u"cm^-1", L / (W * t)))): R = ρ L/(W t) = $(fmt(R)).""",
     comment = """Intrinsic Si is a poor conductor (ρ of order 10⁵ Ω·cm): a tiny fraction of a
     percent of doping changes its resistivity by orders of magnitude.""")
end

register!(:doped_resistivity, :transport, "Resistivity of doped Si") do rng
    ntype = rand(rng, Bool)
    N = decade(rng, 1e14, 1e17; mantissas=(1, 2, 5)) * cm3
    μ = ntype ? rand(rng, 900:1400) * u"cm^2/(V*s)" : rand(rng, 350:500) * u"cm^2/(V*s)"
    ρ = uconvert(u"Ω*cm", 1 / (q * N * μ))
    dop = ntype ? pick(rng, DONORS) : pick(rng, ACCEPTORS)
    (statement = """Si is doped with $dop at $(fmt(N)). The majority-carrier mobility at
     this doping is $(fmt(μ)). Find the resistivity. q = $(fmt(q)).""",
     answers = (rho = Numeric(ρ; rtol=0.05),),
     hints = ["Only the majority carriers matter: σ ≈ q N μ."],
     solution = "σ = q N μ = $(fmt(uconvert(u"S/cm", 1 / ρ))), so ρ = $(fmt(ρ)).",
     comment = "Resistivity is set almost entirely by the majority carriers.")
end

register!(:drift_field, :transport, "Electric field and drift current") do rng
    μn = 100 * rand(rng, 9:13) * u"cm^2/(V*s)"
    J = 0.1 * rand(rng, 5:15) * u"μA/cm^2"
    E = uconvert(u"V/cm", J / (q * Si.ni * μn))
    (statement = """A piece of intrinsic Si carries an electron drift current density
     \$J_n\$ = $(fmt(J; unit=u"μA/cm^2")). The electron mobility is $(fmt(μn)). Find the electric
     field. nᵢ = $(fmt(Si.ni)), q = $(fmt(q)).""",
     answers = (E = Numeric(E; rtol=0.05),),
     hints = ["\$J_n\$ = q n \$μ_n\$ E, with n = nᵢ."],
     solution = "E = \$J_n\$/(q nᵢ \$μ_n\$) = $(fmt(E)).",
     comment = "Drift current density is proportional to carrier density, mobility and field.")
end

register!(:diffusion_current, :transport, "Diffusion current density") do rng
    N0 = 1e11 * rand(rng, 1:20) * cm3
    μn = 100 * rand(rng, 7:13) * u"cm^2/(V*s)"
    x = rand(rng, 50:200) * u"nm"
    λ = 100u"nm"
    Dn = uconvert(u"cm^2/s", ustrip(u"V", UT) * u"V" * μn)
    J = uconvert(u"A/cm^2", q * Dn * N0 / λ * exp(-x / λ))
    (statement = """The electron concentration in a semiconductor is n(x) = N₀ exp(−x/λ),
     with N₀ = $(fmt(N0)) and λ = $(fmt(λ)). Find the magnitude of the electron diffusion
     current density at x = $(fmt(x)), and the direction of the *current* along x
     (`:plus_x` or `:minus_x`). \$μ_n\$ = $(fmt(μn)), \$U_T\$ = $(fmt(UT)), q = $(fmt(q)).""",
     answers = (J = Numeric(J; rtol=0.05, errors=[J * exp(x / λ) => "evaluate at x: the gradient decays as exp(−x/λ)."]),
                direction = Choice(:minus_x, [:plus_x, :minus_x];
                                   explain=Dict(:plus_x => "electrons diffuse toward +x (down the gradient), but they are negative, so the current flows toward −x."))),
     hints = ["Einstein relation: \$D_n\$ = \$μ_n\$ \$U_T\$.",
              "\$J_n\$ = q \$D_n\$ dn/dx, and dn/dx = −(N₀/λ) exp(−x/λ)."],
     solution = """\$D_n\$ = \$μ_n\$ \$U_T\$ = $(fmt(Dn)). dn/dx = −(N₀/λ)exp(−x/λ), so
     \$J_n\$ = q \$D_n\$ dn/dx = −$(fmt(J)): magnitude $(fmt(J)), pointing toward −x.""",
     comment = """Electrons diffuse down their concentration gradient, so electron diffusion
     current flows *up* the gradient.""")
end

register!(:total_current, :transport, "Combined drift and diffusion current") do rng
    I = 1e-3 * rand(rng, 1:20) * u"A"
    Idiff = uconvert(u"μA", I / 10 * rand(rng, 1:7))
    Idrift = uconvert(u"μA", I - Idiff)
    (statement = """A Si device carries a total terminal current I = $(fmt(I)). At a position
     x inside it, the diffusion current is $(fmt(Idiff)). What is the drift current at x?""",
     answers = (Idrift = Numeric(Idrift; rtol=0.02, errors=[I + Idiff => "the components add up to the total: subtract."]),),
     hints = ["The total current is the same at every x, and it is the sum of drift and diffusion."],
     solution = "\$I_{drift}\$ = I − \$I_{diff}\$ = $(fmt(Idrift)).",
     comment = """Drift and diffusion components superimpose within the material: they simply
     add to the total current.""")
end
