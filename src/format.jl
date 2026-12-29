# ───────────────────────── formatting numbers and quantities ─────────────────────────

const SUPERSCRIPT = Dict(zip("0123456789-+", "⁰¹²³⁴⁵⁶⁷⁸⁹⁻⁺"))
sup(n) = map(c -> SUPERSCRIPT[c], string(n))

"Format a plain number with `sig` significant figures (no exponent for 0.001 ≤ |x| < 10⁴)."
function fmtnum(x::Real, sig::Integer=3)
    x == 0 && return "0"
    e = floor(Int, log10(abs(x)))
    if -3 <= e <= 3
        d = max(sig - 1 - e, 0)
        s = string(round(x; digits=d))
        d == 0 && (s = string(round(Int, x)))
        return s
    end
    m = round(x / 10.0^e; sigdigits=sig)
    if abs(m) >= 10
        m /= 10; e += 1
    end
    "$(m) × 10$(sup(e))"
end

# Units shown with SI prefixes, and the prefixed units to choose from (largest first).
const PREFIXED = Dict(
    u"V" => [u"kV", u"V", u"mV", u"μV"],
    u"A" => [u"A", u"mA", u"μA", u"nA", u"pA", u"fA"],
    u"Ω" => [u"MΩ", u"kΩ", u"Ω"],
    u"F" => [u"μF", u"nF", u"pF", u"fF"],
    u"W" => [u"W", u"mW", u"μW", u"nW"],
    u"s" => [u"s", u"ms", u"μs", u"ns", u"ps"],
    u"Hz" => [u"GHz", u"MHz", u"kHz", u"Hz"],
    u"m" => [u"m", u"cm", u"mm", u"μm", u"nm"],
    u"A/V^2" => [u"mA/V^2", u"μA/V^2"],
    u"S" => [u"S", u"mS", u"μS"],
)

"""
    fmt(q; sig=3, unit=nothing)

A readable string for a quantity: SI prefixes for electrical units (`0.72 V`, `45.3 μA`),
scientific notation otherwise (`1.0 × 10¹⁶ cm⁻³`). Give `unit` to force one.
"""
function fmt(q; sig=3, unit=nothing)
    q isa Quantity || return q isa Real ? fmtnum(q, sig) : string(q)
    if unit !== nothing
        x = uconvert(unit, q)
        return fmtnum(ustrip(x), sig) * " " * unitstr(unit)
    end
    u = Unitful.unit(q)
    for (base, choices) in PREFIXED
        if dimension(u) == dimension(base)
            v = abs(ustrip(uconvert(base, q)))
            for c in choices
                if v >= ustrip(uconvert(base, 1.0 * c)) * 0.9995 || c == last(choices)
                    return fmtnum(ustrip(uconvert(c, q)), sig) * " " * unitstr(c)
                end
            end
        end
    end
    fmtnum(ustrip(q), sig) * " " * unitstr(u)
end

# Unitful's own text for a unit, such as "μA V^-2". On a Mac it would use "V⁻²" by default.
plain_unit(u) = sprint(show, u; context=:fancy_exponent => false)

# ───────── random "nice" values ─────────

"A value from `vals`, at random."
pick(rng, vals) = vals[rand(rng, 1:length(vals))]

"""
    decade(rng, lo, hi; mantissas=(1, 2, 5))

A random nice number between `lo` and `hi` (inclusive), of the form m × 10ᵏ.
"""
function decade(rng, lo, hi; mantissas=(1, 2, 5))
    vals = [m * 10.0^k for k in floor(Int, log10(lo)):ceil(Int, log10(hi)) for m in mantissas]
    vals = filter(v -> lo * 0.999 <= v <= hi * 1.001, vals)
    pick(rng, vals)
end

"A random value from `lo` to `hi` in steps of `step`."
stepped(rng, lo, hi, step) = pick(rng, collect(lo:step:hi))
