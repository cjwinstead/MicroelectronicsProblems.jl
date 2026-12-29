# ───────────────────────── values shown the way engineers write them ─────────────────────────
# Unitful keeps the units a calculation happened to use, so 5 V / 2 kΩ is "2.5 V kΩ^-1", and
# converting 500 mV gives "1//2 V". In a homework notebook, results are shown as 2.5 mA and
# 0.5 V instead. Only the display changes: the values are the same Unitful quantities.

# What a combination of units stands for, with the prefixed units to choose from.
const TIDY_UNITS = merge(Dict(k => v for (k, v) in PREFIXED if !(k in (u"m", u"s", u"Hz"))), Dict(
    u"s" => [u"s", u"ms", u"μs", u"ns", u"ps", u"fs"],
    u"F" => [u"F", u"mF", u"μF", u"nF", u"pF", u"fF"],
    u"Ω" => [u"GΩ", u"MΩ", u"kΩ", u"Ω", u"mΩ"],
    u"S" => [u"S", u"mS", u"μS", u"nS"],
    u"A/V^2" => [u"A/V^2", u"mA/V^2", u"μA/V^2"],
    u"H" => [u"H", u"mH", u"μH", u"nH"],
    u"C" => [u"C", u"mC", u"μC", u"nC", u"pC", u"fC"],
    u"J" => [u"J", u"mJ", u"μJ", u"nJ", u"pJ", u"fJ"],
    u"V*s" => [u"V*s", u"mV*s", u"μV*s"],
    u"V^-1" => [u"V^-1"], u"V^2" => [u"V^2"], u"A^2" => [u"A^2"]))
const HERTZ = [u"GHz", u"MHz", u"kHz", u"Hz"]
const RADIANS = [u"Grad/s", u"Mrad/s", u"krad/s", u"rad/s"]

factors(u) = typeof(u).parameters[1]
isreal_quantity(x) = x isa Quantity && ustrip(x) isa Union{AbstractFloat,Integer,Rational} && unit(x) isa Unitful.FreeUnits

"""
    tidy(x)

A result in standard electrical units: `tidy(5u"V" / 2u"kΩ")` is `2.5 mA`. A value that is
already in a simple unit, such as `0.02u"A"`, keeps it, so a unit you chose with
`x |> u"mA"` stays. Homework notebooks show every result this way.
"""
function tidy(x)
    isreal_quantity(x) || return x
    v = ustrip(x) isa Rational ? float(x) : x
    f = factors(unit(x))
    length(f) == 1 && first(f).power == 1 && return v           # one simple unit: the student's choice
    dimension(x) == NoDims && return uconvert(NoUnits, float(x))
    if dimension(x) == dimension(u"Hz")
        # 1/s could be Hz or rad/s, so call it one of them only if that went into the calculation
        has(abbr) = any(p -> Unitful.abbr(p) == abbr && p.power == 1, f)
        has("rad") || has("Hz") || return uconvert(u"s^-1", float(x))
        choices = has("rad") ? RADIANS : HERTZ
        unit(x) in choices && return v
    else
        i = findfirst(b -> dimension(b) == dimension(x), collect(keys(TIDY_UNITS)))
        i === nothing && return v
        choices = collect(values(TIDY_UNITS))[i]
        unit(x) in choices && return v
    end
    y = float(x)
    a = abs(ustrip(uconvert(first(choices), y)))
    (a == 0 || !isfinite(a)) && return uconvert(choices[argmin([abs(log10(ustrip(uconvert(first(choices), 1.0c)))) for c in choices])], y)
    for c in choices
        abs(ustrip(uconvert(c, y))) >= 0.99999 && return uconvert(c, y)
    end
    uconvert(last(choices), y)
end

"A tidy result as text, with floating-point numbers rounded to five significant digits."
function tidystring(x)
    num(v) = v isa AbstractFloat ? string(round(v; sigdigits=5)) : string(v)
    num(v::Complex) = string(complex(round(float(real(v)); sigdigits=5), round(float(imag(v)); sigdigits=5)))
    if x isa Quantity && ustrip(x) isa Complex && unit(x) isa Unitful.FreeUnits
        u = unit(tidy(abs(x)))                                  # the unit that suits its magnitude
        z = num(ustrip(uconvert(u, float(x))))
        return u == NoUnits ? z : "($z) $(unitstr(u))"
    end
    y = tidy(x)
    y isa Quantity || return y isa Number ? num(y) : string(y)
    isreal_quantity(y) || return string(y)
    unit(y) == NoUnits ? num(ustrip(y)) : num(ustrip(y)) * " " * unitstr(unit(y))
end

const TIDY = Ref(false)
const TIDY_DEFINED = Ref(false)
"""
    show_tidy_units(on=true)

Show quantities in standard electrical units from now on, as [`tidy`](@ref) does:
`5u"V" / 2u"kΩ"` shows as `2.5 mA`. Homework notebooks turn this on when they start.
`show_tidy_units(false)` goes back to Unitful's own display. Only the display changes, not
the values, and loading this package alone changes nothing.
"""
function show_tidy_units(on::Bool=true)
    TIDY[] = on
    (!on || TIDY_DEFINED[]) && return
    TIDY_DEFINED[] = true
    @eval begin
        const TidyNumber = Union{AbstractFloat,Integer,Rational,Complex}
        Base.show(io::IO, x::Quantity{<:TidyNumber}) =
            TIDY[] ? print(io, tidystring(x)) : invoke(show, Tuple{IO,Quantity}, io, x)
        Base.show(io::IO, m::MIME"text/plain", x::Quantity{<:TidyNumber}) =
            TIDY[] ? print(io, tidystring(x)) : invoke(show, Tuple{IO,MIME"text/plain",Quantity}, io, m, x)
        # "3-element Vector" above a list of quantities, without the long type
        Base.summary(io::IO, v::Vector{<:Quantity{<:TidyNumber}}) =
            TIDY[] ? print(io, length(v), "-element Vector") : invoke(summary, Tuple{IO,AbstractArray}, io, v)
    end
    nothing
end

# ───────── a table of results ─────────

"The result of [`@results`](@ref): it displays as a table."
struct Results
    rows::Vector{Pair{String,Any}}
end

"""
    @results I Vout gain=Vout/Vin

Show several results in a table, with tidy units. Each item is a variable or `name=expression`.
"""
macro results(items...)
    rows = map(items) do x
        name, value = x isa Expr && x.head in (:(=), :kw) ? (x.args[1], x.args[2]) : (x, x)
        :($(string(name)) => $(esc(value)))
    end
    :(Results(Pair{String,Any}[$(rows...)]))
end
Base.show(io::IO, ::MIME"text/markdown", r::Results) =
    print(io, "| Name | Value |\n|:--|:--|\n", join(("| $(replace(k, "|" => "\\|")) | $(replace(tidystring(v), "|" => "\\|")) |" for (k, v) in r.rows), "\n"), "\n")
function Base.show(io::IO, ::MIME"text/plain", r::Results)
    w = maximum(length(k) for (k, _) in r.rows; init=0)
    join(io, (rpad(k, w) * "  " * tidystring(v) for (k, v) in r.rows), "\n")
end
