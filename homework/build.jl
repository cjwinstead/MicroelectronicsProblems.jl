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
# Cells are locked unless students are meant to change them. (Jupyter won't edit or delete a locked
# cell. Other programs may, so the list of problems is also checked when it runs.)
meta(open) = open ? """{"deletable": false}""" : """{"deletable": false, "editable": false}"""
md(id, s) = """{"cell_type": "markdown", "id": "$id", "metadata": $(meta(false)), "source": $(lines(s))}"""
code(id, s; open=false) = """{"cell_type": "code", "execution_count": null, "id": "$id", "metadata": $(meta(open)), "outputs": [], "source": $(lines(s))}"""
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
answer_note(a::Choice) = "pick one: " * join((":$o" for o in a.options), ", ", " or ")

function check_cell(n, id)
    ans = problem(id; seed=1).answers
    w = maximum(length(string(k)) for (k, _) in ans)
    "check(p$n;\n" * join(("    $(rpad(k, w)) = missing,   # $(answer_note(a))" for (k, a) in ans), "\n") * "\n)"
end

# The packages the notebooks load, and the oldest versions that will do.
const NEEDED = ["MicroelectronicsProblems" => v"0.3.1-"]        # the final "-" lets a development version count
const REGISTRY = ("LEFT_registry", "https://github.com/cjwinstead/LEFT_registry")

# Runs before any package is loaded, so it uses only what comes with Julia.
const PACKAGE_CELL = """
# Checks for the course packages, and installs any that are missing or out of date.
# This takes a moment when they are ready. Installing them can take several minutes.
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
            Pkg.add([Pkg.PackageSpec(name=name, version="\$(v.major).\$(v.minor).\$(v.patch)-\$(v.major)") for (name, v) in todo])
        catch
            println("\\nThe installation didn't finish. Check your internet connection and run this cell again. ",
                    "If it still fails, send your instructor the error message below.")
            rethrow()
        end
        println("\\nThe course packages are ready.", loaded ? " Now restart the kernel, then run this cell again." : "")
    end
end
using MicroelectronicsProblems"""

# The reading list links to the web edition of the textbook, if schedule.toml says where it is.
function reading(h, conf)
    book = rstrip(get(conf, "book", ""), '/')
    replace(h["reading"], r"\[([^\]]+)\]\(([a-z]+)(#[^)]*)?\)" => m -> begin
        t, page, anchor = match(r"\[([^\]]+)\]\(([a-z]+)(#[^)]*)?\)", m).captures
        isempty(book) ? t : "[$t]($book/$page.html$(something(anchor, "")))"
    end)
end
function guide(conf)
    book = rstrip(get(conf, "book", ""), '/')
    isempty(book) ? "" : "New to Jupyter or Julia? Read [Getting started with Jupyter and Julia]($book/getting_started.html) first. It takes about 15 minutes.\n\n"
end

daystr(d) = Dates.format(d, dateformat"E, U d")

"The first multiple-choice answer in a homework: (problem number, answer name), for the instructions."
function first_example(ids)
    for (n, id) in enumerate(ids), (k, a) in problem(id; seed=1).answers
        a isa Choice && return n, k
    end
    nothing, nothing
end
first_option(ids, n, k) = ":" * string(first(Dict(problem(ids[n]; seed=1).answers)[k].options))

function build(h, conf)
    days = Date.(h["days"]); ids = Symbol.(h["problems"]); name = h["name"]
    length(days) == length(ids) || error("$name: $(length(days)) days for $(length(ids)) problems")
    title = "Homework $(parse(Int, match(r"\d+", name).match)): $(h["title"])"
    span = "$(Dates.format(first(days), dateformat"U d")) to $(Dates.format(last(days), dateformat"U d, yyyy"))"
    term = conf["term"]
    a, b = first_example(ids)
    cells = [
        md("intro", """
        # $title

        $(conf["course"]), $span. About one problem per business day.

        **Reading:** $(reading(h, conf))$(haskey(h, "note") ? "\n\n**Notation:** " * h["note"] : "")

        ## How this works

        $(guide(conf))1. Run the three cells under **Always run these cells first**. In the third one, put in your own A-number. It sets the numbers in your problems, so they differ from everyone else's.
        2. For each problem, run its first cell to see it. Then do your calculations in the work cell below, and add more cells if you like.
        3. Fill in the problem's `check` cell by replacing each `missing`, and run it. You find out at once what is right. You can try again as often as you need, and do one part at a time.
        4. When you are done, run the two cells under **Scores**, save the notebook, and hand it in. You don't need to restart the kernel or run everything again first.

        **Finding your way around:** open the table of contents, the list icon at the left edge of JupyterLab, to jump between problems.

        ## Giving answers

        The answers a problem asks for are listed below it, and again in its `check` cell.

        - **A value with units:** write the number, then the unit in quotes after a `u`, like `2.2u"kΩ"` or `15u"μA"`. Any matching unit works. To type Ω, enter `\\ohm` and press Tab. For μ, enter `\\mu` and press Tab.
        - **A plain number:** for ratios, decibels and degrees, write just the number, like `-12.5`.
        - **A choice:** some questions ask you to pick from a list. The list is printed beside that answer, and each option starts with a colon. Type one in place of `missing`, with its colon$(a === nothing ? ", like `:linear`" : ". For example, in problem $a, change `$b = missing` to `$b = $(first_option(ids, a, b))` if that is your answer").

        ## Calculating

        - Copy the given values from the problem into the work cell yourself, with their units. It is a good way to read a problem closely.
        - Results are shown in ordinary electrical units, such as `2.5 mA`. To see another unit, write `I |> u"μA"`. For a plain number, write `ustrip(u"mA", I)`.
        - `@results I Vout gain=Vout/Vin` shows several values in a table.
        - The schematics are drawn with [SchematicSVG.jl](https://cjwinstead.github.io/SchematicSVG.jl/). For circuit simulation, which you'll use in the labs, see [Microelectronics.jl](https://cjwinstead.github.io/Microelectronics.jl/).

        ## If you are stuck

        - `hint(p1)` gives a hint for problem 1. Run it again for the next hint.
        - `q = practice(p1)` makes a similar problem with different numbers. `solution(q)` shows how that one is worked. You can do this as often as you like.
        - `solution(p1)` shows the worked solution of your own problem 1, but only after you have solved it. Before that, it just says so.

        ## One problem at a time

        Each problem keeps its own variables, so `R1` from one problem can't slip into another. When you run `p2 = hw[2]`, the variables from the problem before are put away. To go back to problem 1, run `p1 = hw[1]` again, and its variables return. **So always start by running the problem's first cell.**

        ## Your work is logged

        The point of these problems is the practice you get by working them, so this notebook records when you open each problem, run calculations, ask for hints and check answers. Your instructor sees that log when you hand the notebook in, and you can see it at the bottom. Wrong answers and hints don't lower your score. If you work on paper, that's fine: type your main calculations into the work cells too.
        """),
        md("setup-heading", """
        ## Always run these cells first

        Run these three cells every time you open this notebook or restart the kernel. Your score and your log are kept, but your variables aren't, so run your work cells again too.
        """),
        code("packages", PACKAGE_CELL),
        code("assignment", """
        # The problems in this homework. This cell is locked. Please don't change it.
        ASSIGNMENT = assignment("$name", term="$term", key="$(MP.assignment_key(name, term, ids))", problems=[
        $(join(("    :$i," for i in ids), "\n"))
        ])"""),
        code("setup", """
        ANUMBER = "A00000000"      # replace this with your own A-number

        hw = homework(ASSIGNMENT; anumber=ANUMBER)"""; open=true),
    ]
    for (n, (id, day)) in enumerate(zip(ids, days))
        push!(cells, md("p$n-day", "## Problem $n: $(MP.CATALOG[id].title)\n\n$(daystr(day))"), code("p$n-problem", "p$n = hw[$n]      # run this first, each time you work on problem $n"),
              code("p$n-work", "# Given values (copy them from the problem, with units)\n\n\n# Calculations\n"; open=true), code("p$n-check", check_cell(n, id); open=true))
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
