# MicroelectronicsProblems

Randomized practice problems for a microelectronics course, built for self-study
notebooks with immediate feedback.

```julia
using MicroelectronicsProblems, Microelectronics
topics()                                  # topics and problem counts
catalog(:junctions)                       # the problems in a topic
p = practice(:junctions)                  # a random problem from a topic
p = problem(:depletion_width; seed=42)    # a specific one; same seed, same problem
check(p; W=0.52u"μm")                     # immediate feedback; any compatible unit
hint(p)                                   # one more hint per call
solution(p)                               # worked solution, answers, take-away
load_netlist(netlist(p)); simulate(:op)   # circuit problems: check by simulation
```

## What a student sees

- The statement (Markdown, with LaTeX symbols), every constant it needs, and a schematic
  for circuit problems.
- `check` marks each answer ✅ or ❌ without revealing the value. Wrong answers get
  "too large by a factor of about 2", "wrong sign" or "this answer is in units like μm",
  and *common mistakes* get specific feedback: forgetting V_bi in the depletion width,
  taking the wrong root of a quadratic, using log10 instead of ln, mixing up majority and
  minority carriers.
- When every answer is right, the problem's take-away comment (the `comment:` of the
  old Octave bank).
- Answers can be numbers with units or symbols for conceptual choices
  (`check(p; region=:saturation)`).

## Topics in this version

| topic | problems |
|:--|:--|
| `:amplifier_models` | Thévenin sources, the four amplifier models with source and load coupling, choosing a type, cascades, linearization, differential resistance |
| `:frequency_response` | RC filters, Bode extrapolation, band-pass amplifiers, coupling capacitors, harmonics and aliasing |
| `:carriers` | intrinsic and extrinsic concentrations, fixed and net charge, compensation, degenerate doping |
| `:transport` | resistivity, drift field, diffusion current (with direction), drift + diffusion |
| `:junctions` | V_bi, depletion width and field, one-sided junctions, capacitance, bias for a width |
| `:breakdown` | breakdown voltage, Zener vs avalanche, temperature coefficient, critical field |
| `:diodes` | diode equation (current from voltage and back), 60 mV per decade, law of the junction, small-signal resistance, diode–resistor circuit, choosing a diode model |
| `:diode_circuits` | diode logic, test-point and linearized iteration, rectifiers, envelope detector, multi-diode regulator, clamp |
| `:memristors` | concepts, state of an ideal memristor, flux and lobe narrowing, reading a resistive memory cell |
| `:photonics` | photon absorption vs bandgap, cutoff wavelength, photocurrent and responsivity, pixel exposure time, LED materials (direct/indirect, wavelength), PIN capacitance |
| `:mosfet_models` | oxide capacitance and K_n, threshold with body effect, triode current and on-resistance, g_m and r_o, weak-inversion current, subthreshold slope, g_m in weak vs strong inversion |
| `:mosfet_dc` | saturation current, λ, operating region, common-source bias (incl. triode), diode-connected bias and design, RTL inverter at the saturation edge, source degeneration, current mirror, parameter extraction by simulation |
| `:mosfet_circuits` | NMOS and PMOS RTL inverters, small-signal parameters, pass transistors, transmission gate, static CMOS logic (textbook notation, k) |
| `:amplifier_stages` | degeneration and bypass, active load, resistance into drain and source, common gate, follower as a buffer, mirror and feedback bias, Miller effect, gain against bandwidth |
| `:bjts` | active mode, four-resistor bias, common emitter, emitter follower, current mirror |
| `:amplifiers` | common-source gain (plain, degenerated, current-source load, and the effect of (1 + λV_DS) on bias, g_m, r_o and gain), source follower (with and without body effect), common gate, designing a CS stage, choosing a configuration |
| `:abstract_devices` | a FET-like device defined by a sigmoid i_D(v_GS) with optional output conductance: bias point and g_m from the definition, where g_m peaks, CS stage with r_o, degenerated stage and follower biased by iteration, terminal resistances of a variant with control current (hybrid-π in disguise), parameter extraction; devices known only from measurements: g_m by finite differences (central vs forward), an amplifier from two small tables, load-line biasing by interpolation, and a black-box SPICE subcircuit to characterize by simulation; an abstract differential pair (`tanh_pair`): transconductance and steering, resistive-load gain, linear input range by iteration |
| `:differential` | MOSFET differential pairs: bias, resistive-load gain, large-signal steering, input common-mode range, CMRR, offset from mismatch; five-transistor OTA gain, GBW and slew rate, OTA design |
| `:opamps` | inverting and non-inverting gain and bandwidth, output saturation, slew-rate limiting, transconductance amplifier and its current limit |
| `:opamp_circuits` | finite open-loop gain, rails, transresistance amplifier, followers, difference and instrumentation amplifiers, CMRR, bias current and offset, gain-bandwidth, full-power bandwidth, integrators, auto-zeroing |
| `:optoelectronics` | transresistance photodetector output range, largest R_F, slew-rate limit; LED driver bias and R_I; optical link gain |
| `:memory` | array organization and address bits, dynamic hold time, the DRAM cell's weak 1, charge-sharing bump, tallest readable bit line, refresh budget, 6T SRAM sizing |

Circuits in `:opamps` and `:optoelectronics` use Microelectronics.jl's model library
(`ideal_opamp`, `saturating_opamp`, SFH4554, SFH235). `netlist(p)` fills in the library path
when Microelectronics is loaded (`using Microelectronics` first); MicroelectronicsProblems
itself doesn't depend on it.

`sigmoid_fet_subckt()` returns the SPICE text of the abstract `sigmoid_fet` device (terminals `d g s`,
parameters `imax v0 vs va`), to use in your own netlists:

```julia
net = """* sigmoid device test
$(sigmoid_fet_subckt())
VDS d 0 DC 5
X1 d g 0 sigmoid_fet imax=2m v0=1 vs=50m va=50
VGS g 0 DC 1
.end"""
load_netlist(net); simulate(:dc; device="VGS", start=0.5u"V", stop=1.5u"V", step=5u"mV")
```

`tanh_pair_subckt()` does the same for the abstract differential pair `tanh_pair` (terminals
`d1 d2 g1 g2 s`, parameters `itail vs`), whose drain currents differ by `itail`·tanh((v_g1 − v_g2)/(2`vs`)).

Many are ported from the course's Octave/YAML homework bank, with more of each problem
randomized. Constants follow that bank: nᵢ = 1.5 × 10¹⁰ cm⁻³, U_T = 26 mV,
K_n = 590 μA/V², V_th = 0.43 V, λ = 0.06 V⁻¹ (all in `src/materials.jl`; every problem
states the values it uses).

## Units in results

In a homework notebook, results are shown in ordinary electrical units, as decimals with five
significant digits: `5u"V"/2u"kΩ"` shows as `2.5 mA`, and `1u"V"/2` as `0.5 V`. Values keep their
full precision, and a unit chosen with `|>` stays.

In other notebooks, `tidy(x)` converts one value, `show_tidy_units()` turns on the display and
`show_tidy_units(false)` turns it off. For an exercise about units themselves,
`homework(ASSIGNMENT; anumber=ANUMBER, tidy_units=false)` leaves it off.
`@results I Vout gain=Vout/Vin` shows several values as a table.

These come from [TidyUnits.jl](https://github.com/cjwinstead/TidyUnits.jl), which Microelectronics 2
also uses, so labs and homework show the same units.

## Graded homework

`homework("HW03", [:rc_filter, :bode_extrapolation]; anumber="A01234567")` makes a set of problems
whose numbers come from the student's A-number. Submissions are counted and saved, `scores(hw)`
shows the score table, and `activity(hw)` shows a log of the work, which is stored in the notebook.
`review_homework(folder)` summarizes the notebooks that students hand in. The
[`homework`](homework) folder has the 15 weekly notebooks for Spring 2027 and the schedule they are
built from.

Random values come from [StableRNGs](https://github.com/JuliaRandom/StableRNGs.jl), so a seed gives
the same problem in every version of Julia. (Version 0.1 used Julia's own generator: seeds written
down with 0.1 give different numbers now.)

## Writing a problem

Each problem is a function of a random-number generator, registered under a name and a
topic. Compare with a YAML problem from the old bank:

```yaml
statement: |
  ... doped with phosphorus at ND dopants per cm^3. What is the equilibrium
  concentration of mobile holes ...
workspace: |
  ND = 1e15*randi([1 100]);
solution: ni^2/ND
tolerance: 0.05
```

```julia
register!(:minority, :carriers, "Minority carrier concentration") do rng
    ND = rand(rng, 1:100) * 1e15 * u"cm^-3"                  # workspace
    (statement = """A piece of Si is doped with phosphorus at \$N_D\$ = $(fmt(ND)).
     What is the equilibrium concentration of mobile holes? nᵢ = $(fmt(Si.ni)).""",
     answers = (p = Numeric(Si.ni^2 / ND; rtol=0.05,            # solution, tolerance
                            errors=[ND => "that is the majority carrier concentration."]),),
     hints = ["Mass action: n·p = nᵢ²."],
     solution = "p = nᵢ²/N_D = $(fmt(Si.ni^2 / ND)).",
     comment = "The majority concentration is fixed by doping ...")   # comment
end
```

- `Numeric(value; rtol, atol, decades, errors)`: `decades` accepts answers within that
  many decades (the old `solution_type: log10`); `errors` pairs common wrong values with
  feedback.
- `Choice(correct, options; explain)`: a conceptual answer given as a Symbol.
- Optional fields: `figure` (a SchematicSVG drawing) and `netlist` (SPICE text for
  checking by simulation; `mos_netlist` makes one from the same drawing, with a level-1
  model that matches the hand analysis).
- Write symbols as `\$V_{GS}\$` in the text, so they render as math in Jupyter.
- Draw values until the problem is physically sensible (see `:source_degeneration`, which
  redraws until the transistor is saturated).

The tests generate every problem for many seeds and check that the expected answers are
accepted, wrong ones rejected, common-error feedback never fires on a right answer, the
text renders without stray code blocks, and the circuit problems agree with ngspice.

## Registering in LEFT_registry

Requires SchematicSVG 0.14 or 0.15. Microelectronics (≥ 1.5, from LEFT_registry) is a test-only
dependency, also needed for the simulation steps in notebooks. CI (`.github/workflows/CI.yml`)
adds LEFT_registry before resolving, and runs the tests on Julia 1.10 and the latest release.

1. Create the GitHub repository `cjwinstead/MicroelectronicsProblems.jl` and push this folder.
2. Wait for CI to pass.
3. `using LocalRegistry; register("path/to/MicroelectronicsProblems"; registry="LEFT_registry")`,
   then push the registry.
4. In a fresh environment: `Pkg.Registry.update(); Pkg.add("MicroelectronicsProblems")`.
5. Add it to `transition_to_LEFT.jl` and `LEFT_setup.ipynb`.
