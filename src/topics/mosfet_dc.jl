# ───────────────────────── DC analysis of MOSFET circuits ─────────────────────────
# Square-law (level-1) model, I_D = ½ K_n (V_GS − V_th)² (1 + λ V_DS) in saturation, with
# the course's K_n, V_th and λ. Ported problems: saturationcurrent.yaml,
# channellengthmodulation.yaml, diodeconnected*.yaml, rtlinverter*.yaml.
#
# Circuit problems carry a SchematicSVG drawing, and their netlists come from the same
# drawing with a level-1 model card that matches the hand analysis exactly, so students can
# check their answers by simulation.

topic!(:mosfet_dc, "DC analysis of MOSFET circuits")

mos_note(; lambda=false) = "Use \$K_n\$ = $(fmt(KN)), \$V_{th}\$ = $(fmt(VTH))" *
    (lambda ? ", λ = $(fmt(LAMBDA))." : ", and ignore channel-length modulation (λ = 0).")

const RVALUES = [1.0, 1.2, 1.5, 1.8, 2.2, 2.7, 3.3, 3.9, 4.7, 5.6, 6.8, 8.2]
resistor(rng, lo, hi) = pick(rng, filter(r -> lo <= r <= hi, [m * 10.0^k for k in 2:6 for m in RVALUES])) * u"Ω"

"Positive root of a v² + b v + c = 0, and the other root."
function roots(a, b, c)
    d = sqrt(b^2 - 4a * c)
    ((-b + d) / (2a), (-b - d) / (2a))
end

"""
The SPICE netlist of an ASCII drawing, with a level-1 NMOS model `nmos1` (W = L, so
\$K_n\$ = KP) and the supply `vdd`.
"""
function mos_netlist(art, elements; VDD=nothing, kn=KN, vth=VTH, lambda=0.0u"V^-1", model="nmos1")
    s = ascii_schematic(art)
    sup = VDD === nothing ? Dict{String,Any}() : Dict{String,Any}("vdd" => VDD)
    n = with_logger(NullLogger()) do
        spice_netlist(s; title="problem circuit", elements, supplies=sup)
    end
    card = ".model $model nmos level=1 vto=$(ustrip(u"V", vth)) kp=$(float(ustrip(u"A/V^2", kn))) lambda=$(ustrip(u"V^-1", lambda))"
    replace(n, r"^\.end"m => card * "\n.end")
end
const NMOS1 = (model="nmos1", W=10e-6, L=10e-6)
# Labels: quantities become plain SI numbers, which SchematicSVG prints as "680 kΩ".
label(x) = x isa Quantity ? ustrip(upreferred(x)) : x
showfig(art, labels) = with_logger(() -> ascii_schematic(art; elements=Dict(k => label(v) for (k, v) in labels)), NullLogger())
simulate_hint(nodes) = "Check by simulation: `load_netlist(netlist(p)); simulate(:op)`, then " *
                       join(("`node\"$n\"`" for n in nodes), ", ") * "."

register!(:saturation_current, :mosfet_dc, "MOS saturation current") do rng
    VGS = VTH + 0.05u"V" * rand(rng, 1:10)
    VDS = VGS - VTH + 0.5u"V" * rand(rng, 1:5)
    ID = uconvert(u"μA", 0.5KN * (VGS - VTH)^2 * (1 + LAMBDA * VDS))
    (statement = """An NMOS transistor is biased at \$V_{GS}\$ = $(fmt(VGS)) and \$V_{DS}\$ = $(fmt(VDS)).
     Find its drain current. $(mos_note(lambda=true))""",
     answers = (ID = Numeric(ID; rtol=0.03, errors=[ID / (1 + LAMBDA * VDS) => "include channel-length modulation: multiply by (1 + λ\$V_{DS}\$)."]),),
     hints = ["Check the region: is \$V_{DS}\$ ≥ \$V_{GS}\$ − \$V_{th}\$?",
              "In saturation, \$I_D\$ = ½\$K_n\$(\$V_{GS}\$ − \$V_{th}\$)²(1 + λ\$V_{DS}\$)."],
     solution = """\$V_{ov}\$ = \$V_{GS}\$ − \$V_{th}\$ = $(fmt(VGS - VTH)) < \$V_{DS}\$, so the device is saturated:
     \$I_D\$ = ½\$K_n\$ \$V_{ov}\$² (1 + λ\$V_{DS}\$) = $(fmt(ID)).""",
     comment = "In saturation the current depends on \$V_{GS}\$ quadratically, and on \$V_{DS}\$ only through λ.")
end

register!(:channel_length_modulation, :mosfet_dc, "Channel-length modulation") do rng
    VG = VTH + 0.05u"V" * rand(rng, 1:20)
    VD = VG - VTH + rand(rng, 1:3) * u"V"
    ID = uconvert(u"μA", 0.5KN * (VG - VTH)^2 * (1 + LAMBDA * VD))
    ID2 = uconvert(u"μA", ID * (1 + LAMBDA * (VD + 1u"V")) / (1 + LAMBDA * VD))
    (statement = """An NMOS transistor with its source grounded is biased at \$V_G\$ = $(fmt(VG)),
     \$V_D\$ = $(fmt(VD)), where it carries \$I_D\$ = $(fmt(ID)). If the drain voltage rises by
     1 V, what is the new drain current? $(mos_note(lambda=true))""",
     answers = (ID2 = Numeric(ID2; rtol=0.01, errors=[ID * (1 + LAMBDA * 1u"V") => "the factor is (1 + λ\$V_{DS}\$), not (1 + λΔV): take the ratio of the two."]),),
     hints = ["Only the (1 + λ\$V_{DS}\$) factor changes.",
              "\$I_{D2}\$ = \$I_D\$ (1 + λ(\$V_D\$ + 1 V))/(1 + λ\$V_D\$)."],
     solution = "\$I_{D2}\$ = \$I_D\$ (1 + λ(\$V_D\$ + 1 V))/(1 + λ\$V_D\$) = $(fmt(ID2)).",
     comment = """The fractional change per volt is about λ: the output resistance is
     \$r_o\$ ≈ 1/(λ\$I_D\$).""")
end

register!(:mos_region, :mosfet_dc, "Operating region") do rng
    region = pick(rng, [:cutoff, :triode, :saturation, :saturation])
    VGS, VDS = if region == :cutoff
        (VTH - 0.05u"V" * rand(rng, 1:6), 0.5u"V" * rand(rng, 1:8))
    else
        v = VTH + 0.1u"V" * rand(rng, 2:15)
        vov = v - VTH
        vds = region == :triode ? round(u"V", vov * pick(rng, [0.2, 0.4, 0.6, 0.8]); digits=2) :
                                  round(u"V", vov + 0.25u"V" * rand(rng, 1:8); digits=2)
        (v, vds)
    end
    vov = VGS - VTH
    ID = region == :cutoff ? 0.0u"μA" :
         region == :triode ? uconvert(u"μA", KN * (vov * VDS - VDS^2 / 2)) :
                             uconvert(u"μA", 0.5KN * vov^2)
    wrong = region == :triode ? uconvert(u"μA", 0.5KN * vov^2) : region == :saturation && VDS > 0u"V" ?
            uconvert(u"μA", KN * (vov * VDS - VDS^2 / 2)) : 1u"A"
    (statement = """An NMOS transistor has \$V_{GS}\$ = $(fmt(VGS)) and \$V_{DS}\$ = $(fmt(VDS)). In which
     region does it operate (`:cutoff`, `:triode` or `:saturation`), and what is its drain
     current? $(mos_note())""",
     answers = (region = Choice(region, [:cutoff, :triode, :saturation];
                                explain=Dict(:cutoff => "\$V_{GS}\$ > \$V_{th}\$, so the channel is on.",
                                             :triode => "\$V_{DS}\$ ≥ \$V_{GS}\$ − \$V_{th}\$: the channel is pinched off at the drain.",
                                             :saturation => "\$V_{DS}\$ < \$V_{GS}\$ − \$V_{th}\$: the channel reaches the drain (triode).")),
                ID = Numeric(ID; rtol=0.03, atol=0.01u"μA", errors=[wrong => "that formula belongs to the other region."])),
     hints = ["Cutoff if \$V_{GS}\$ < \$V_{th}\$. Otherwise compare \$V_{DS}\$ with \$V_{ov}\$ = \$V_{GS}\$ − \$V_{th}\$.",
              "Triode: \$I_D\$ = \$K_n\$(\$V_{ov}\$ \$V_{DS}\$ − \$V_{DS}\$²/2). Saturation: \$I_D\$ = ½\$K_n\$ \$V_{ov}\$²."],
     solution = region == :cutoff ? "\$V_{GS}\$ < \$V_{th}\$: cutoff, \$I_D\$ = 0." :
         "\$V_{ov}\$ = $(fmt(vov)); \$V_{DS}\$ $(region == :triode ? "<" : "≥") \$V_{ov}\$, so **$region**, and \$I_D\$ = $(fmt(ID)).",
     comment = "Always check the region before choosing an equation.")
end

const RD_ART = """
          vdd
           |
           RD
           |
           *--@d
           |
   +-----|N1
   |       |
   VG     gnd
   |
  gnd
"""

register!(:rd_bias, :mosfet_dc, "Common-source bias point") do rng
    local VDD, VG, RD, ID, VD, region
    for _ in 1:1000
        VDD = pick(rng, [3.3, 5.0, 9.0, 12.0]) * u"V"
        VG = VTH + 0.1u"V" * rand(rng, 2:15)
        RD = resistor(rng, 1e3, 47e3)
        vov = VG - VTH
        ID = uconvert(u"μA", 0.5KN * vov^2); VD = VDD - ID * RD
        region = :saturation
        if VD < vov
            # triode: K_n(vov VD − VD²/2) = (VDD − VD)/RD  →  quadratic in VD
            a = -KN * RD / 2; b = KN * RD * vov + 1; c = -VDD
            VD = uconvert(u"V", maximum(filter(v -> 0u"V" < v < vov, collect(roots(a, b, c))); init=-1u"V"))
            VD < 0u"V" && continue
            ID = uconvert(u"μA", (VDD - VD) / RD); region = :triode
        end
        0.15u"V" < abs(VD - vov) && VD > 0.1u"V" && break
    end
    net = mos_netlist(RD_ART, Dict("RD" => RD, "VG" => VG, "N1" => NMOS1); VDD)
    (statement = """In the circuit below, \$V_{DD}\$ = $(fmt(VDD)), \$V_G\$ = $(fmt(VG)) and
     \$R_D\$ = $(fmt(RD)). Find \$I_D\$, \$V_D\$, and the operating region. $(mos_note())""",
     answers = (ID = Numeric(ID; rtol=0.03), VD = Numeric(uconvert(u"V", VD); rtol=0.03, atol=0.02u"V"),
                region = Choice(region, [:cutoff, :triode, :saturation])),
     hints = ["Assume saturation: \$I_D\$ = ½\$K_n\$(\$V_G\$ − \$V_{th}\$)², then \$V_D\$ = \$V_{DD}\$ − \$I_D\$ \$R_D\$.",
              "Check the assumption: saturation needs \$V_D\$ ≥ \$V_G\$ − \$V_{th}\$. If it fails, redo the analysis with the triode equation.",
              simulate_hint(["d"])],
     solution = region == :saturation ?
         "Saturation: \$I_D\$ = ½\$K_n\$ \$V_{ov}\$² = $(fmt(ID)); \$V_D\$ = \$V_{DD}\$ − \$I_D\$ \$R_D\$ = $(fmt(VD)) ≥ \$V_{ov}\$ = $(fmt(VG - VTH)), so the assumption holds." :
         "Assuming saturation gives \$V_D\$ < \$V_{ov}\$, a contradiction, so the device is in **triode**. Solving \$K_n\$(\$V_{ov}\$ \$V_D\$ − \$V_D\$²/2) = (\$V_{DD}\$ − \$V_D\$)/\$R_D\$ gives \$V_D\$ = $(fmt(VD)) and \$I_D\$ = $(fmt(ID)).",
     figure = showfig(RD_ART, Dict("RD" => RD, "VG" => VG, "N1" => "")),
     netlist = net,
     comment = "Assume a region, solve, then check the assumption: the standard method for every MOSFET bias problem.")
end

const DIODE_ART = """
       vdd
        |
        R1
        |
   +----*--@d
   |    |
   +--|N1
        |
       gnd
"""

function diode_point(VDD, R)
    v = first(roots(0.5KN * R, 1.0, -(VDD - VTH)))
    ID = uconvert(u"μA", 0.5KN * v^2)
    (; v = uconvert(u"V", v), ID, VD = uconvert(u"V", VTH + v))
end

register!(:diode_connected, :mosfet_dc, "Diode-connected NMOS") do rng
    VDD = rand(rng, 5:12) * u"V"
    R = 1e3 * rand(rng, 1:20) * u"Ω"
    d = diode_point(VDD, R)
    wrong = uconvert(u"μA", 0.5KN * last(roots(0.5KN * R, 1.0, -(VDD - VTH)))^2)
    (statement = """A diode-connected NMOS (gate shorted to drain) is fed from \$V_{DD}\$ = $(fmt(VDD))
     through R = $(fmt(R)). Find the bias current \$I_D\$ and the drain voltage \$V_D\$. $(mos_note())""",
     answers = (ID = Numeric(d.ID; rtol=0.03, errors=[wrong => "that comes from the quadratic's other root, which gives \$V_{GS}\$ < \$V_{th}\$; discard it."]),
                VD = Numeric(d.VD; rtol=0.03)),
     hints = ["With \$V_{GS}\$ = \$V_{DS}\$ the device is always saturated (\$V_{DS}\$ > \$V_{GS}\$ − \$V_{th}\$).",
              "KVL: \$V_{DD}\$ − \$I_D\$ R = \$V_{th}\$ + √(2\$I_D\$/\$K_n\$). Solve for \$V_{ov}\$ first: ½\$K_n\$ R \$V_{ov}\$² + \$V_{ov}\$ − (\$V_{DD}\$ − \$V_{th}\$) = 0.",
              simulate_hint(["d"])],
     solution = """½\$K_n\$ R \$V_{ov}\$² + \$V_{ov}\$ − (\$V_{DD}\$ − \$V_{th}\$) = 0 gives \$V_{ov}\$ = $(fmt(d.v)) (the
     positive root), so \$I_D\$ = ½\$K_n\$ \$V_{ov}\$² = $(fmt(d.ID)) and \$V_D\$ = \$V_{th}\$ + \$V_{ov}\$ = $(fmt(d.VD)).""",
     figure = showfig(DIODE_ART, Dict("R1" => R)),
     netlist = mos_netlist(DIODE_ART, Dict("R1" => R, "N1" => NMOS1); VDD),
     comment = """A diode-connected transistor is always in saturation, which makes it the
     reference device of a current mirror.""")
end

register!(:diode_connected_design, :mosfet_dc, "Diode-connected NMOS: design R") do rng
    VDD = rand(rng, 5:12) * u"V"
    ID = 100u"μA" * rand(rng, 1:50)
    VD = VTH + sqrt(2ID / KN)
    R = uconvert(u"kΩ", (VDD - VD) / ID)
    (statement = """A diode-connected NMOS is fed from \$V_{DD}\$ = $(fmt(VDD)) through a resistor R.
     What R gives a bias current of $(fmt(ID))? $(mos_note())""",
     answers = (R = Numeric(R; rtol=0.03, errors=[uconvert(u"kΩ", VDD / ID) => "the transistor drops \$V_{GS}\$ = \$V_{th}\$ + \$V_{ov}\$; subtract it from \$V_{DD}\$."]),),
     hints = ["\$V_{GS}\$ = \$V_{th}\$ + √(2\$I_D\$/\$K_n\$).", "R = (\$V_{DD}\$ − \$V_{GS}\$)/\$I_D\$."],
     solution = "\$V_{GS}\$ = \$V_{th}\$ + √(2\$I_D\$/\$K_n\$) = $(fmt(uconvert(u"V", VD))); R = (\$V_{DD}\$ − \$V_{GS}\$)/\$I_D\$ = $(fmt(R)).",
     figure = showfig(DIODE_ART, Dict("R1" => "?")),
     comment = "Designing a bias is the analysis run backward: start from the current you want.")
end

register!(:rtl_edge, :mosfet_dc, "RTL inverter at the edge of saturation") do rng
    VDD = (3 + rand(rng, 0:7)) * u"V"
    R = 1e3 * (1 + rand(rng, 0:20)) * u"Ω"
    v = uconvert(u"V", first(roots(0.5KN * R, 1.0, -VDD)))
    ID = uconvert(u"μA", 0.5KN * v^2)
    (statement = """An NMOS inverter has \$R_D\$ = $(fmt(R)) from \$V_{DD}\$ = $(fmt(VDD)) to the drain.
     The gate voltage is chosen to put the transistor exactly at the boundary between
     saturation and triode. Find the drain current \$I_D\$, the overdrive voltage \$V_{ov}\$, the drain
     voltage \$V_D\$ and the gate voltage \$V_G\$. $(mos_note())""",
     answers = (ID = Numeric(ID; rtol=0.03), Vov = Numeric(v; rtol=0.03), VD = Numeric(v; rtol=0.03),
                VG = Numeric(uconvert(u"V", VTH + v); rtol=0.03, errors=[v => "that's \$V_{ov}\$; \$V_G\$ = \$V_{th}\$ + \$V_{ov}\$."])),
     hints = ["At the boundary, \$V_{DS}\$ = \$V_{GS}\$ − \$V_{th}\$ = \$V_{ov}\$.",
              "Then ½\$K_n\$ \$V_{ov}\$² = (\$V_{DD}\$ − \$V_{ov}\$)/\$R_D\$: a quadratic in \$V_{ov}\$."],
     solution = """With \$V_D\$ = \$V_{ov}\$: ½\$K_n\$ \$R_D\$ \$V_{ov}\$² + \$V_{ov}\$ − \$V_{DD}\$ = 0, so \$V_{ov}\$ = \$V_D\$ = $(fmt(v)),
     \$I_D\$ = $(fmt(ID)), \$V_G\$ = \$V_{th}\$ + \$V_{ov}\$ = $(fmt(uconvert(u"V", VTH + v))).""",
     figure = showfig(RD_ART, Dict("RD" => R, "VG" => "?")),
     comment = """At the edge of saturation the inverter is at its largest output swing as an
     amplifier: any more gate voltage and it enters triode.""")
end

register!(:rtl_edge_design, :mosfet_dc, "RTL inverter at the edge: design R") do rng
    VDD = rand(rng, 10:15) * u"V"
    ID = 100u"μA" * rand(rng, 1:10)
    v = sqrt(2ID / KN)
    R = uconvert(u"kΩ", (VDD - v) / ID)
    (statement = """An NMOS inverter is fed from \$V_{DD}\$ = $(fmt(VDD)) through \$R_D\$. Choose \$R_D\$ so
     the transistor carries $(fmt(ID)) when it is exactly at the boundary between saturation
     and triode. $(mos_note())""",
     answers = (R = Numeric(R; rtol=0.03, errors=[uconvert(u"kΩ", VDD / ID) => "the drain sits at \$V_{ov}\$, not at 0 V."]),),
     hints = ["\$V_{ov}\$ = √(2\$I_D\$/\$K_n\$), and at the boundary \$V_D\$ = \$V_{ov}\$.", "\$R_D\$ = (\$V_{DD}\$ − \$V_{ov}\$)/\$I_D\$."],
     solution = "\$V_{ov}\$ = √(2\$I_D\$/\$K_n\$) = $(fmt(uconvert(u"V", v))); \$R_D\$ = (\$V_{DD}\$ − \$V_{ov}\$)/\$I_D\$ = $(fmt(R)).",
     figure = showfig(RD_ART, Dict("RD" => "?", "VG" => "")))
end

const DEGEN_ART = """
          vdd           vdd
           |             |
           R1            RD
           |             |
           |             *--@d
           |             |
           *--@g-------|N1
           |             |
           R2            *--@s
           |             |
          gnd            RS
                         |
                        gnd
"""

register!(:source_degeneration, :mosfet_dc, "Bias with source degeneration") do rng
    local VDD, R1, R2, RS, RD, VG, v, ID
    for _ in 1:2000
        VDD = pick(rng, [5.0, 9.0, 12.0]) * u"V"
        R1 = resistor(rng, 10e3, 1e6); R2 = resistor(rng, 10e3, 1e6)
        RS = resistor(rng, 470, 10e3); RD = resistor(rng, 1e3, 22e3)
        VG = VDD * R2 / (R1 + R2)
        VG > VTH + 0.2u"V" || continue
        v = first(roots(0.5KN * RS, 1.0, -(VG - VTH)))
        ID = 0.5KN * v^2
        VS, VD = ID * RS, VDD - ID * RD
        VD - VS > v + 0.3u"V" && VD < VDD - 0.3u"V" && break
    end
    v = uconvert(u"V", v); ID = uconvert(u"μA", ID)
    VS = uconvert(u"V", ID * RS); VD = uconvert(u"V", VDD - ID * RD)
    wrong = uconvert(u"μA", 0.5KN * last(roots(0.5KN * RS, 1.0, -(VG - VTH)))^2)
    (statement = """In the circuit below, \$V_{DD}\$ = $(fmt(VDD)), R₁ = $(fmt(R1)), R₂ = $(fmt(R2)),
     \$R_D\$ = $(fmt(RD)) and \$R_S\$ = $(fmt(RS)). Find \$I_D\$, the source voltage \$V_S\$ and the drain
     voltage \$V_D\$. $(mos_note())""",
     answers = (ID = Numeric(ID; rtol=0.03, errors=[wrong => "that's the quadratic's other root, which gives \$V_{GS}\$ < \$V_{th}\$; discard it.",
                                                     uconvert(u"μA", 0.5KN * (VG - VTH)^2) => "\$R_S\$ raises the source: \$V_{GS}\$ = \$V_G\$ − \$I_D\$ \$R_S\$, not \$V_G\$."]),
                VS = Numeric(VS; rtol=0.03), VD = Numeric(VD; rtol=0.03)),
     hints = ["The gate draws no current, so \$V_G\$ = \$V_{DD}\$ R₂/(R₁ + R₂).",
              "Assume saturation: \$I_D\$ = ½\$K_n\$(\$V_G\$ − \$I_D\$ \$R_S\$ − \$V_{th}\$)². Solve the quadratic for \$V_{ov}\$ = \$V_{GS}\$ − \$V_{th}\$: ½\$K_n\$ \$R_S\$ \$V_{ov}\$² + \$V_{ov}\$ − (\$V_G\$ − \$V_{th}\$) = 0.",
              "Keep the root with \$V_{ov}\$ > 0, then check \$V_{DS}\$ ≥ \$V_{ov}\$.",
              simulate_hint(["g", "s", "d"])],
     solution = """\$V_G\$ = $(fmt(uconvert(u"V", VG))). ½\$K_n\$ \$R_S\$ \$V_{ov}\$² + \$V_{ov}\$ − (\$V_G\$ − \$V_{th}\$) = 0 gives
     \$V_{ov}\$ = $(fmt(v)), so \$I_D\$ = $(fmt(ID)), \$V_S\$ = \$I_D\$ \$R_S\$ = $(fmt(VS)), \$V_D\$ = \$V_{DD}\$ − \$I_D\$ \$R_D\$ =
     $(fmt(VD)). \$V_{DS}\$ = $(fmt(VD - VS)) > \$V_{ov}\$: saturated, as assumed.""",
     figure = showfig(DEGEN_ART, Dict("R1" => R1, "R2" => R2, "RD" => RD, "RS" => RS)),
     netlist = mos_netlist(DEGEN_ART, Dict("R1" => R1, "R2" => R2, "RD" => RD, "RS" => RS, "N1" => NMOS1); VDD),
     comment = """Source degeneration is negative feedback: if \$I_D\$ rises, \$V_S\$ rises and \$V_{GS}\$ falls,
     which makes the bias point much less sensitive to \$V_{th}\$ and \$K_n\$.""")
end

const MIRROR_ART = """
        vdd             vdd
         |               |
         R1              RD
         |               |
    +----*               *--@out
    |    |               |
    *--|N1     +-------|N2
    |    |     |         |
    |   gnd    |        gnd
    |          |
    +----------+
"""

register!(:current_mirror, :mosfet_dc, "NMOS current mirror") do rng
    local VDD, R1, RD, M, Iref, Iout, Vout, v
    for _ in 1:2000
        VDD = pick(rng, [5.0, 9.0, 12.0]) * u"V"
        R1 = resistor(rng, 2.2e3, 100e3); RD = resistor(rng, 1e3, 22e3)
        M = rand(rng, 1:4)
        v = first(roots(0.5KN * R1, 1.0, -(VDD - VTH)))
        Iref = 0.5KN * v^2; Iout = M * Iref; Vout = VDD - Iout * RD
        Vout > v + 0.3u"V" && break
    end
    Iref = uconvert(u"μA", Iref); Iout = uconvert(u"μA", Iout); Vout = uconvert(u"V", Vout)
    (statement = """In the mirror below, \$V_{DD}\$ = $(fmt(VDD)), R₁ = $(fmt(R1)) and \$R_D\$ = $(fmt(RD)).
     N₁ has \$K_n\$ = $(fmt(KN)); N₂ is $(M == 1 ? "identical" : "$M times as wide, so its K is $(M)\$K_n\$"). Find the reference current \$I_{ref}\$, the output
     current \$I_{out}\$ and the output voltage \$V_{out}\$. Use \$V_{th}\$ = $(fmt(VTH)) and λ = 0.""",
     answers = (Iref = Numeric(Iref; rtol=0.03), Iout = Numeric(Iout; rtol=0.03, errors=[Iref => "N₂ is $M times wider, so it carries $M times the current."]),
                Vout = Numeric(Vout; rtol=0.03)),
     hints = ["N₁ is diode connected: find \$I_{ref}\$ as in a diode-connected bias.",
              "N₂ has the same \$V_{GS}\$, so \$I_{out}\$ = (W₂/W₁) \$I_{ref}\$.",
              "Check that N₂ is saturated: \$V_{out}\$ ≥ \$V_{ov}\$.",
              simulate_hint(["out"])],
     solution = """N₁: ½\$K_n\$ R₁ \$V_{ov}\$² + \$V_{ov}\$ − (\$V_{DD}\$ − \$V_{th}\$) = 0 gives \$V_{ov}\$ = $(fmt(uconvert(u"V", v))) and
     \$I_{ref}\$ = $(fmt(Iref)). \$I_{out}\$ = $M \$I_{ref}\$ = $(fmt(Iout)); \$V_{out}\$ = \$V_{DD}\$ − \$I_{out}\$ \$R_D\$ = $(fmt(Vout)) > \$V_{ov}\$.""",
     figure = showfig(MIRROR_ART, Dict("R1" => R1, "RD" => RD, "N2" => M == 1 ? "" : "×$M")),
     netlist = mos_netlist(MIRROR_ART, Dict("R1" => R1, "RD" => RD, "N1" => NMOS1,
                                            "N2" => (model="nmos1", W=M * 10e-6, L=10e-6)); VDD),
     comment = """A mirror copies a current set by one resistor into any number of branches, scaled
     by width ratios. It works only while the output transistor stays saturated.""")
end

const EXTRACT_ART = """
            +-----+
            |     |
      +-@g-|N1    VDS
      |     |     |
     VGS   gnd   gnd
      |
     gnd
"""

register!(:extract_parameters, :mosfet_dc, "Extract \$V_{th}\$ and \$K_n\$ by simulation") do rng
    vth = round(u"V", (0.3 + 0.7rand(rng)) * u"V"; digits=2)
    kn = round(u"μA/V^2", (200 + 700rand(rng)) * u"μA/V^2"; digits=-1)
    VDS = 5.0u"V"
    net = mos_netlist(EXTRACT_ART, Dict("VGS" => 0, "VDS" => VDS, "N1" => (model="mystery", W=10e-6, L=10e-6));
                      kn, vth, model="mystery")
    (statement = """The transistor in `netlist(p)` has an unknown level-1 model. With \$V_{DS}\$ fixed
     at $(fmt(VDS)) (deep in saturation over the useful range), sweep \$V_{GS}\$ by simulation and
     extract its threshold voltage \$V_{th}\$ and its \$K_n\$ (in \$I_D\$ = ½\$K_n\$(\$V_{GS}\$ − \$V_{th}\$)²). Don't read
     the model card: measure.""",
     answers = (Vth = Numeric(vth; atol=0.03u"V", rtol=0.0), Kn = Numeric(uconvert(u"A/V^2", kn); rtol=0.05)),
     hints = ["""Sweep and read the current:
     `load_netlist(netlist(p)); simulate(:dc; device="VGS", start=0u"V", stop=3u"V", step=10u"mV")`,
     then `vgs = node"g"` and `id = -source_current("VDS")`.""",
              "In saturation √\$I_D\$ = √(\$K_n\$/2)·(\$V_{GS}\$ − \$V_{th}\$): a straight line in \$V_{GS}\$.",
              "Fit a line to √\$I_D\$ where the current is clearly on: the intercept with the \$V_{GS}\$ axis is \$V_{th}\$, and the slope s gives \$K_n\$ = 2s²."],
     solution = """√\$I_D\$ = √(\$K_n\$/2)(\$V_{GS}\$ − \$V_{th}\$) is linear in \$V_{GS}\$. A fit gives \$V_{th}\$ = $(fmt(vth)) and
     slope √(\$K_n\$/2), so \$K_n\$ = $(fmt(kn)).""",
     figure = showfig(EXTRACT_ART, Dict("VDS" => VDS, "VGS" => "swept")),
     netlist = net,
     comment = """The √\$I_D\$–\$V_{GS}\$ plot is the standard way to extract square-law parameters from
     measurements. On a real device it bends at high \$V_{GS}\$ (mobility degradation), so fit the
     straight middle part.""")
end
