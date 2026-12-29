# ───────────────────────── problems, answers and checking ─────────────────────────

"""
    Numeric(value; rtol=0.02, atol=0, errors=[])

A numeric answer, usually a Unitful quantity. A response is accepted when it is within
`rtol` (relative) or `atol` (absolute, same units) of `value`, or, if `decades` > 0, within
that many decades of it (for quantities known only to an order of magnitude, like the
"log10" answers of the Octave homework platform). `errors` lists common
mistakes as `wrong_value => feedback`; a response that matches one of them gets that
feedback instead of a plain "incorrect".
"""
struct Numeric
    value::Any
    rtol::Float64
    atol::Any
    decades::Float64
    errors::Vector{Pair{Any,String}}
end
Numeric(value; rtol=0.02, atol=zero(value), decades=0.0, errors=Pair{Any,String}[]) =
    Numeric(value, rtol, atol, decades, Pair{Any,String}[e for e in errors])

"""
    Choice(correct, options; explain=Dict())

A multiple-choice answer. `options` are Symbols (`[:cutoff, :triode, :saturation]`);
students answer with the symbol. `explain` maps wrong options to feedback.
"""
struct Choice
    correct::Symbol
    options::Vector{Symbol}
    explain::Dict{Symbol,String}
end
Choice(correct::Symbol, options; explain=Dict{Symbol,String}()) =
    Choice(correct, collect(Symbol, options), Dict{Symbol,String}(explain))

const Answer = Union{Numeric,Choice}

"""
    Problem

One generated problem: an `id` and `topic`, the `seed` that reproduces it, a `title`, the
`statement` (Markdown), the expected `answers` (name => [`Numeric`](@ref) or
[`Choice`](@ref)), `hints` (shown one at a time by [`hint`](@ref)), a worked `solution`,
an optional `figure` (a SchematicSVG schematic), optional `symbols` (answer name => what it
means, shown as a table), an optional SPICE `netlist` for
checking by simulation, and a `comment`: the take-away shown once every answer is right.
"""
mutable struct Problem
    id::Symbol
    topic::Symbol
    seed::UInt
    title::String
    statement::String
    answers::Vector{Pair{Symbol,Answer}}
    hints::Vector{String}
    solution::String
    figure::Any
    netlist::Union{Nothing,String}
    comment::String
    symbols::Dict{Symbol,String}     # what each answer means, where the problem defines it
    hints_shown::Int
end

# ───────── the catalog ─────────

struct Generator
    id::Symbol
    topic::Symbol
    title::String
    make::Function          # rng -> NamedTuple(statement, answers, hints, solution, figure, netlist)
end

const CATALOG = Dict{Symbol,Generator}()
const TOPIC_ORDER = Symbol[]
const TOPIC_TITLES = Dict{Symbol,String}()

function topic!(topic::Symbol, title::String)
    topic in TOPIC_ORDER || push!(TOPIC_ORDER, topic)
    TOPIC_TITLES[topic] = title
end

"Register a problem generator (used by the topic files)."
function register!(f::Function, id::Symbol, topic::Symbol, title::String)
    haskey(CATALOG, id) && error("problem $id is already registered")
    CATALOG[id] = Generator(id, topic, title, f)
end

"""
    topics()

The topics, in course order, with their titles and problem counts.
"""
function topics()
    Markdown.parse(join(["| topic | title | problems |\n|:--|:--|:--|";
        ["| `:$t` | $(TOPIC_TITLES[t]) | $(count(g -> g.topic == t, values(CATALOG))) |" for t in TOPIC_ORDER]], "\n"))
end

"""
    catalog(topic=nothing)

The available problems (for one topic, or all).
"""
function catalog(topic::Union{Nothing,Symbol}=nothing)
    gs = sort([g for g in values(CATALOG) if topic === nothing || g.topic == topic];
              by=g -> (findfirst(==(g.topic), TOPIC_ORDER), string(g.id)))
    isempty(gs) && throw(ArgumentError("no problems for topic :$topic; see topics()"))
    Markdown.parse(join(["| problem | topic | title |\n|:--|:--|:--|";
        ["| `:$(g.id)` | `:$(g.topic)` | $(g.title) |" for g in gs]], "\n"))
end

"""
    problem(id; seed=rand(UInt16))

Generate problem `id` (see [`catalog`](@ref)). The same `seed` always gives the same
problem, on any computer and with any Julia version (the numbers come from StableRNGs), so
you can come back to it or ask about it.
"""
function problem(id::Symbol; seed::Integer=rand(UInt16))
    g = get(CATALOG, id) do
        throw(ArgumentError("no problem :$id; see catalog()"))
    end
    p = g.make(StableRNG(seed))
    Problem(g.id, g.topic, UInt(seed), g.title, dedent(p.statement),
            Pair{Symbol,Answer}[k => v for (k, v) in pairs(p.answers)],
            dedent.(collect(String, get(p, :hints, String[]))), dedent(get(p, :solution, "")),
            get(p, :figure, nothing), get(p, :netlist, nothing), dedent(get(p, :comment, "")),
            Dict{Symbol,String}(pairs(get(p, :symbols, (;)))), 0)
end

"""
    practice(topic; seed=rand(UInt16))

A random problem from `topic`.
"""
function practice(topic::Symbol; seed::Integer=rand(UInt16))
    ids = sort([g.id for g in values(CATALOG) if g.topic == topic])
    isempty(ids) && throw(ArgumentError("no problems for topic :$topic; see topics()"))
    problem(ids[mod(seed, length(ids))+1]; seed)
end

# Problem texts are written as indented triple-quoted strings; strip the indentation so
# Markdown doesn't read continuation lines as code blocks.
dedent(s::AbstractString) = join(lstrip.(split(s, '\n')), '\n')

# ───────── checking ─────────

samedim(a, b) = dimension(a) == dimension(b)
asnum(x) = x isa Quantity ? x : x * NoUnits

function judge(a::Numeric, x)
    x isa Number || return (false, "expected a number$(unitnote(a.value)), got `$(repr(x))`")
    v, y = asnum(a.value), asnum(x)
    if !samedim(v, y)
        return (false, "this answer$(unitnote(a.value)); yours has $(unit(y) == NoUnits ? "no units" : "units of `$(unit(y))`")")
    end
    for (w, msg) in a.errors
        wv = asnum(w)
        if samedim(wv, y) && isapprox(ustrip(y), ustrip(uconvert(unit(y), wv)); rtol=a.rtol / 2) &&
           !isapprox(ustrip(y), ustrip(uconvert(unit(y), v)); rtol=a.rtol)
            return (false, msg)
        end
    end
    vv = ustrip(uconvert(unit(y), v))
    tol = max(a.rtol * abs(vv), ustrip(uconvert(unit(y), asnum(a.atol))))
    abs(ustrip(y) - vv) <= tol && return (true, "")
    if a.decades > 0 && vv > 0 && ustrip(y) > 0 && abs(log10(ustrip(y) / vv)) <= a.decades
        return (true, "")
    end
    if vv != 0 && sign(ustrip(y)) == sign(vv)
        r = ustrip(y) / vv
        hint = r > 1 ? "too large" : "too small"
        f = r > 1 ? r : 1 / r
        return (false, f < 1.2 ? "close, but $hint (by $(round(Int, 100 * (f - 1)))%): check your arithmetic and constants" :
                                 "$hint (by a factor of about $(fmtnum(f, 2)))")
    end
    (false, vv != 0 && ustrip(y) != 0 ? "wrong sign" : "incorrect")
end

function judge(a::Choice, x)
    x isa Union{Symbol,AbstractString} || return (false, "answer with one of $(optlist(a))")
    s = Symbol(lowercase(string(x)))
    s in a.options || return (false, "`:$s` is not an option; answer with one of $(optlist(a))")
    s == a.correct && return (true, "")
    (false, get(a.explain, s, "incorrect"))
end

optlist(a::Choice) = join(("`:$o`" for o in a.options), ", ")
unitnote(v) = v isa Quantity && unit(v) != NoUnits ? " is in units like `$(unit(v))`" : " has no units"

"""
    check(p; name=value, ...)

Check your answers to problem `p`, e.g. `check(p; Vbi=0.72u"V", W=0.45u"μm")`. Any
compatible units are accepted. You can check some answers at a time. Answers stay hidden;
use [`hint`](@ref) and [`solution`](@ref) when you are stuck.
"""
function check(p::Problem; kw...)
    names = first.(p.answers)
    isempty(kw) && return Markdown.parse("Answer with `check(p; " *
        join(("$n=…" for n in names), ", ") * ")`.")
    lines = String[]
    allok = true
    for (k, x) in kw
        i = findfirst(==(k), names)
        if i === nothing
            push!(lines, "- ❓ `$k`: this problem has no answer by that name (answers: $(join(("`$n`" for n in names), ", ")))")
            allok = false
            continue
        end
        ok, msg = judge(p.answers[i][2], x)
        allok &= ok
        push!(lines, ok ? "- ✅ `$k` is correct" : "- ❌ `$k`: $msg")
    end
    missing_ = [n for n in names if !haskey(kw, n)]
    if allok && isempty(missing_)
        push!(lines, "\n**All correct.**" * (isempty(p.comment) ? "" : " " * p.comment))
        push!(lines, "\nCompare with `solution(p)`, or try another: `problem(:$(p.id))`.")
    elseif !isempty(missing_)
        push!(lines, "\nNot checked yet: " * join(("`$n`" for n in missing_), ", "))
    end
    mdparse(join(lines, "\n"))
end

"""
    hint(p)

The next hint for problem `p` (each call shows one more).
"""
function hint(p::Problem; name="p")
    isempty(p.hints) && return Markdown.parse("No hints for this problem; see `solution($name)`.")
    p.hints_shown = min(p.hints_shown + 1, length(p.hints))
    n = p.hints_shown
    more = n < length(p.hints) ? "\n\n*($n of $(length(p.hints)); call `hint($name)` again for the next.)*" :
                                 "\n\n*(That was the last hint; `solution($name)` shows the worked solution.)*"
    text = join(("**Hint $i.** " * p.hints[i] for i in 1:n), "\n\n")
    mdparse(replace(text, r"\bp(?=[;)])" => name) * more)
end

"""
    solution(p)

The worked solution of problem `p`, with the answers.
"""
function solution(p::Problem)
    ans = join(("- `$k` = $(showanswer(a))" for (k, a) in p.answers), "\n")
    note = isempty(p.comment) ? "" : "\n\n**Take-away.** " * p.comment
    mdparse("### Solution\n\n" * p.solution * "\n\n**Answers**\n\n" * ans * note)
end
showanswer(a::Numeric) = fmt(a.value)
showanswer(a::Choice) = "`:$(a.correct)`"

"""
    answers(p)

The expected answers as a NamedTuple (for instructors and tests).
"""
answers(p::Problem) = (; (k => (a isa Numeric ? a.value : a.correct) for (k, a) in p.answers)...)

"""
    netlist(p)

The SPICE netlist of the problem's circuit, for checking your answers by simulation:
`load_netlist(netlist(p)); simulate(:op)`.
"""
function netlist(p::Problem)
    p.netlist === nothing && throw(ArgumentError("problem :$(p.id) has no circuit to simulate"))
    occursin(LIBRARY_MARK, p.netlist) || return p.netlist
    lib = microelectronics_library()
    lib === nothing && error("this circuit uses Microelectronics.jl's models: run `using Microelectronics` first")
    replace(p.netlist, LIBRARY_MARK => lib)
end

# Netlists that need the Microelectronics model library (op amps, diodes) hold this mark in
# place of its path, filled in when the student asks for the netlist. MicroelectronicsProblems
# doesn't depend on Microelectronics; it uses it if it is loaded.
const LIBRARY_MARK = "{{MODEL_LIBRARY}}"
function microelectronics_library()
    for (id, m) in Base.loaded_modules
        id.name == "Microelectronics" && return string(Base.invokelatest(getfield(m, :model_library)))
    end
    nothing
end

"The problem's schematic (or `nothing`)."
figure(p::Problem) = p.figure

# ───────── display ─────────

function asking(p::Problem)
    parts = map(p.answers) do (k, a)
        a isa Choice ? "$k=:…" : "$k=…"
    end
    "check(p; " * join(parts, ", ") * ")"
end

# Julia's Markdown parser reads a paragraph that opens with inline math (\$x\$ …) as display
# math; a leading space keeps it inline.
mdparse(s) = Markdown.parse(replace(s, r"(\A|\n\n)\$(?!\$)" => s"\1 $"))

"A schematic as a Markdown image, described in words for screen readers."
figure_markdown(fig) = "![" * describe(fig) * "](data:image/svg+xml;base64," * base64encode(SchematicSVG.to_svg(fig)) * ")"

"The answers as a table of symbols and what they mean, for problems that define them."
symbol_table(p::Problem) = join(["| Answer | Meaning | Give it as |\n|:--|:--|:--|";
    ["| `$k` | $(get(p.symbols, k, "")) | $(answer_kind(a)) |" for (k, a) in p.answers]], "\n")

function markdown(p::Problem)
    io = IOBuffer()
    println(io, "### ", p.title, "\n")
    println(io, p.statement, "\n")
    if p.figure !== nothing
        println(io, figure_markdown(p.figure), "\n")
    end
    isempty(p.symbols) || println(io, symbol_table(p), "\n")
    println(io, "- **Answer:** `", asking(p), "`")
    p.netlist === nothing || println(io, "- **Simulate:** `netlist(p)` gives the circuit's SPICE netlist")
    println(io, "- **Help:** `hint(p)` for one hint at a time, `solution(p)` for the worked solution")
    print(io, "- **This problem:** `problem(:$(p.id); seed=$(Int(p.seed)))`")
    String(take!(io))
end

Base.show(io::IO, ::MIME"text/markdown", p::Problem) = print(io, markdown(p))
Base.show(io::IO, ::MIME"text/plain", p::Problem) = print(io, mdparse(markdown(p)))
Base.show(io::IO, p::Problem) = print(io, "Problem(:", p.id, ", seed=", Int(p.seed), ")")
