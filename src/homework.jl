# ───────────────────────── graded homework ─────────────────────────
# A homework set is a list of catalog problems whose numbers come from the student's
# A-number. Every submission is checked at once, counted, and saved next to the notebook with
# a log of the work (see activity.jl).
#
# Checking happens on the student's machine, so scores are a convenience for grade entry,
# not proof: anyone determined can read the answers out of the package.

"The course term that goes into every homework seed. Change it to give everyone new numbers."
const DEFAULT_TERM = "S27"

mutable struct Progress
    attempts::Int
    solved::Set{Symbol}           # the parts answered correctly so far
    tried::Vector{String}         # fingerprints of earlier submissions
    solved_at::String
end
Progress() = Progress(0, Set{Symbol}(), String[], "")

"""
    Assignment

The problems of one homework set, made by [`assignment`](@ref).
"""
struct Assignment
    name::String
    term::String
    ids::Vector{Symbol}
    key::String
end
assignment_key(name, term, ids) = bytes2hex(sha256("$term/$name/" * join(ids, ",")))[1:8]

"""
    assignment(name; term, key, problems)

The problems of a homework set, as listed in a notebook's locked cell. `key` is computed from
the rest when the notebook is built. If the list was changed since then, this stops with an
explanation, so nobody works on the wrong problems by accident.
"""
function assignment(name::AbstractString; term, key, problems)
    ids = collect(Symbol, problems)
    key == assignment_key(name, term, ids) ||
        error("The list of problems in this cell was changed. Put it back with Edit > Undo, or download a fresh copy of the notebook. " *
              "Your progress is kept in a separate file, so it isn't lost.")
    Assignment(name, term, ids, key)
end
Base.show(io::IO, a::Assignment) = print(io, "$(a.name): $(length(a.ids)) problems")

"""
    Homework

A student's homework set, made by [`homework`](@ref). `hw[1]` is its first problem and
[`scores`](@ref)`(hw)` its score table.
"""
mutable struct Homework
    name::String
    term::String
    anumber::String
    problems::Vector{Any}         # HomeworkProblem, in order
    progress::Dict{Symbol,Progress}
    file::Union{Nothing,String}   # where progress is saved
    log::Vector{Event}
    key::String                   # from the Assignment ("" if there was none)
    workspace::Any                # keeps each problem's variables apart (nothing outside Jupyter)
end

"One problem of a [`Homework`](@ref). It works with `check`, `hint`, `netlist`, `figure` and `practice`."
struct HomeworkProblem
    problem::Problem
    number::Int
    homework::Homework
end

progress(p::HomeworkProblem) = p.homework.progress[p.problem.id]
nparts(p::HomeworkProblem) = length(p.problem.answers)
issolved(p::HomeworkProblem) = length(progress(p).solved) == nparts(p)

"A clean A-number (`A` and eight digits), or an error the student can act on."
function anumber_string(a)
    s = uppercase(strip(string(a)))
    occursin(r"^\d{8}$", s) && (s = "A" * s)
    s == "A00000000" && throw(ArgumentError("replace \"A00000000\" with your own A-number, then run this cell again"))
    occursin(r"^A\d{8}$", s) || throw(ArgumentError("an A-number is the letter A and eight digits, like \"A01234567\"; got \"$a\""))
    s
end

"""
    homework_seed(anumber, name, id; term="S27")

The seed of problem `id` in homework `name` for one student: the first 31 bits of the
SHA-256 digest of `"S27/HW03/A01234567/rc_filter"`. It doesn't depend on the Julia version
or the machine, so an instructor can rebuild any student's problem with
`problem(id; seed=homework_seed(anumber, name, id))`.
"""
function homework_seed(anumber, name, id; term=DEFAULT_TERM)
    d = sha256("$term/$name/$(anumber_string(anumber))/$id")
    Int(foldl((s, b) -> s << 8 | b, d[1:4]; init=UInt64(0)) >> 1)
end

"""
    homework(assignment; anumber, dir=pwd(), tidy_units=true)
    homework(name, ids; anumber, term="S27", dir=pwd(), tidy_units=true)

Start (or resume) a homework set: `name` such as `"HW03"`, the catalog ids of its problems,
and the student's A-number, which sets the numbers in every problem.

Progress and the activity log are saved in `dir`, so restarting the notebook and running it
again keeps the score. If that file is missing, they are read back from the saved notebook.

In a notebook, results are shown in standard electrical units (see [`show_tidy_units`](@ref)),
unless `tidy_units=false`.
"""
homework(a::Assignment; kw...) = homework(a.name, a.ids; term=a.term, key=a.key, kw...)
function homework(name::AbstractString, ids; anumber, term=DEFAULT_TERM, dir=pwd(), key="", tidy_units=true)
    a = anumber_string(anumber)
    ids = collect(Symbol, ids)
    allunique(ids) || throw(ArgumentError("each problem can appear only once in a homework set"))
    file = dir === nothing ? nothing : joinpath(dir, "$name-progress-$a.toml")
    hw = Homework(name, term, a, [], Dict(id => Progress() for id in ids), file, Event[], key, nothing)
    for (n, id) in enumerate(ids)
        push!(hw.problems, HomeworkProblem(problem(id; seed=homework_seed(a, name, id; term)), n, hw))
    end
    load_progress!(hw)
    jupyter = watch_cells!(hw)
    if jupyter
        # running this cell again keeps the variables that were put away
        WORKSPACE[] === nothing && (WORKSPACE[] = Workspace(Main))
        hw.workspace = WORKSPACE[]
        show_tidy_units(tidy_units)
    end
    log!(hw, :start, :none, jupyter ? "jupyter" : "other")
    hw
end

const WORKSPACE = Ref{Any}(nothing)

function Base.getindex(hw::Homework, n::Integer)
    1 <= n <= length(hw) || throw(ArgumentError("this homework has problems 1 to $(length(hw))"))
    hw.workspace === nothing || switch!(hw.workspace, Int(n))
    log!(hw, :open, hw.problems[n].problem.id; once=true)
    hw.problems[n]
end
Base.length(hw::Homework) = length(hw.problems)
Base.iterate(hw::Homework, s=1) = iterate(hw.problems, s)

# ───────── saved progress ─────────

record(hw::Homework) = Dict{String,Any}("homework" => hw.name, "term" => hw.term, "anumber" => hw.anumber,
    "key" => hw.key, "assigned" => [string(p.problem.id) for p in hw],
    "log" => eventstring.(hw.log),
    "problem" => Dict(string(p.problem.id) => Dict("attempts" => progress(p).attempts, "solved" => sort!(string.(collect(progress(p).solved))),
        "parts" => nparts(p), "tried" => progress(p).tried, "solved_at" => progress(p).solved_at) for p in hw))

function save_progress(hw::Homework)
    hw.file === nothing && return
    d = record(hw)
    try
        # write a new file, then swap it in, so an interruption can't leave half a file
        tmp = hw.file * ".tmp"
        open(io -> TOML.print(io, d; sorted=true), tmp, "w")
        mv(tmp, hw.file; force=true)
    catch e
        @warn "Your progress couldn't be saved to $(hw.file), so it lasts only until this notebook is restarted." exception = e maxlog = 1
    end
    nothing
end

"The record in a saved notebook in the same folder, for when the progress file is missing."
function notebook_record(hw::Homework)
    best = nothing
    for f in readdir(dirname(hw.file); join=true)
        endswith(f, ".ipynb") || continue
        for d in (try embedded_records(f) catch; [] end)
            all(get(d, k, "") == v for (k, v) in ("homework" => hw.name, "term" => hw.term, "anumber" => hw.anumber)) || continue
            (best === nothing || length(get(d, "log", [])) > length(get(best, "log", []))) && (best = d)
        end
    end
    best
end

function load_progress!(hw::Homework)
    hw.file === nothing && return
    d = nothing
    if isfile(hw.file)
        d = try
            TOML.parsefile(hw.file)
        catch
            aside = hw.file * ".damaged"
            mv(hw.file, aside; force=true)
            @warn "The saved progress file couldn't be read. It was kept as $(basename(aside)). Your progress is taken from the saved notebook if it is there."
            nothing
        end
    end
    d === nothing && (d = notebook_record(hw))
    d === nothing && return
    for s in get(d, "log", String[])
        try; push!(hw.log, Event(s)); catch; end
    end
    saved = get(d, "problem", Dict())
    for hp in hw
        s = get(saved, string(hp.problem.id), nothing)
        s === nothing && continue
        names = first.(hp.problem.answers)
        hw.progress[hp.problem.id] = Progress(get(s, "attempts", 0),
            Set{Symbol}(k for k in Symbol.(get(s, "solved", String[])) if k in names),
            String.(get(s, "tried", String[])), get(s, "solved_at", ""))
    end
end

# ───────── submissions ─────────

"Is `x` an answer of the right kind? Slips like missing units don't count as attempts."
wellformed(a::Numeric, x) = x isa Union{Real,Quantity} && ustrip(x) isa Real && isfinite(ustrip(x)) && samedim(asnum(a.value), asnum(x))
wellformed(a::Choice, x) = x isa Union{Symbol,AbstractString} && Symbol(lowercase(string(x))) in a.options

"The same answers give the same fingerprint, whatever units they are written in."
function fingerprint(given)
    canon(x) = x isa Quantity ? string(round(float(ustrip(upreferred(x))); sigdigits=10)) :
               x isa Real ? string(round(float(x); sigdigits=10)) : lowercase(string(x))
    bytes2hex(sha256(join(sort!(["$k=$(canon(x))" for (k, x) in given]), ";")))[1:12]
end

showanswer(x) = x isa Union{Real,Quantity} && ustrip(x) isa Real ? string(x isa Quantity ? round(ustrip(float(x)); sigdigits=5) * unit(x) : round(float(x); sigdigits=5)) : string(x)

"""
    check(p; name=value, ...)

Submit answers to a homework problem. You can submit some parts at a time, and a part stays
correct once you have it. A submission counts as one attempt; missing units, misspelled
names, repeats of an earlier submission and submissions after the problem is solved don't
count. Parts left as `missing` are skipped.
"""
function check(hp::HomeworkProblem; kw...)
    p, hw, pr = hp.problem, hp.homework, progress(hp)
    names = first.(p.answers)
    given = [(k, x) for (k, x) in kw if x !== missing]
    isempty(given) && return mdparse("*Not answered yet.* Replace `missing` with your answers, then run the cell again. " * howto(hp))
    lines, told, good, counted = String[], String[], Symbol[], Tuple{Symbol,Any}[]
    for (k, x) in given
        i = findfirst(==(k), names)
        if i === nothing
            push!(told, "$k ?")
            push!(lines, "- ❓ `$k`: this problem has no answer by that name (answers: $(join(("`$n`" for n in names), ", ")))")
            continue
        end
        a = p.answers[i][2]
        ok, msg = judge(a, x)
        wellformed(a, x) && push!(counted, (k, x))
        ok && push!(good, k)
        push!(told, "$k = $(showanswer(x)) " * (ok ? "✓" : wellformed(a, x) ? "✗" : "?"))
        push!(lines, ok ? "- ✅ `$k` is correct" : wellformed(a, x) ? "- ❌ `$k`: $msg" : "- ❓ `$k`: $msg (not counted)")
    end
    was_solved = issolved(hp)
    mark = isempty(counted) ? "" : fingerprint(counted)
    isnew = !isempty(counted) && !was_solved && !(mark in pr.tried)
    if isnew
        pr.attempts += 1
        push!(pr.tried, mark)
        union!(pr.solved, good)
        issolved(hp) && (pr.solved_at = Dates.format(localtime(), dateformat"yyyy-mm-ddTHH:MM:SS"))
        log!(hw, :check, p.id, join(told, ", "))            # this also saves the progress
    elseif isempty(counted) && !was_solved
        log!(hw, :slip, p.id, join(told, ", "); once=true)
    end
    left = [n for n in names if !(n in pr.solved)]
    if issolved(hp)
        all(k in good for (k, _) in given) &&
            push!(lines, "\n**Problem $(hp.number) solved.**" * (isempty(p.comment) ? "" : " " * p.comment))
        push!(lines, "\nTo read the worked solution, run `solution(p$(hp.number))`.")
    else
        w = hw.workspace
        w === nothing || w.current == hp.number || all(k in good for (k, _) in given) || push!(lines, "\n**Check your variables:** " *
            (w.current == 0 ? "no problem is open. " : "problem $(w.current) is open, so your variables belong to it. ") *
            "To work on problem $(hp.number), first run its cell `p$(hp.number) = hw[$(hp.number)]` again.")
        push!(lines, "\nStill needed: " * join(("`$n`" for n in left), ", ") * ".")
    end
    push!(lines, "\n*Attempts: $(pr.attempts). Parts correct: $(length(pr.solved)) of $(nparts(hp)). Checked $(Dates.format(now(), dateformat"yyyy-mm-dd HH:MM")).*")
    mdparse(rename(hp, join(lines, "\n")))
end

function hint(hp::HomeworkProblem)
    text = hint(hp.problem; name="p$(hp.number)")
    log!(hp.homework, :hint, hp.problem.id, "number $(hp.problem.hints_shown)"; once=true)
    text
end

"The worked solution of a homework problem, once you have solved it."
function solution(hp::HomeworkProblem)
    if issolved(hp)
        log!(hp.homework, :solution, hp.problem.id; once=true)
        return solution(hp.problem)
    end
    n = hp.number
    mdparse("You can read the worked solution of problem $n here after you solve it. If you are stuck, try `hint(p$n)`, or work a similar " *
            "problem with different numbers: `q = practice(p$n)`, then `solution(q)`.")
end
function answers(hp::HomeworkProblem)
    issolved(hp) || throw(ArgumentError("the answers open when the problem is solved"))
    answers(hp.problem)
end
netlist(hp::HomeworkProblem) = netlist(hp.problem)
figure(hp::HomeworkProblem) = figure(hp.problem)

"""
    practice(p)

An ungraded problem of the same kind as homework problem `p`, with different numbers and
its worked solution available.
"""
function practice(hp::HomeworkProblem; seed::Integer=rand(UInt16))
    log!(hp.homework, :practice, hp.problem.id)
    problem(hp.problem.id; seed)
end

# Problem texts refer to the problem as `p`; in a homework it is `p1`, `p2`, …
rename(hp::HomeworkProblem, s) = replace(s, r"\bp(?=[;)])" => "p$(hp.number)")

# ───────── display ─────────

answer_kind(a::Numeric) = a.value isa Quantity && unit(a.value) != NoUnits ? "with units, such as `1.0u\"$(unitcode(a.value))\"`" : "a plain number"
"The unit of a value, as it is typed in a `u\"…\"` string."
function unitcode(v)
    f = split(plain_unit(unit(v)))                               # "μA V^-2" → "μA/V^2"
    num = filter(x -> !occursin("^-", x), f)
    den = [replace(x, "^-1" => "", "^-" => "^") for x in f if occursin("^-", x)]
    (isempty(num) || any(contains("//"), f)) && return join(f, "*")
    join(num, "*") * (isempty(den) ? "" : "/" * (length(den) == 1 ? den[1] : "(" * join(den, "*") * ")"))
end
answer_kind(a::Choice) = "pick one: " * join(("`:$o`" for o in a.options), ", ", " or ")
howto(hp) = "Answers: " * join(("`$k` ($(answer_kind(a)))" for (k, a) in hp.problem.answers), "; ") * "."

function markdown(hp::HomeworkProblem)
    p, n = hp.problem, hp.number
    io = IOBuffer()
    println(io, rename(hp, p.statement), "\n")
    p.figure === nothing || println(io, figure_markdown(p.figure), "\n")
    println(io, "**Answers to give**\n")
    if isempty(p.symbols)
        for (k, a) in p.answers
            println(io, "- `$k`: ", answer_kind(a))
        end
    else
        println(io, symbol_table(p))
    end
    issolved(hp) && print(io, "\n**Already solved ✅**")
    String(take!(io))
end
Base.show(io::IO, ::MIME"text/markdown", hp::HomeworkProblem) = print(io, markdown(hp))
Base.show(io::IO, ::MIME"text/plain", hp::HomeworkProblem) = print(io, mdparse(markdown(hp)))
Base.show(io::IO, hp::HomeworkProblem) = print(io, "HomeworkProblem($(hp.homework.name) #$(hp.number), :$(hp.problem.id))")

function Base.show(io::IO, ::MIME"text/markdown", hw::Homework)
    print(io, "**$(hw.name)** for **$(hw.anumber)**: $(length(hw)) problems.\n\n")
    hw.file === nothing || print(io, "- Your progress is saved in `$(basename(hw.file))`, in the same folder as this notebook.\n")
    print(io, "- The notebook keeps a log of your work: when you open problems, run calculations, ask for hints and submit answers. See it with `activity(hw)`.\n")
end
Base.show(io::IO, ::MIME"text/plain", hw::Homework) = print(io, mdparse(sprint(show, MIME"text/markdown"(), hw)))
Base.show(io::IO, hw::Homework) = print(io, "Homework($(hw.name), $(hw.anumber), $(length(hw)) problems)")

# ───────── scores ─────────

"""
    Scores

The result of [`scores`](@ref): it displays as a table, and has the fields `attempted`,
`solved`, `problems`, `points` (each problem is worth 1, shared equally by its parts) and
`percent`.
"""
struct Scores
    homework::Homework
    attempted::Int
    solved::Int
    problems::Int
    points::Float64
    percent::Float64
    time::String
end

"""
    scores(hw)

The score table: attempts and correct answers for every problem, and the totals to enter in
the grade book. In Jupyter it also stores the activity log in the notebook, for
[`review_homework`](@ref).
"""
function scores(hw::Homework)
    pts = sum(length(progress(p).solved) / nparts(p) for p in hw; init=0.0)
    Scores(hw, count(p -> progress(p).attempts > 0, hw.problems), count(issolved, hw.problems), length(hw),
           pts, 100pts / max(length(hw), 1), Dates.format(now(), dateformat"yyyy-mm-dd HH:MM"))
end

function Base.show(io::IO, ::MIME"text/markdown", s::Scores)
    hw = s.homework
    println(io, "### $(hw.name) scores for $(hw.anumber)\n")
    println(io, "| Problem | Title | Attempts | Parts correct | Status | Calculations | Minutes | Points |")
    println(io, "|--:|:--|--:|--:|:--|--:|--:|--:|")
    eff = effort(hw.log); jup = totals(hw.log).cells !== missing
    for p in hw
        pr = progress(p); w = get(eff, p.problem.id, (minutes=0.0, cells=0))
        st = issolved(p) ? "✅ solved" : pr.attempts == 0 ? "not attempted" : isempty(pr.solved) ? "❌ not yet" : "partly solved"
        println(io, "| $(p.number) | $(p.problem.title) | $(pr.attempts) | $(length(pr.solved)) of $(nparts(p)) | $st | $(jup ? w.cells : "unknown") | $(pr.attempts == 0 ? "" : showmin(w.minutes)) | $(round(length(pr.solved) / nparts(p); digits=2)) |")
    end
    println(io, "| | **Total** | **$(sum(progress(p).attempts for p in hw))** | **$(sum(length(progress(p).solved) for p in hw)) of $(sum(nparts, hw.problems))** | **$(s.solved) of $(s.problems) solved** | | | **$(round(s.points; digits=2)) of $(s.problems)** |\n")
    println(io, "**Score: $(round(s.percent; digits=1))%** ($(s.attempted) of $(s.problems) problems attempted, $(s.solved) solved), $(s.time).")
    println(io, "\nWork log: ", activity_line(hw.log), ".\n")
    get(io, :record, true) && print(io, embed(record(hw)))
end
Base.show(io::IO, ::MIME"text/plain", s::Scores) = print(io, mdparse(sprint(show, MIME"text/markdown"(), s; context=:record => false)))
