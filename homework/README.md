# Homework notebooks

`schedule.toml` lists the homework sets, their dates, readings and problems. `build.jl` turns it
into one Jupyter notebook per week, in `notebooks/`.

```sh
julia --project=homework -e 'using Pkg; Pkg.develop(path="."); Pkg.instantiate()'   # once
julia --project=homework homework/build.jl
```

## Before the first notebook goes out

1. **Release the package.** The first cell of each notebook installs MicroelectronicsProblems
   (0.4.2 or later) from LEFT_registry, so the release has to be registered there. The homework
   doesn't need Microelectronics. Students need Julia
   1.10.10 or later, and Jupyter with IJulia, before they can open a notebook. If a homework needs a
   newer package, raise its version in `NEEDED` in `build.jl` and rebuild.
2. **Settle `term` and the homework names** in `schedule.toml`. They are part of every seed, so
   changing them later gives every student new numbers.
3. **Publish the web edition of the textbook,** with `make publish` in the textbook folder. The reading
   lists and instructions link to the address in `book`, at the top of `schedule.toml`. If it is empty
   there are no links.
4. Rebuild, then try one notebook with a made-up A-number such as `A99999999`.

Fixing a problem's text or tolerance in the package is safe during the term. Changing the order in
which a problem draws its random values gives students new numbers for that problem.

## What students can change

The instructions, the list of problems and the score cells are locked: Jupyter won't edit or delete
them. Other editors may ignore the lock, so the list also has a key. If the list was changed, the
cell stops with an explanation, and `review_homework` points out a list that doesn't fit its key or
differs from the rest of the class.

Each problem keeps its own variables. Running `p2 = hw[2]` puts away the variables of the problem
before, and brings back the ones that problem 2 had. Functions are shared by all problems.

## How scoring works

- Each problem is worth 1 point, shared equally by its parts. A part stays correct once it is right.
- Each run of a `check` cell with new answers counts as one attempt. Missing units, misspelled names
  and repeats of an earlier submission don't count, so running the whole notebook again is harmless.
- Progress is saved beside the notebook, in `HW03-progress-A01234567.toml`.
- Checking happens on the student's computer, and this package is public. A determined student can
  get the answers out of it, or edit the progress file. The score is a help with grade entry, and
  not proof of work.

To see any student's version of a problem:

```julia
seed = homework_seed("A01234567", "HW03", :rc_filter)
solution(problem(:rc_filter; seed))
```

## The activity log

Each notebook logs the student's work, and students are told so in the introduction. The log has the
local time of each of these events:

- the notebook was started, or a problem was opened for the first time
- a calculation was run (its text isn't logged, and running the same cell again doesn't count)
- a hint, practice problem or solution was requested
- an answer was checked: the values tried, and which were right

`scores(hw)` shows calculations and minutes for each problem, and stores the whole log inside the
notebook. `activity(hw)` shows the log as a table. The student has to run `scores(hw)` and then save
the notebook, or the log isn't in the file they hand in.

"Minutes" adds up the time between events. Pauses longer than 30 minutes count as breaks.
Calculations can only be counted in Jupyter. Other front ends show "unknown".

### Reviewing a folder of notebooks

Unpack the notebooks students handed in (from Canvas, say) into a folder, then:

```julia
using MicroelectronicsProblems
review_homework("HW03_submissions"; csv="HW03.csv")
```

This gives one row per notebook with the score, first-try solutions, attempts, minutes, sessions,
calculations and hints. The "worth a look" column mentions:

- less than two minutes of work per solved problem
- most problems solved with no calculation in the notebook beforehand
- code that reads values out of the package
- no log in the notebook, or a log that disagrees with the attempt counts
- two notebooks with the same A-number
- a changed list of problems

**These are reasons to ask, not proof.** A student who works on paper and types the answers in at the
end also has a short log. An AI tool that works slowly, or a student who copies answers at a normal
pace, can look like ordinary work. A short conversation ("show me how you got problem 3") tells you
more than the log can.

The CSV and the notebooks are student records, so store them accordingly.
