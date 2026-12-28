# ───────────────────────── the activity log ─────────────────────────
# A homework set keeps a log of the work done on it: when each problem was opened, which
# calculations were run, the hints asked for, and every answer tried. Students see it at the
# bottom of the notebook, and `review_homework` summarizes a folder of notebooks.
#
# The log shows how the work went. It can't prove who did it: it lives on the student's
# computer, and someone who works on paper leaves a short one.

"Pauses longer than this are breaks: they don't count as working time."
const BREAK = Minute(30)

struct Event
    time::DateTime                # local time
    what::Symbol                  # :start :open :work :hint :practice :slip :check :solution :lookup
    id::Symbol                    # the problem, or :none
    note::String
end
eventstring(e::Event) = join((Dates.format(e.time, dateformat"yyyy-mm-ddTHH:MM:SS"), e.what, e.id, e.note), "|")
function Event(s::AbstractString)
    t, what, id, note = split(s, "|"; limit=4)
    Event(DateTime(t, dateformat"yyyy-mm-ddTHH:MM:SS"), Symbol(what), Symbol(id), note)
end

localtime() = floor(now(), Second)
"Add an event to the log. With `once`, only if the same one isn't there yet."
function log!(hw, what::Symbol, id::Symbol=:none, note=""; once=false)
    note = first(replace(string(note), '\n' => ' '), 300)
    once && any(e -> e.what == what && e.id == id && e.note == note, hw.log) && return
    push!(hw.log, Event(localtime(), what, id, note))
    save_progress(hw)
end

# ───────── the calculations a student runs ─────────

"The part of a cell that is the student's own work: no comments, and none of the homework's own calls."
function own_work(code)
    c = replace(code, r"#=.*?=#"s => "", r"#[^\n]*" => "")
    m = match(r"\bcheck\s*\(", c)                       # calculations above a `check` still count
    m === nothing || (c = c[1:prevind(c, m.offset)])
    c = replace(c, r"^\s*(\w+\s*=\s*)?(hw\[\d+\]|(hint|solution|practice|scores|activity|figure|netlist)\([^\n]*\))\s*;?\s*$"m => "",
                r"^\s*(p\d+|q|hw)\s*;?\s*$"m => "", r"^\s*using [^\n]*$"m => "")
    occursin(r"\b(homework|assignment)\s*\(|\bPkg\.", c) ? "" : join(split(c), " ")
end
"Code that reads answers out of the package."
const LOOKUP = r"\.problem\b|\.answers\b|\bhomework_seed\b|\bCATALOG\b"

function log_cell!(hw, code)
    occursin(LOOKUP, code) && log!(hw, :lookup, :none, first(join(split(code), " "), 120); once=true)
    c = own_work(code)
    isempty(c) || log!(hw, :work, :none, bytes2hex(sha256(c))[1:10]; once=true)     # running a cell again isn't new work
    nothing
end

const ACTIVE = Ref{Any}(nothing)      # the homework set that cells are logged to
const WATCHING = Ref(false)

"In Jupyter, log each cell as it runs. Returns whether that is possible here."
function watch_cells!(hw)
    ACTIVE[] = hw
    WATCHING[] && return true
    try
        i = findfirst(m -> nameof(m) == :IJulia, Base.loaded_modules)
        i === nothing && return false
        J = Base.loaded_modules[i]
        isdefined(J, :inited) && !Base.invokelatest(getproperty, J, :inited) && return false
        Base.invokelatest(J.push_preexecute_hook, () -> begin
            try
                cells = Base.invokelatest(getproperty, J, :In)
                ACTIVE[] === nothing || isempty(cells) || log_cell!(ACTIVE[], cells[maximum(keys(cells))])
            catch                                       # the log must never break a student's cell
            end
        end)
        WATCHING[] = true
    catch
        false
    end
end

# ───────── what the log says ─────────

"Working time between events, in minutes: pauses up to $(BREAK) count, longer ones don't."
worktime(events) = sum((b.time - a.time for (a, b) in zip(events, Iterators.drop(events, 1)) if b.time - a.time <= BREAK); init=Millisecond(0)) / Minute(1)

"""
Minutes worked and different calculations run for each problem. Everything between one
submission and the next belongs to the problem submitted.
"""
function effort(events)
    out = Dict{Symbol,@NamedTuple{minutes::Float64, cells::Int}}()
    from = 1
    for (i, e) in enumerate(events)
        e.what == :check || continue
        old = get(out, e.id, (minutes=0.0, cells=0))
        out[e.id] = (minutes=old.minutes + worktime(events[from:i]), cells=old.cells + count(x -> x.what == :work, events[from:i]))
        from = i
    end
    out
end

"Totals of a log: sessions, days, minutes, calculations, hints, and so on."
function totals(events)
    n(w) = count(e -> e.what == w, events)
    breaks = count(((a, b),) -> b.time - a.time > BREAK, zip(events, Iterators.drop(events, 1)))
    # cells can only be counted in Jupyter; elsewhere say "unknown" instead of 0
    seen = any(e -> e.what == :start && e.note == "jupyter", events)
    (sessions=isempty(events) ? 0 : breaks + 1, days=length(unique(Date(e.time) for e in events)), minutes=worktime(events),
     cells=seen ? n(:work) : missing, hints=n(:hint), practice=n(:practice), lookups=n(:lookup))
end
showmin(m) = m < 1 ? "under 1" : string(round(Int, m))
plural(n, s) = "$n $s$(n == 1 ? "" : "s")"
function activity_line(events)
    t = totals(events)
    "$(plural(t.sessions, "session")) on $(plural(t.days, "day")), $(t.minutes < 1 ? "under 1 minute" : plural(round(Int, t.minutes), "minute")) of work, " *
        (t.cells === missing ? "" : "$(plural(t.cells, "different calculation")), ") * "$(plural(t.hints, "hint")), $(plural(t.practice, "practice problem"))"
end

# ───────── the log as the student sees it ─────────

"The result of [`activity`](@ref): it displays as a table."
struct Activity
    homework::Any
    events::Vector{Event}
end

"""
    activity(hw)

The activity log of a homework set: when you opened each problem, ran calculations, asked for
hints, and which answers you tried.
"""
activity(hw) = Activity(hw, copy(hw.log))

const EVENT_WORDS = Dict(:start => "Started the notebook", :open => "Opened the problem", :hint => "Asked for a hint", :practice => "Made a practice problem",
    :slip => "Answer not counted", :check => "Submitted", :solution => "Read the solution", :lookup => "Read values out of the package")

function Base.show(io::IO, ::MIME"text/markdown", a::Activity)
    hw = a.homework
    println(io, "### $(hw.name) activity log for $(hw.anumber)\n")
    isempty(a.events) && return print(io, "Nothing yet.")
    println(io, "Summary: ", activity_line(a.events), ". Breaks longer than $(BREAK.value) minutes don't count as work.\n")
    println(io, "| Date | Time | Problem | Activity |\n|:--|:--|:--|:--|")
    num = Dict(p.problem.id => "$(p.number)" for p in hw.problems)
    day = nothing; i = 1
    while i <= length(a.events)
        e = a.events[i]; j = i
        if e.what == :work                                  # one line for a run of calculations
            while j < length(a.events) && a.events[j+1].what == :work && a.events[j+1].time - a.events[j].time <= BREAK
                j += 1
            end
            words = "Ran $(plural(j - i + 1, "calculation"))"
        else
            words = EVENT_WORDS[e.what] * (e.note in ("", "jupyter", "other") ? "" : ": " * replace(e.note, "|" => "/", r"([\\`*_\[\]<>$])" => s"\\\1"))
        end
        hm(t) = Dates.format(t, dateformat"HH:MM")
        t1, t2 = hm(e.time), hm(a.events[j].time)
        d = Date(e.time)
        println(io, "| $(d == day ? "" : Dates.format(d, dateformat"yyyy-mm-dd")) | $(t1 == t2 ? t1 : "$t1 to $t2") | $(get(num, e.id, "")) | $words |")
        day = d; i = j + 1
    end
end
Base.show(io::IO, ::MIME"text/plain", a::Activity) = print(io, mdparse(sprint(show, MIME"text/markdown"(), a)))

# ───────── the log inside a saved notebook ─────────
# The score table carries the whole record in a Markdown comment, which Jupyter saves with the
# notebook but doesn't display.

embed(d::AbstractDict) = "<!-- homework-log:" * base64encode(io -> TOML.print(io, d; sorted=true)) * " -->"

"Every homework record in a notebook file, in order."
function embedded_records(file)
    out = Dict{String,Any}[]
    for m in eachmatch(r"<!-- homework-log:([A-Za-z0-9+/=]+) -->", read(file, String))
        try
            push!(out, TOML.parse(String(base64decode(m[1]))))
        catch
        end
    end
    out
end

# ───────── for the instructor ─────────

"One notebook in a [`review_homework`](@ref) table."
struct ReviewRow
    file::String
    anumber::String
    homework::String
    percent::Float64
    solved::Int
    problems::Int
    attempts::Int
    firsttry::Int
    minutes::Float64
    sessions::Int
    cells::Union{Missing,Int}
    hints::Int
    notes::Vector{String}
end

"The result of [`review_homework`](@ref): it displays as a table, and `rows` holds the data."
struct Review
    rows::Vector{ReviewRow}
end

function review_record(file, d)
    ev = Event[]
    for s in get(d, "log", String[])
        try; push!(ev, Event(s)); catch; end
    end
    t = totals(ev); probs = get(d, "problem", Dict())
    checks(id) = [e for e in ev if e.what == :check && e.id == Symbol(id)]
    issolved(p) = !isempty(p["solved"]) && length(p["solved"]) == get(p, "parts", 0)
    solved = [id for (id, p) in probs if issolved(p)]
    first_try = count(id -> probs[id]["attempts"] == 1, solved)
    eff = effort(ev)
    notes = String[]
    # Reasons to talk to a student. None of them is proof of anything.
    k = length(solved)
    k >= 2 && t.minutes < 2k && push!(notes, "$k problems solved in $(t.minutes < 1.5 ? "about a minute or less" : showmin(t.minutes) * " minutes")")
    if t.cells !== missing && k >= 2
        bare = count(id -> get(eff, Symbol(id), (minutes=0.0, cells=0)).cells == 0, solved)
        2bare > k && push!(notes, "no calculations in the notebook before $bare of $k solved problems")
    end
    t.lookups > 0 && push!(notes, "code that reads values out of the package")
    any(id -> probs[id]["attempts"] != length(checks(id)), keys(probs)) && push!(notes, "the log and the attempt counts disagree")
    ids = get(d, "assigned", String[])
    get(d, "key", "") == assignment_key(d["homework"], get(d, "term", ""), ids) || push!(notes, "the list of problems isn't the one in the original notebook")
    pct = isempty(probs) ? 0.0 : 100 * sum(length(p["solved"]) / max(get(p, "parts", 1), 1) for p in values(probs)) / length(probs)
    ReviewRow(file, d["anumber"], d["homework"], pct, k, length(probs), sum(p["attempts"] for p in values(probs); init=0), first_try,
              t.minutes, t.sessions, t.cells, t.hints, notes)
end

"""
    review_homework(folder; csv=nothing)

Summarize the notebooks that students handed in: scores for the grade book, and how the work
went according to each activity log. Looks in `folder` and everything under it. With
`csv="summary.csv"` the table is also saved as a file for a spreadsheet.

The "worth a look" column lists things like many problems solved within a few minutes. They are
reasons to ask a student how they worked, and not proof: a student who works on paper and types
the answers in at the end also has a short log.
"""
function review_homework(folder; csv=nothing)
    isdir(folder) || throw(ArgumentError("there is no folder \"$folder\""))
    rows = ReviewRow[]; keyof = Dict{String,String}()
    for (dir, _, files) in walkdir(folder), f in sort(files)
        (endswith(f, ".ipynb") && !occursin(".ipynb_checkpoints", dir)) || continue
        path = joinpath(dir, f); name = relpath(path, folder)
        rec = embedded_records(path)
        row = try
            isempty(rec) ? nothing : review_record(name, last(rec))
        catch
            nothing
        end
        row === nothing || (keyof[name] = get(last(rec), "key", ""))
        push!(rows, row === nothing ? ReviewRow(name, "?", "?", 0.0, 0, 0, 0, 0, 0.0, 0, missing, 0, ["no activity log: the score cell wasn't run, or the notebook wasn't saved afterwards"]) : row)
    end
    for r in rows
        r.anumber != "?" && count(x -> (x.anumber, x.homework) == (r.anumber, r.homework), rows) > 1 && push!(r.notes, "more than one notebook with this A-number")
    end
    # someone who changes the list of problems and its key together still differs from the class
    for name in unique(r.homework for r in rows if haskey(keyof, r.file))
        these = [r for r in rows if r.homework == name && haskey(keyof, r.file)]
        n(k) = count(r -> keyof[r.file] == k, these)
        usual = argmax(n, sort!(unique(keyof[r.file] for r in these)))
        2n(usual) > length(these) || continue
        for r in these
            keyof[r.file] == usual || any(contains("list of problems"), r.notes) || push!(r.notes, "the list of problems differs from the rest of the class")
        end
    end
    sort!(rows; by=r -> (r.homework, r.anumber, r.file))
    csv === nothing || write_csv(csv, rows)
    Review(rows)
end

function write_csv(file, rows)
    q(x) = (s = x === missing ? "" : string(x); occursin(r"[\",\n]", s) ? "\"" * replace(s, "\"" => "\"\"") * "\"" : s)
    open(file, "w") do io
        println(io, "homework,anumber,percent,solved,problems,attempts,solved_first_try,minutes,sessions,calculations,hints,worth_a_look,file")
        for r in rows
            println(io, join(q.((r.homework, r.anumber, round(r.percent; digits=1), r.solved, r.problems, r.attempts, r.firsttry,
                                 round(r.minutes; digits=1), r.sessions, r.cells, r.hints, join(r.notes, "; "), r.file)), ","))
        end
    end
end

function Base.show(io::IO, ::MIME"text/markdown", v::Review)
    isempty(v.rows) && return print(io, "No notebooks found.")
    println(io, "| Homework | A-number | Score | Solved | First try | Attempts | Minutes | Sessions | Calculations | Hints | Worth a look |")
    println(io, "|:--|:--|--:|--:|--:|--:|--:|--:|--:|--:|:--|")
    esc(s) = replace(s, r"([_*|])" => s"\\\1")
    for r in v.rows
        who = r.anumber == "?" ? esc(r.file) : r.anumber
        println(io, "| $(r.homework) | $who | $(round(r.percent; digits=1))% | $(r.solved) of $(r.problems) | $(r.firsttry) | $(r.attempts) | $(showmin(r.minutes)) | $(r.sessions) | $(r.cells === missing ? "unknown" : r.cells) | $(r.hints) | $(join(r.notes, "; ")) |")
    end
    print(io, "\nThe last column gives reasons to ask how a student worked. None of them is proof.")
end
Base.show(io::IO, ::MIME"text/plain", v::Review) = print(io, mdparse(sprint(show, MIME"text/markdown"(), v)))
Base.show(io::IO, v::Review) = print(io, "Review of $(length(v.rows)) notebooks")
