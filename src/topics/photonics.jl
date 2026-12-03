# ───────────────────────── photons and junctions ─────────────────────────
# From the "Optoelectronic Behavior of PN Junctions" lecture: absorption and the bandgap,
# photocurrent, pixel sensors, PIN capacitance, LED materials.

topic!(:photonics, "Photons, photodiodes and LEDs")

const HC = 1239.84u"eV*nm"            # h·c
const LED_MATERIALS = [               # name, bandgap, direct?
    ("Si", 1.12u"eV", false), ("Ge", 0.66u"eV", false), ("GaAs", 1.42u"eV", true),
    ("GaN", 3.4u"eV", true), ("GaP", 2.26u"eV", false), ("InP", 1.34u"eV", true),
    ("GaAs₀.₆P₀.₄", 1.9u"eV", true), ("AlAs", 2.16u"eV", false)]
hc_note() = "Use hc = 1240 eV·nm."
const PHOTO_MATERIALS = [Si, Ge, GaAs]

register!(:photon_absorption, :photonics, "Is the photon absorbed?") do rng
    m = pick(rng, PHOTO_MATERIALS)
    local λ, E
    for _ in 1:100
        λ = pick(rng, [365, 405, 450, 532, 650, 780, 850, 880, 940, 1064, 1310, 1550, 1900]) * u"nm"
        E = uconvert(u"eV", HC / λ)
        abs(E - m.Eg) > 0.04u"eV" && break
    end
    absorbed = E > m.Eg
    (statement = """Light of wavelength λ = $(fmt(λ)) falls on a $(m.name) photodiode (\$E_g\$ = $(fmt(m.Eg))).
     What is the photon energy, and can these photons create electron-hole pairs
     (`:absorbed` or `:passes_through`)? $(hc_note())""",
     answers = (E = Numeric(E; rtol=0.02), result = Choice(absorbed ? :absorbed : :passes_through, [:absorbed, :passes_through];
                explain = Dict(:absorbed => "the photon energy is below the bandgap: it can't lift an electron across, so the material is transparent to it.",
                               :passes_through => "the photon energy exceeds the bandgap, so it can lift an electron into the conduction band."))),
     hints = ["E = hc/λ.", "A photon is absorbed only if its energy is at least \$E_g\$."],
     solution = """E = hc/λ = 1240 eV·nm / $(fmt(λ)) = $(fmt(E)), which is $(absorbed ? "above" : "below") \$E_g\$ = $(fmt(m.Eg)),
     so the photons $(absorbed ? "are absorbed and generate electron-hole pairs" : "pass through without creating pairs").""",
     comment = """Photons far above the bandgap (blue, UV) are absorbed close to the surface, often before
     they reach the depletion region; photons just above it (red, IR) penetrate deeply.""")
end

register!(:cutoff_wavelength, :photonics, "Cutoff wavelength of a photodetector") do rng
    m = pick(rng, PHOTO_MATERIALS)
    λc = uconvert(u"nm", HC / m.Eg)
    (statement = """What is the longest wavelength a $(m.name) photodiode can detect (\$E_g\$ = $(fmt(m.Eg)))? $(hc_note())""",
     answers = (lambda_c = Numeric(λc; rtol=0.02, errors=[uconvert(u"nm", 1240u"nm" * ustrip(u"eV", m.Eg)) => "λ = hc/E: divide by the bandgap, don't multiply."]),),
     hints = ["Longer wavelength means lower photon energy.", "Set hc/λ = \$E_g\$."],
     solution = """\$λ_c\$ = hc/\$E_g\$ = 1240 eV·nm / $(fmt(m.Eg)) = $(fmt(λc)). Longer wavelengths carry less than \$E_g\$.""",
     comment = "This is why silicon cameras see near-infrared (up to about 1.1 μm) but not the 1.55 μm light used in fiber links.")
end

register!(:photocurrent, :photonics, "Photocurrent from optical power") do rng
    λ = pick(rng, [650, 780, 850, 880, 940]) * u"nm"
    P = decade(rng, 1e-6, 1e-3) * u"W"
    η = pick(rng, [0.5, 0.6, 0.7, 0.8, 0.9])
    E = uconvert(u"eV", HC / λ)
    rate = uconvert(u"s^-1", P / uconvert(u"J", E))
    Iph = uconvert(u"μA", η * q * rate)
    R = uconvert(u"A/W", Iph / P)
    (statement = """A silicon photodiode receives $(fmt(P)) of light at λ = $(fmt(λ)) and has quantum
     efficiency η = $(η) (the fraction of photons that produce a collected electron-hole pair).
     Find the photon arrival rate, the photocurrent, and the responsivity \$I_{ph}\$/P. $(hc_note()) q = $(fmt(q)).""",
     answers = (rate = Numeric(rate; rtol=0.02), Iph = Numeric(Iph; rtol=0.02, errors=[Iph / η => "only a fraction η of the photons produce current."]),
                R = Numeric(R; rtol=0.02)),
     hints = ["Each photon carries E = hc/λ; the rate is P/E (convert eV to J with q).",
              "\$I_{ph}\$ = η q × (photon rate)."],
     solution = """E = hc/λ = $(fmt(E)) = $(fmt(uconvert(u"J", E))). The photon rate is P/E = $(fmtnum(ustrip(u"s^-1", rate))) per second, so
     \$I_{ph}\$ = η q P/E = $(fmt(Iph)) and the responsivity is $(fmt(R)).""",
     comment = "The photocurrent is proportional to the photon flux, which is what makes a reverse-biased photodiode a linear light sensor.")
end

register!(:pixel_exposure, :photonics, "Active pixel sensor exposure time") do rng
    C = pick(rng, [5, 10, 20, 50]) * u"fF"
    ΔV = pick(rng, [0.5, 1.0, 1.5, 2.0]) * u"V"
    Iph = decade(rng, 1e-13, 1e-10) * u"A"
    t = uconvert(u"ms", C * ΔV / Iph)
    (statement = """An active pixel's photodiode node (capacitance $(fmt(C))) is reset and then discharged
     by a photocurrent of $(fmt(Iph)). How long until its voltage has dropped by $(fmt(ΔV)) (where the pixel saturates)?""",
     answers = (t = Numeric(t; rtol=0.02),),
     hints = ["The discharge rate is \$I_{ph}\$/C.", "t = C ΔV / \$I_{ph}\$."],
     solution = """The node discharges at \$I_{ph}\$/C, so t = C ΔV/\$I_{ph}\$ = $(fmt(t)).""",
     comment = """Brighter light saturates the pixel sooner. Adjusting the exposure (discharge) time is how
     an image sensor covers light levels spanning far more than its three-or-so decades of linear range.""")
end

register!(:led_material, :photonics, "LED emission wavelength") do rng
    name, Eg, direct = pick(rng, LED_MATERIALS)
    λ = uconvert(u"nm", HC / Eg)
    (statement = """Is $(name) (\$E_g\$ = $(fmt(Eg))) a direct or indirect bandgap semiconductor (`:direct` or
     `:indirect`), and at what wavelength would band-to-band recombination emit? $(hc_note())""",
     answers = (gap = Choice(direct ? :direct : :indirect, [:direct, :indirect];
                             explain = Dict(:direct => "$name has an indirect gap: its conduction-band minimum and valence-band maximum are at different momenta, so recombination needs a phonon and rarely emits light.",
                                            :indirect => "$name has a direct gap: electrons and holes recombine without a change in momentum, which makes it an efficient light emitter.")),
                wavelength = Numeric(λ; rtol=0.02)),
     hints = ["Si, Ge, GaP and AlAs are indirect; GaAs, InP, GaN and GaAsP (low P content) are direct.", "λ = hc/\$E_g\$."],
     solution = """$(name) is $(direct ? "direct" : "indirect"). A photon carrying the bandgap energy has λ = hc/\$E_g\$ = $(fmt(λ))$(direct ? "." : ", though in an indirect material few recombinations emit it.")""",
     comment = "Silicon's indirect gap is why LEDs and lasers are made from III-V compounds while detectors can be silicon.")
end

register!(:pin_capacitance, :photonics, "PIN photodiode capacitance") do rng
    W = pick(rng, [5, 10, 20, 50, 100]) * u"μm"
    side = pick(rng, [0.5, 1.0, 2.0]) * u"mm"
    A = uconvert(u"cm^2", side^2)
    C = uconvert(u"pF", permittivity(Si) * A / W)
    (statement = """A silicon PIN photodiode has a $(fmt(side)) × $(fmt(side)) active area and an intrinsic
     layer $(fmt(W)) thick, fully depleted. Estimate its junction capacitance. What happens to the capacitance if the
     intrinsic layer is made thicker (`:increases` or `:decreases`)? \$ε_{Si}\$ = 11.7 ε₀, ε₀ = $(fmt(ε0)).""",
     answers = (C = Numeric(C; rtol=0.03), trend = Choice(:decreases, [:increases, :decreases];
                explain = Dict(:increases => "C = εA/W: a wider depletion region is a wider capacitor gap."))),
     hints = ["The depletion region spans the intrinsic layer, so it acts like a parallel-plate capacitor.", "C = ε A / W."],
     solution = """C = εA/W = 11.7 × $(fmt(ε0)) × $(fmt(A)) / $(fmt(W)) = $(fmt(C)). A thicker intrinsic layer lowers it.""",
     comment = """A wide intrinsic layer makes the depletion region (where absorbed photons are collected) large
     and the capacitance small, so the detector is both sensitive and fast.""")
end
