# ───────────────────────── constants and material data ─────────────────────────
#
# Every problem states the constants it uses, so answers never depend on which textbook
# value a student remembers. They follow the course's homework conventions (nᵢ = 1.5 × 10¹⁰
# cm⁻³ for Si at room temperature); change them here to change every problem.

const q  = 1.602e-19u"C"
const kB = 8.617e-5u"eV/K"
const ε0 = 8.854e-14u"F/cm"

"""
    Material

Properties at 300 K: bandgap `Eg`, intrinsic concentration `ni`, relative permittivity
`εr`, effective densities of states `Nc`, `Nv`, and low-doping mobilities `μn`, `μp`.
"""
Base.@kwdef struct Material
    name::String
    Eg::typeof(1.0u"eV")
    ni::typeof(1.0u"cm^-3")
    εr::Float64
    Nc::typeof(1.0u"cm^-3")
    Nv::typeof(1.0u"cm^-3")
    μn::typeof(1.0u"cm^2/(V*s)")
    μp::typeof(1.0u"cm^2/(V*s)")
end

const Si = Material(name="Si", Eg=1.12u"eV", ni=1.5e10u"cm^-3", εr=11.7,
                    Nc=2.8e19u"cm^-3", Nv=1.04e19u"cm^-3", μn=1350.0u"cm^2/(V*s)", μp=480.0u"cm^2/(V*s)")
const Ge = Material(name="Ge", Eg=0.66u"eV", ni=2.0e13u"cm^-3", εr=16.0,
                    Nc=1.04e19u"cm^-3", Nv=6.0e18u"cm^-3", μn=3900.0u"cm^2/(V*s)", μp=1900.0u"cm^2/(V*s)")
const GaAs = Material(name="GaAs", Eg=1.42u"eV", ni=2.1e6u"cm^-3", εr=12.9,
                      Nc=4.7e17u"cm^-3", Nv=7.0e18u"cm^-3", μn=8500.0u"cm^2/(V*s)", μp=400.0u"cm^2/(V*s)")

permittivity(m::Material) = m.εr * ε0

"The material constants line that problems quote."
constants_note(m::Material=Si; T=300u"K") =
    "Use $(m.name) at T = $(round(Int, ustrip(u"K", T))) K: nᵢ = $(fmt(m.ni)), " *
    "\$ε_s\$ = $(m.εr) ε₀ (ε₀ = $(fmt(ε0))), \$U_T\$ = kT/q = $(fmt(UT)), q = $(fmt(q))."

"Thermal voltage kT/q at temperature `T`."
Vt(T) = uconvert(u"mV", ustrip(u"eV", kB * T) * u"V")

"The room-temperature thermal voltage the course uses, \$U_T\$ = kT/q ≈ 26 mV."
const UT = 26.0u"mV"

# MOSFET parameters the course's homework uses (level-1 / square-law model):
# I_D = ½ K_n (V_GS − V_th)² (1 + λ V_DS) in saturation.
const KN = 590e-6u"A/V^2"
const VTH = 0.43u"V"
const LAMBDA = 0.06u"V^-1"
