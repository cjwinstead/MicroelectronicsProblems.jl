# ───────────────────────── graded homework ─────────────────────────
# A homework set is a list of catalog problems whose numbers come from the student's
# A-number. Every submission is checked at once, counted, saved next to the notebook, and
# (if the instructor gives a server address) reported.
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
    server::String                # where submissions are reported ("" = nowhere)
    outbox::Vector{Dict{String,Any}}
    reported::Int
    lock::ReentrantLock           # one report at a time
    send::Function                # (url, json) -> HTTP status; replaced in tests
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
    homework(name, ids; anumber, server="", term="S27", dir=pwd())

Start (or resume) a homework set: `name` such as `"HW03"`, the catalog ids of its problems,
and the student's A-number, which sets the numbers in every problem.

Progress is saved in `dir`, so restarting the notebook and running it again keeps the
score. If `server` is an `https://` address, each new submission is also sent there; see
[`report_message`](@ref) for what it contains.
"""
function homework(name::AbstractString, ids; anumber, server="", term=DEFAULT_TERM, dir=pwd(), send=post_json)
    a = anumber_string(anumber)
    ids = collect(Symbol, ids)
    allunique(ids) || throw(ArgumentError("each problem can appear only once in a homework set"))
    server = String(strip(server))
    isempty(server) || startswith(server, "https://") || occursin(r"^http://(localhost|127\.0\.0\.1)[:/]", server) ||
        throw(ArgumentError("the server address must start with https://, so A-numbers aren't sent in the clear"))
    file = dir === nothing ? nothing : joinpath(dir, "$name-progress-$a.toml")
    hw = Homework(name, term, a, [], Dict(id => Progress() for id in ids), file, server, [], 0, ReentrantLock(), send)
    for (n, id) in enumerate(ids)
        push!(hw.problems, HomeworkProblem(problem(id; seed=homework_seed(a, name, id; term)), n, hw))
    end
    load_progress!(hw)
    hw
end

Base.getindex(hw::Homework, n::Integer) = hw.problems[n]
Base.length(hw::Homework) = length(hw.problems)
Base.iterate(hw::Homework, s=1) = s > length(hw) ? nothing : (hw[s], s + 1)

# ───────── saved progress ─────────

function save_progress(hw::Homework)
    hw.file === nothing && return
    d = Dict{String,Any}("homework" => hw.name, "term" => hw.term, "anumber" => hw.anumber,
        "reported" => hw.reported, "outbox" => hw.outbox,
        "problem" => Dict(string(id) => Dict("attempts" => p.attempts, "solved" => sort!(string.(collect(p.solved))),
                                             "tried" => p.tried, "solved_at" => p.solved_at) for (id, p) in hw.progress))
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

function load_progress!(hw::Homework)
    (hw.file === nothing || !isfile(hw.file)) && return
    d = try
        TOML.parsefile(hw.file)
    catch
        aside = hw.file * ".damaged"
        mv(hw.file, aside; force=true)
        @warn "The saved progress file couldn't be read. It was kept as $(basename(aside)), and this homework starts fresh."
        return
    end
    hw.reported = get(d, "reported", 0)
    hw.outbox = Dict{String,Any}[m for m in get(d, "outbox", [])]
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

timestamp() = Dates.format(now(UTC), dateformat"yyyy-mm-ddTHH:MM:SS") * "Z"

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
    lines, good, counted = String[], Symbol[], Tuple{Symbol,Any}[]
    for (k, x) in given
        i = findfirst(==(k), names)
        if i === nothing
            push!(lines, "- ❓ `$k`: this problem has no answer by that name (answers: $(join(("`$n`" for n in names), ", ")))")
            continue
        end
        a = p.answers[i][2]
        ok, msg = judge(a, x)
        wellformed(a, x) && push!(counted, (k, x))
        ok && push!(good, k)
        push!(lines, ok ? "- ✅ `$k` is correct" : wellformed(a, x) ? "- ❌ `$k`: $msg" : "- ❓ `$k`: $msg (not counted)")
    end
    was_solved = issolved(hp)
    mark = isempty(counted) ? "" : fingerprint(counted)
    isnew = !isempty(counted) && !was_solved && !(mark in pr.tried)
    if isnew
        pr.attempts += 1
        push!(pr.tried, mark)
        union!(pr.solved, good)
        issolved(hp) && (pr.solved_at = timestamp())
        isempty(hw.server) || push!(hw.outbox, report_message(hp))
        save_progress(hw)
        isempty(hw.outbox) || @async send_reports(hw)      # don't make the student wait
    end
    left = [n for n in names if !(n in pr.solved)]
    if issolved(hp)
        all(k in good for (k, _) in given) &&
            push!(lines, "\n**Problem $(hp.number) solved.**" * (isempty(p.comment) ? "" : " " * p.comment))
        push!(lines, "\nThe worked solution is now open: `solution(p$(hp.number))`.")
    else
        push!(lines, "\nStill needed: " * join(("`$n`" for n in left), ", ") * ".")
    end
    push!(lines, "\n*Attempts: $(pr.attempts). Parts correct: $(length(pr.solved)) of $(nparts(hp)).*")
    mdparse(rename(hp, join(lines, "\n")))
end

hint(hp::HomeworkProblem) = hint(hp.problem; name="p$(hp.number)")

"The worked solution of a homework problem, once you have solved it."
function solution(hp::HomeworkProblem)
    issolved(hp) && return solution(hp.problem)
    n = hp.number
    mdparse("The solution opens when every part is correct. If you are stuck, try `hint(p$n)`, or work a similar " *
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
practice(hp::HomeworkProblem; seed::Integer=rand(UInt16)) = problem(hp.problem.id; seed)

# Problem texts refer to the problem as `p`; in a homework it is `p1`, `p2`, …
rename(hp::HomeworkProblem, s) = replace(s, r"\bp(?=[;)])" => "p$(hp.number)")

# ───────── display ─────────

answer_kind(a::Numeric) = a.value isa Quantity && unit(a.value) != NoUnits ? "with units, like `u\"$(unitcode(a.value))\"`" : "a plain number"
"The unit of a value, as it is typed in a `u\"…\"` string."
unitcode(v) = replace(string(unit(v)), " " => "*")
answer_kind(a::Choice) = "one of " * optlist(a)
howto(hp) = "Answers: " * join(("`$k` ($(answer_kind(a)))" for (k, a) in hp.problem.answers), "; ") * "."

function markdown(hp::HomeworkProblem)
    p, n = hp.problem, hp.number
    io = IOBuffer()
    println(io, "### Problem $n: ", p.title, "\n")
    println(io, rename(hp, p.statement), "\n")
    p.figure === nothing || println(io, figure_markdown(p.figure), "\n")
    println(io, "- **Submit:** `", replace(asking(p), "check(p;" => "check(p$n;"), "`")
    println(io, replace(howto(hp), "Answers:" => "- **Answers:**"; count=1))
    p.netlist === nothing || println(io, "- **Simulate:** `netlist(p$n)` gives the circuit's SPICE netlist")
    println(io, "- **Help:** `hint(p$n)` for one hint at a time, `practice(p$n)` for a similar problem with a worked solution")
    issolved(hp) && print(io, "- **Status:** already solved ✅")
    String(take!(io))
end
Base.show(io::IO, ::MIME"text/markdown", hp::HomeworkProblem) = print(io, markdown(hp))
Base.show(io::IO, ::MIME"text/plain", hp::HomeworkProblem) = print(io, mdparse(markdown(hp)))
Base.show(io::IO, hp::HomeworkProblem) = print(io, "HomeworkProblem($(hp.homework.name) #$(hp.number), :$(hp.problem.id))")

function Base.show(io::IO, ::MIME"text/markdown", hw::Homework)
    print(io, "**$(hw.name)** for **$(hw.anumber)**: $(length(hw)) problems, numbered `p1` to `p$(length(hw))`.\n\n")
    hw.file === nothing || print(io, "- Your progress is saved in `$(basename(hw.file))`, in the same folder as this notebook.\n")
    isempty(hw.server) || print(io, "- Each submission is reported to `$(serverhost(hw))`: your A-number, the problem, its seed, the date and time, and whether it was correct.\n")
end
Base.show(io::IO, ::MIME"text/plain", hw::Homework) = print(io, mdparse(sprint(show, MIME"text/markdown"(), hw)))
Base.show(io::IO, hw::Homework) = print(io, "Homework($(hw.name), $(hw.anumber), $(length(hw)) problems)")
serverhost(hw) = String(split(replace(hw.server, r"^https?://" => ""), '/')[1])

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
the grade book.
"""
function scores(hw::Homework)
    isempty(hw.outbox) || timedwait(() -> isempty(hw.outbox), 6.0; pollint=0.1) == :ok || send_reports(hw)
    pts = sum(length(progress(p).solved) / nparts(p) for p in hw; init=0.0)
    Scores(hw, count(p -> progress(p).attempts > 0, hw.problems), count(issolved, hw.problems), length(hw),
           pts, 100pts / max(length(hw), 1), Dates.format(now(), dateformat"yyyy-mm-dd HH:MM"))
end

function Base.show(io::IO, ::MIME"text/markdown", s::Scores)
    hw = s.homework
    println(io, "### $(hw.name) scores for $(hw.anumber)\n")
    println(io, "| Problem | Title | Attempts | Parts correct | Status | Points |")
    println(io, "|--:|:--|--:|--:|:--|--:|")
    for p in hw
        pr = progress(p)
        st = issolved(p) ? "✅ solved" : pr.attempts == 0 ? "not attempted" : isempty(pr.solved) ? "❌ not yet" : "partly solved"
        println(io, "| $(p.number) | $(p.problem.title) | $(pr.attempts) | $(length(pr.solved)) of $(nparts(p)) | $st | $(round(length(pr.solved) / nparts(p); digits=2)) |")
    end
    println(io, "| | **Total** | **$(sum(progress(p).attempts for p in hw))** | **$(sum(length(progress(p).solved) for p in hw)) of $(sum(nparts, hw.problems))** | **$(s.solved) of $(s.problems) solved** | **$(round(s.points; digits=2)) of $(s.problems)** |\n")
    println(io, "**Score: $(round(s.percent; digits=1))%** ($(s.attempted) of $(s.problems) problems attempted, $(s.solved) solved), $(s.time).")
    if !isempty(hw.server)
        n = length(hw.outbox)
        print(io, "\nSubmissions reported to the server: $(hw.reported)." *
                  (n == 0 ? "" : " Waiting to be sent: $n. They are saved, and will go out the next time you check an answer or run this cell while online."))
    end
end
Base.show(io::IO, ::MIME"text/plain", s::Scores) = print(io, mdparse(sprint(show, MIME"text/markdown"(), s)))

# ───────── reporting to a server ─────────

"""
    report_message(p)

What a submission sends to the server, as a flat dictionary: `anumber`, `term`, `homework`,
`problem` (its id), `number`, `seed`, `time` (UTC), `attempt`, `parts_correct`, `parts`,
`correct` (all parts), and `event`, an id that lets the server ignore repeats. The answers
themselves are not sent.
"""
function report_message(hp::HomeworkProblem)
    hw, p, pr = hp.homework, hp.problem, progress(hp)
    t = timestamp()
    m = Dict{String,Any}("anumber" => hw.anumber, "term" => hw.term, "homework" => hw.name, "problem" => string(p.id),
        "number" => hp.number, "seed" => Int(p.seed), "time" => t, "attempt" => pr.attempts,
        "parts_correct" => length(pr.solved), "parts" => nparts(hp), "correct" => issolved(hp))
    m["event"] = bytes2hex(sha256(join((hw.anumber, hw.term, hw.name, p.id, pr.attempts, t, last(pr.tried)), "/")))[1:24]
    m
end

jsonvalue(x::Bool) = string(x)
jsonvalue(x::Integer) = string(x)
jsonvalue(x::AbstractString) = "\"" * escape_string(x) * "\""        # ASCII only: ids, names and dates
json(m::AbstractDict) = "{" * join(("\"$k\":$(jsonvalue(m[k]))" for k in sort!(collect(keys(m)))), ",") * "}"

"POST `body` to `url` and return the HTTP status, or 0 if the server can't be reached."
function post_json(url, body)
    r = Downloads.request(url; method="POST", input=IOBuffer(body), output=devnull, timeout=5, throw=false,
                          headers=["Content-Type" => "application/json", "User-Agent" => "MicroelectronicsProblems.jl"])
    r isa Downloads.Response ? r.status : 0
end

"Send the waiting reports, oldest first. Whatever doesn't go through stays saved for next time."
function send_reports(hw::Homework)
    trylock(hw.lock) || return
    try
        while !isempty(hw.outbox)
            m = first(hw.outbox)
            status = try hw.send(hw.server, json(m)) catch; 0 end
            if 200 <= status < 300
                hw.reported += 1
            elseif !(status in (400, 422))      # those mean the server will never accept this message
                break
            end
            popfirst!(hw.outbox)
        end
        save_progress(hw)
    finally
        unlock(hw.lock)
    end
    nothing
end
