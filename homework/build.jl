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

# The packages the notebooks load, and the oldest versions that will do.
const NEEDED = ["MicroelectronicsProblems" => v"0.3", "Microelectronics" => v"1.5"]
const REGISTRY = ("LEFT_registry", "https://github.com/cjwinstead/LEFT_registry")

# Runs before any package is loaded, so it uses only what comes with Julia.
const PACKAGE_CELL = """
# Checks for the course packages, and installs any that are missing or out of date.
# This takes a moment when they are ready. Installing them can take 10 minutes or more.
import Pkg
VERSION >= v"1.10.10" || error("this course needs Julia 1.10.10 or later, and this is Julia \$VERSION")
let needed = [$(join(("$(repr(n)) => $(repr(v))" for (n, v) in NEEDED), ", "))]
    have = Dict(p.name => p.version for p in values(Pkg.dependencies()))
    ready(name, oldest) = Base.find_package(name) !== nothing && something(get(have, name, nothing), v"0") >= oldest
    todo = [name => oldest for (name, oldest) in needed if !ready(name, oldest)]
    if isempty(todo)
        println("The course packages are ready.")
    else
        println("Installing ", join(first.(todo), " and "), ". Please leave the notebook open until this finishes.")
        loaded = any(m -> string(nameof(m)) in first.(todo), values(Base.loaded_modules))
        try
            registries = [r.name for r in Pkg.Registry.reachable_registries()]
            "General" in registries || Pkg.Registry.add("General")
            "$(REGISTRY[1])" in registries ? Pkg.Registry.update("$(REGISTRY[1])") :
                Pkg.Registry.add(Pkg.RegistrySpec(url="$(REGISTRY[2])"))
            Pkg.add([Pkg.PackageSpec(name=name, version="\$(v.major).\$(v.minor)-\$(v.major)") for (name, v) in todo])
        catch
            println("\\nThe installation didn't finish. Check your internet connection and run this cell again. ",
                    "If it still fails, send your instructor the error message below.")
            rethrow()
        end
        println("\\nThe course packages are ready.", loaded ? " Now restart the kernel, then run this cell again." : "")
    end
end"""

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

        1. Run the first code cell. It checks for the course packages and installs them if this computer doesn't have them.
        2. In the cell after it, replace `A00000000` with your own A-number, then run that cell. Your A-number sets the numbers in your problems, so they differ from everyone else's.
        3. Run each problem's cell to see it. Use the work cell for your calculations, and add as many cells as you like.
        4. Fill in the `check` cell by replacing each `missing`, then run it. You find out at once what is right, and you can try again as often as you need. You can do one part at a time.
        5. At the end, run the last two cells, save the notebook, and hand it in.

        Give answers **with units** when the cell says so, like `2.2u"kΩ"` or `15u"μA"`. Any matching unit works. To type Ω, enter `\\Omega` and press Tab; for μ, enter `\\mu` and press Tab. Pick options with a colon, like `:linear`.

        Stuck? `hint(p1)` gives one hint at a time, and `practice(p1)` makes a similar problem whose `solution` you can read. Your own problem's solution opens when you solve it.

        **Your work is logged.** The point of these problems is the practice you get by working them, so this notebook records when you open each problem, run calculations, ask for hints and check answers. Your instructor sees that log when you hand the notebook in, and you can see it at the bottom. Wrong answers and hints don't lower your score. If you work on paper, that's fine: type your main calculations into the work cells too.
        """),
        code("packages", PACKAGE_CELL),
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
