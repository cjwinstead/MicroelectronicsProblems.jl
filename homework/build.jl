# Builds the homework notebooks from schedule.toml:
#
#     julia --project=homework homework/build.jl [output folder]
#
# (Before the first time:
#     julia --project=homework -e 'using Pkg; Pkg.develop(path="."); Pkg.instantiate()')

using MicroelectronicsProblems, TOML, Dates
const MP = MicroelectronicsProblems

const HERE = @__DIR__
const CONF = TOML.parsefile(joinpath(HERE, "schedule.toml"))
const OUT = isempty(ARGS) ? joinpath(HERE, "notebooks") : ARGS[1]

# ───────── a minimal .ipynb writer ─────────
quoted(s) = "\"" * replace(s, "\\" => "\\\\", "\"" => "\\\"", "\n" => "\\n", "\t" => "\\t") * "\""
function lines(s)
    ls = split(chomp(s), '\n')
    "[" * join((quoted(i < length(ls) ? l * "\n" : l) for (i, l) in enumerate(ls)), ", ") * "]"
end
md(id, s) = """{"cell_type": "markdown", "id": "$id", "metadata": {}, "source": $(lines(s))}"""
code(id, s) = """{"cell_type": "code", "execution_count": null, "id": "$id", "metadata": {}, "outputs": [], "source": $(lines(s))}"""
notebook(title, cells) = """
{
 "cells": [
  $(join(cells, ",\n  "))
 ],
 "metadata": {
  "kernelspec": {"display_name": "Julia 1.10", "language": "julia", "name": "julia-1.10"},
  "language_info": {"file_extension": ".jl", "mimetype": "application/julia", "name": "julia"},
  "title": $(quoted(title))
 },
 "nbformat": 4,
 "nbformat_minor": 5
}
"""

# ───────── the cells ─────────
answer_note(a::Numeric) = MP.unit(a.value) == MP.NoUnits ? "a plain number" : "with units, such as 1.0u\"$(MP.unitcode(a.value))\""
answer_note(a::Choice) = join((":$o" for o in a.options), " or ")

function check_cell(n, id)
    ans = problem(id; seed=1).answers
    w = maximum(length(string(k)) for (k, _) in ans)
    "check(p$n;\n" * join(("    $(rpad(k, w)) = missing,   # $(answer_note(a))" for (k, a) in ans), "\n") * "\n)"
end

daystr(d) = Dates.format(d, dateformat"E, U d")

function build(h, conf)
    days = Date.(h["days"]); ids = Symbol.(h["problems"]); name = h["name"]
    length(days) == length(ids) || error("$name: $(length(days)) days for $(length(ids)) problems")
    title = "Homework $(parse(Int, match(r"\d+", name).match)): $(h["title"])"
    span = "$(Dates.format(first(days), dateformat"U d")) to $(Dates.format(last(days), dateformat"U d, yyyy"))"
    cells = [
        md("intro", """
        # $title

        $(conf["course"]), $span. About one problem per class day.

        **Reading:** $(h["reading"]).$(haskey(h, "note") ? "\n\n**Notation:** " * h["note"] : "")

        ## How this works

        1. In the next cell, replace `A00000000` with your own A-number, then run the cell. Your A-number sets the numbers in your problems, so they differ from everyone else's.
        2. Run each problem's cell to see it. Use the work cell for your calculations, and add as many cells as you like.
        3. Fill in the `check` cell by replacing each `missing`, then run it. You find out at once what is right, and you can try again as often as you need. You can do one part at a time.
        4. At the end, run the last two cells, save the notebook, and hand it in.

        Give answers **with units** when the cell says so, like `2.2u"kΩ"` or `15u"μA"`. Any matching unit works. To type Ω, enter `\\Omega` and press Tab; for μ, enter `\\mu` and press Tab. Pick options with a colon, like `:linear`.

        Stuck? `hint(p1)` gives one hint at a time, and `practice(p1)` makes a similar problem whose `solution` you can read. Your own problem's solution opens when you solve it.

        **Your work is logged.** The point of these problems is the practice you get by working them, so this notebook records when you open each problem, run calculations, ask for hints and check answers. Your instructor sees that log when you hand the notebook in, and you can see it at the bottom. Wrong answers and hints don't lower your score. If you work on paper, that's fine: type your main calculations into the work cells too.
        """),
        code("setup", """
        ANUMBER = "A00000000"      # replace this with your own A-number

        using MicroelectronicsProblems, Microelectronics
        hw = homework("$name", [$(join((":$i" for i in ids), ", "))];
                      anumber=ANUMBER, term="$(conf["term"])")"""),
    ]
    for (n, (id, day)) in enumerate(zip(ids, days))
        push!(cells, md("p$n-day", "## $(daystr(day))"), code("p$n-problem", "p$n = hw[$n]"),
              code("p$n-work", "# Your work for problem $n\n"), code("p$n-check", check_cell(n, id)))
    end
    push!(cells, md("scores-heading", "## Scores\n\nRun these last two cells when you finish, then **save the notebook** and hand it in."), code("scores", "scores(hw)"),
          code("activity", "activity(hw)"))
    file = joinpath(OUT, "$(name)_$(replace(lowercase(h["title"]), r"[^a-z0-9]+" => "_")).ipynb")
    write(file, notebook(title, cells))
    println("  ", basename(file), "  (", length(ids), " problems)")
end

mkpath(OUT)
foreach(h -> build(h, CONF), CONF["homework"])
println("$(sum(length(h["problems"]) for h in CONF["homework"])) problems in $(length(CONF["homework"])) notebooks, in $OUT")
