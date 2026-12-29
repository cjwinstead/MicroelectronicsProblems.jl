"""
    MicroelectronicsProblems

Randomized practice problems for a microelectronics course, for self-study notebooks with
immediate feedback.

```julia
using MicroelectronicsProblems
topics()                          # what's available
catalog(:junctions)               # the problems in one topic
p = problem(:depletion_width)     # a new random instance (shows the statement)
check(p; W=0.52u"μm", Emax=3e4u"V/cm")
hint(p); solution(p)
p = practice(:mosfet_dc)          # a random problem from a topic
load_netlist(netlist(p)); simulate(:op)   # circuit problems: check by simulation
```

Each problem is reproducible from its seed: `problem(:depletion_width; seed=42)`.
"""
module MicroelectronicsProblems

using Random, Markdown, Base64, Logging, Dates, SHA, TOML
using StableRNGs
using Unitful
using TidyUnits                      # tidy, show_tidy_units and @results, shared with Microelectronics
using TidyUnits: tidystring, unitstr
using SchematicSVG

export Problem, Numeric, Choice
export topics, catalog, problem, practice, check, hint, solution, answers, netlist, figure, sigmoid_fet_subckt, tanh_pair_subckt
export homework, Homework, HomeworkProblem, scores, activity, homework_seed, review_homework
export assignment, tidy, show_tidy_units, @results
export @u_str, uconvert, ustrip, unit

include("format.jl")
include("materials.jl")
include("core.jl")
include("describe.jl")
include("activity.jl")
include("homework.jl")
include("workspace.jl")
include("topics/amplifier_models.jl")
include("topics/frequency_response.jl")
include("topics/carriers.jl")
include("topics/transport.jl")
include("topics/junctions.jl")
include("topics/diodes.jl")
include("topics/diode_circuits.jl")
include("topics/memristors.jl")
include("topics/photonics.jl")
include("topics/mosfet_models.jl")
include("topics/mosfet_dc.jl")
include("topics/mosfet_circuits.jl")
include("topics/amplifiers.jl")
include("topics/amplifier_stages.jl")
include("topics/bjts.jl")
include("topics/abstract_devices.jl")
include("topics/differential.jl")
include("topics/opamps.jl")
include("topics/opamp_circuits.jl")
include("topics/optoelectronics.jl")
include("topics/memory.jl")

end
