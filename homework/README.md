# Homework notebooks

`schedule.toml` lists the homework sets, their dates, readings and problems. `build.jl` turns it
into one Jupyter notebook per week, in `notebooks/`.

```sh
julia --project=homework -e 'using Pkg; Pkg.develop(path="."); Pkg.instantiate()'   # once
julia --project=homework homework/build.jl
```

## Before the first notebook goes out

1. **Release the package.** Students need MicroelectronicsProblems 0.2 from LEFT_registry.
2. **Settle `term` and the homework names** in `schedule.toml`. They are part of every seed, so
   changing them later gives every student new numbers.
3. **Decide about reporting.** Leave `server` empty to report nothing.
4. Rebuild, then try one notebook with a made-up A-number such as `A99999999`.

Fixing a problem's text or tolerance in the package is safe during the term. Changing the order in
which a problem draws its random values gives students new numbers for that problem.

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

## Receiving submissions

With `server` set, each new submission is sent as an HTTPS POST with this JSON:

```json
{"anumber":"A01234567","term":"S27","homework":"HW03","problem":"rc_filter","number":1,
 "seed":863346240,"time":"2027-01-25T17:03:11Z","attempt":2,"parts_correct":4,"parts":4,
 "correct":true,"event":"e5074d9f29635e1e78d7f5d0"}
```

The answers themselves are not sent. If the student is offline, reports are saved and sent later.
Any 2xx reply means "received". 400 or 422 means "never send this again". After anything else the
notebook tries again later, so use `event` to ignore repeats.

`server/receiver.py` is a small receiver that needs only Python:

```sh
python3 receiver.py --db submissions.db --port 8080      # run it
python3 receiver.py --db submissions.db --csv            # attempts, solved and points per student
```

It listens on 127.0.0.1 only. Let your web server handle HTTPS and pass requests on. For Apache:

```apache
ProxyPass        /homework/submit http://127.0.0.1:8080/
ProxyPassReverse /homework/submit http://127.0.0.1:8080/
```

or nginx:

```nginx
location = /homework/submit {
    client_max_body_size 4k;
    proxy_pass http://127.0.0.1:8080/;
}
```

Then set `server = "https://your.server/homework/submit"` in `schedule.toml` and rebuild.

A-numbers with scores are student records. Check with your IT and records offices where they may be
stored, before you turn this on.
