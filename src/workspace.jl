# ───────────────────────── one problem at a time ─────────────────────────
# Every cell of a notebook shares the same variables, so R1 from one problem could slip into
# another. In a homework notebook each problem has its own: running `p2 = hw[2]` puts away the
# variables of the problem before it, and running `p1 = hw[1]` again brings its own back.

"What a variable holds while its problem is put away. Using it in a calculation is an error."
struct VariableFromAnotherProblem
    name::Symbol
    problem::Int
end
Base.show(io::IO, v::VariableFromAnotherProblem) =
    print(io, "`$(v.name)` belongs to ", v.problem == 0 ? "a cell you ran before opening a problem" : "problem $(v.problem)",
          ". Give it a value here if this problem needs it, or run this problem's work cells again.")

"Variables in `m` that belong to the student: not functions, constants, or the notebook's own names."
function student_variables(m::Module, keep)
    filter(names(m; all=true)) do n
        s = string(n)
        (n in keep || startswith(s, r"[#_]") || s in ("ans", "In", "Out", "err") || occursin(r"^p\d+$", s)) && return false
        (isdefined(m, n) && !isconst(m, n)) || return false
        v = getglobal(m, n)
        !(v isa Union{Function,Module,Type,Problem,HomeworkProblem,Homework,Assignment})
    end
end

mutable struct Workspace
    mod::Module
    keep::Set{Symbol}                          # names that were there before the homework started
    current::Int                               # the open problem (0 = none yet)
    away::Dict{Int,Dict{Symbol,Any}}
end
Workspace(m::Module) = Workspace(m, Set(names(m; all=true)), 0, Dict())

"Switch to the variables of problem `n`."
function switch!(w::Workspace, n::Int)
    n == w.current && return
    mine = get(w.away, n, Dict{Symbol,Any}())
    put = Dict{Symbol,Any}()
    for v in student_variables(w.mod, w.keep)
        x = getglobal(w.mod, v)
        x isa VariableFromAnotherProblem || (put[v] = x)
        haskey(mine, v) || x isa VariableFromAnotherProblem || try
            setglobal!(w.mod, v, VariableFromAnotherProblem(v, w.current))
        catch                                  # a variable with a declared type keeps its value
        end
    end
    w.away[w.current] = put
    for (v, x) in mine
        try setglobal!(w.mod, v, x) catch end
    end
    w.current = n
    nothing
end

"Explain a variable from another problem, where Julia would only say \"no method matching\"."
function explain_other_problem(io, err, argtypes, kwargs)
    T = argtypes isa Tuple || argtypes isa AbstractVector ? argtypes : argtypes.parameters
    any(t -> t === VariableFromAnotherProblem, T) || return
    print(io, "\n\nOne of the variables here was set in another problem. Give it a value for this problem, ",
          "or, if you already did, run this problem's work cells again.")
end
__init__() = Base.Experimental.register_error_hint(explain_other_problem, MethodError)
