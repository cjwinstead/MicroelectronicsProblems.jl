# ───────────────────────── memristors ─────────────────────────
# Textbook chapter 4: constitutive relations, the ideal memristor's state, flux and lobe
# narrowing, reading a resistive memory cell, and what the theory does and doesn't claim.

topic!(:memristors, "Memristors")

const MEMRISTOR_CLAIMS = [
    (:correct, "An ideal memristor's current is zero whenever its voltage is zero.", "v = M(q)·i, so v = 0 means i = 0."),
    (:incorrect, "An ideal memristor stores energy, like a capacitor or an inductor.", "It only dissipates energy. What it stores is information: the value of its resistance."),
    (:incorrect, "A pinched hysteresis loop proves that a device is an *ideal* memristor.", "Any memristive system can show one. The ideal memristor is a special case."),
    (:correct, "At very high frequency, a memristor's hysteresis loop shrinks toward a single line, like a resistor.", "The charge and flux change very little in each period, so the resistance hardly moves."),
    (:incorrect, "The \"flux\" of a memristor must be a magnetic flux inside the device.", "In lumped circuit theory, φ is defined as the time integral of the voltage. No magnetic field is required."),
    (:correct, "In a memristive system, the state variable may be something other than charge, such as a temperature or the length of a filament.", "That is what separates the general memristive system from the ideal memristor."),
    (:incorrect, "Circuit theory proves that a physical device with a memristor's constitutive relation must exist.", "The theory shows what such a device would do. Whether one exists is a question for experiments."),
    (:correct, "For a resistor, the plot of current against voltage under a sine drive is a straight line; for a capacitor it is an ellipse.", "The capacitor's current leads its voltage by 90°."),
]
register!(:memristor_concepts, :memristors, "Circuit elements and what memristor theory says") do rng
    el = pick(rng, [(:resistor, "v", "i"), (:capacitor, "q", "v"), (:inductor, "φ", "i"), (:memristor, "φ", "q")])
    i = rand(rng, 1:length(MEMRISTOR_CLAIMS)); j = pick(rng, [x for x in eachindex(MEMRISTOR_CLAIMS) if x != i]); k = pick(rng, [x for x in eachindex(MEMRISTOR_CLAIMS) if x != i && x != j])
    c = MEMRISTOR_CLAIMS[[i, j, k]]; ch(x) = Choice(x[1], [:correct, :incorrect]; explain=Dict((x[1] == :correct ? :incorrect : :correct) => x[3]))
    (statement = """Which circuit element is defined by a relation between $(el[2]) and $(el[3]) (`:resistor`, `:capacitor`, `:inductor` or `:memristor`)? Then say whether each statement is `:correct` or `:incorrect`.

     **A.** $(c[1][2])

     **B.** $(c[2][2])

     **C.** $(c[3][2])""",
     answers = (element = Choice(el[1], [:resistor, :capacitor, :inductor, :memristor]), A = ch(c[1]), B = ch(c[2]), C = ch(c[3])),
     hints = ["Charge is the time integral of current and flux linkage is the time integral of voltage. Four quantities can be paired in six ways: two are these definitions, and four are elements.", "For the statements, start from v = M·i, where M depends on the history of the device."],
     solution = """The element is the $(el[1]). A is $(c[1][1]): $(c[1][3]) B is $(c[2][1]): $(c[2][3]) C is $(c[3][1]): $(c[3][3])""",
     comment = "Keep the axioms, the ideal element and the physical devices apart, and most memristor arguments answer themselves.")
end

register!(:memristor_state, :memristors, "Resistance state of an ideal memristor") do rng
    Ron = pick(rng, [100, 200, 500, 1000]) * u"Ω"; Roff = pick(rng, [10, 16, 20, 50, 100]) * u"kΩ"; Q0 = pick(rng, [10, 20, 50, 100, 200]) * u"nC"
    frac = pick(rng, [0.2, 0.25, 0.3, 0.4, 0.5, 0.6, 0.75]); I = pick(rng, [1, 2, 5, 10, 20]) * u"μA"; T = uconvert(u"ms", frac * Q0 / I)
    M = uconvert(u"kΩ", Roff - (Roff - Ron) * frac); vend = uconvert(u"mV", I * M); Tset = uconvert(u"ms", Q0 / I)
    dφ = uconvert(u"mV*s", (Roff * frac - (Roff - Ron) * frac^2 / 2) * Q0)
    (statement = """An ideal memristor has the memristance M(q) = \$R_{off}\$ − (\$R_{off}\$ − \$R_{on}\$) q/\$Q_0\$ for 0 ≤ q ≤ \$Q_0\$, with \$R_{on}\$ = $(fmt(Ron)), \$R_{off}\$ = $(fmt(Roff)) and \$Q_0\$ = $(fmt(ustrip(Q0))) nC. It starts at q = 0. A constant current of $(fmt(I)) flows for $(fmt(T)). Find
     its memristance at the end, the voltage across it at the end of the pulse, and the change in flux linkage Δφ = ∫v dt over the pulse (in V·s). Then the current is removed. An hour later, is its resistance `:higher`, `:lower` or the `:same`?""",
     answers = (M = Numeric(M; rtol=0.02, errors=[uconvert(u"kΩ", Roff * (1 - frac)) => "the resistance falls toward \$R_{on}\$, not toward zero."]), v = Numeric(vend; rtol=0.02),
                dphi = Numeric(dφ; rtol=0.03, errors=[uconvert(u"mV*s", vend * T) => "the voltage changes during the pulse as M falls: integrate it, or use dφ = M(q) dq.", uconvert(u"mV*s", I * Roff * T) => "M falls during the pulse: integrate."]),
                later = Choice(:same, [:higher, :lower, :same]; explain=Dict(:higher => "with no current, the charge doesn't change, and neither does M.", :lower => "with no current, the charge doesn't change, and neither does M."))),
     hints = ["The charge is q = I·t.", "v = M(q)·i.", "Δφ = ∫M(q)dq. Since M is linear in q, that is the average of the first and last M, times q."],
     solution = """q = $(fmt(I)) × $(fmt(T)) = $(fmtnum(frac)) \$Q_0\$, so M = $(fmt(M)) and v = $(fmt(vend)). M is linear in q, so Δφ = ½(\$R_{off}\$ + M)q = $(fmtnum(ustrip(dφ))) mV·s. With no current the state doesn't change.""",
     comment = "The device *remembers* the charge that has passed through it. Reversing the current would bring the resistance back up.")
end

register!(:memristor_flux, :memristors, "Flux swing and lobe narrowing") do rng
    VA = pick(rng, [0.5, 1, 2, 3, 5]) * u"V"; f = pick(rng, [1, 2, 5, 10, 20, 50]) * u"kHz"; G0 = pick(rng, [50, 100, 200, 500]) * u"μS"; frac = pick(rng, [0.2, 0.3, 0.4, 0.5, 0.6]); m = pick(rng, [4, 5, 10, 20, 50])
    dφ = uconvert(u"μV*s", VA / (π * f)); κ = frac * G0 / dφ; κ = round(typeof(1.0u"μS/(mV*s)"), uconvert(u"μS/(mV*s)", κ); sigdigits=2); dG = uconvert(u"μS", κ * dφ); G1 = G0 + dG; dG2 = uconvert(u"μS", dG / m)
    (statement = """A flux-controlled memristor has the conductance W(φ) = \$W_0\$ + κφ, with \$W_0\$ = $(fmt(G0)) and κ = $(fmtnum(ustrip(κ))) μS per mV·s. It is driven by v(t) = $(fmt(VA)) × sin(2πft) at f = $(fmt(f)), starting at φ = 0. Find the largest value that the flux φ = ∫v dt reaches (in V·s), and
     the largest conductance. If the frequency is raised by a factor of $(m) with the same amplitude, by how much does the conductance vary in each period?""",
     answers = (phi = Numeric(dφ; rtol=0.02, errors=[dφ / 2 => "that's the amplitude \$V_A\$/(2πf). Starting from φ = 0, the flux rises from 0 to *twice* that during the positive half cycle."]),
                Wmax = Numeric(G1; rtol=0.02), dW = Numeric(dG2; rtol=0.03, errors=[dG => "that's at the original frequency.", dG * m => "at a higher frequency each half cycle is shorter, so the flux changes *less*."])),
     hints = ["Integrate over the positive half cycle: φ rises until t = 1/(2f).", "φ(t) = (\$V_A\$/2πf)(1 − cos 2πft), which peaks at \$V_A\$/(πf).", "The flux swing is proportional to 1/f."],
     solution = """φ(t) = (\$V_A\$/2πf)(1 − cos 2πft) peaks at \$V_A\$/(πf) = $(fmtnum(ustrip(dφ))) μV·s, so W reaches $(fmt(G0)) + $(fmt(dG)) = $(fmt(G1)). At $(m) times the frequency the swing is $(m) times smaller: $(fmt(dG2)).""",
     comment = "This is lobe narrowing: at high frequency the resistance barely moves, the loop closes up, and the memristor looks like an ordinary resistor.")
end

const RRAM_ART = """
   vread---RS---*---vs
                |
                RM
                |
               gnd
"""
register!(:rram_read, :memristors, "Reading a resistive memory cell") do rng
    Ron = pick(rng, [1, 2, 5]) * u"kΩ"; k = pick(rng, [20, 50, 100, 200]); Roff = k * Ron; Rs = pick(rng, [2, 5, 10]) * Ron
    Vt = pick(rng, [0.5, 0.6, 0.7, 0.8]); safe = rand(rng, Bool); h = ustrip(NoUnits, Roff / (Roff + Rs)); l = ustrip(NoUnits, Ron / (Ron + Rs))
    VR = round((safe ? pick(rng, [0.4, 0.5, 0.7]) : pick(rng, [1.3, 1.5, 1.8])) * Vt / h; digits=2); von = uconvert(u"mV", V(VR * l)); voff = uconvert(u"mV", V(VR * h)); best = uconvert(u"kΩ", sqrt(Ron * Roff))
    safe2 = VR * h < Vt
    (statement = """A resistive RAM cell is read by applying \$V_{READ}\$ = $(VR) V through a series resistor \$R_S\$ = $(fmt(Rs)) and sampling the voltage \$v_s\$ across the memristor, whose resistance is \$R_{on}\$ = $(fmt(Ron)) or \$R_{off}\$ = $(fmt(Roff)). (Ignore the select diode.) Find \$v_s\$ for each state. The state is disturbed if
     the memristor voltage exceeds a threshold of $(Vt) V. Is this read `:destructive` or `:nondestructive`? Finally, which \$R_S\$ gives the largest difference between the two values of \$v_s\$?""",
     answers = (von = Numeric(von; rtol=0.02), voff = Numeric(voff; rtol=0.01), readout = Choice(safe2 ? :nondestructive : :destructive, [:destructive, :nondestructive]),
                RSbest = Numeric(best; rtol=0.03, errors=[uconvert(u"kΩ", (Ron + Roff) / 2) => "it's not the arithmetic mean: maximize \$R_{off}\$/(\$R_{off}\$ + \$R_S\$) − \$R_{on}\$/(\$R_{on}\$ + \$R_S\$)."])),
     hints = ["Each state is a voltage divider.", "The worst case for disturbing the cell is the state with the larger memristor voltage.", "Differentiate the difference with respect to \$R_S\$, or try values in Julia. The optimum is a familiar kind of mean of \$R_{on}\$ and \$R_{off}\$."],
     solution = """\$v_s\$ = $(fmt(von)) when on and $(fmt(voff)) when off. The larger one is $(safe2 ? "below" : "above") the $(Vt) V threshold, so the read is $(safe2 ? "non-destructive" : "destructive"). The difference is largest for \$R_S\$ = √(\$R_{on}R_{off}\$) = $(fmt(best)).""",
     figure = showfig(RRAM_ART, Dict("RS" => Rs, "RM" => "")),
     comment = "A high \$v_s\$ means high resistance. The threshold effect is what makes repeated reads possible without rewriting the cell.")
end
