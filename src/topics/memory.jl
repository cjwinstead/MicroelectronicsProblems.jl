# ───────────────────────── memory circuits ─────────────────────────
# From the memory slides and DRAM_lab (Lab 4): array organization, dynamic storage and
# leakage, the 1T1C cell's weak 1, charge sharing on the bit line, refresh, and 6T SRAM sizing.

topic!(:memory, "Memory: SRAM, DRAM and dynamic storage")

register!(:array_organization, :memory, "Rows, columns and address bits") do rng
    total = rand(rng, 12:24)              # 2^total bits
    cols = rand(rng, max(4, total ÷ 2 - 3):min(total - 4, total ÷ 2 + 3))
    rows = total - cols
    word = pick(rng, [1, 4, 8, 16])
    word < 2^cols || (word = 1)
    colbits = cols - round(Int, log2(word))
    size = total >= 20 ? "$(2^(total - 20)) Mbit" : total >= 10 ? "$(2^(total - 10)) Kbit" : "$(2^total) bit"
    (statement = """A $size memory (\$2^{$total}\$ bits) is laid out as an array with $(2^cols) columns, and reads
     $(word == 1 ? "one bit" : "$word-bit words") at a time. How many rows does it have, how many address bits go to the row
     decoder, and how many to the column multiplexer?""",
     answers = (rows = Numeric(2.0^rows; rtol=0.001), row_bits = Numeric(rows; rtol=0.001, atol=0.1),
                col_bits = Numeric(colbits; rtol=0.001, atol=0.1)),
     hints = ["rows × columns = total bits.", "N row address bits select one of \$2^N\$ rows.",
              word == 1 ? "The column address picks one of the columns." : "Each access takes $word columns at once, so the column address picks one of $(2^cols ÷ word) groups."],
     solution = """Rows = \$2^{$total}\$/\$2^{$cols}\$ = $(2^rows), so the row decoder takes $rows bits. $(word == 1 ? "" : "Words of $word bits leave $(2^cols ÷ word) column groups, so ")the column multiplexer takes $colbits bits
     (total $(rows + colbits) address bits).""",
     comment = "A square-ish array keeps both the decoder and the bit-line capacitance manageable; large chips split into many sub-arrays.")
end

register!(:dynamic_hold_time, :memory, "Dynamic storage: hold time and minimum clock") do rng
    C = pick(rng, [2, 5, 10, 20, 30]) * u"fF"
    I = decade(rng, 1e-15, 1e-12) * u"A"
    ΔV = pick(rng, [0.1, 0.2, 0.5, 1.0]) * u"V"
    t = uconvert(u"ms", C * ΔV / I)
    fmin = uconvert(u"Hz", 1 / (2t))
    (statement = """A dynamic latch holds its data as charge on a $(fmt(C)) node. Leakage drains it at
     $(fmt(I)), and the stored level is lost once it has drooped by $(fmt(ΔV)). How long can the node hold
     its value? If the latch holds during half of each clock period, what is the slowest clock it tolerates?""",
     answers = (t = Numeric(t; rtol=0.02), fmin = Numeric(fmin; rtol=0.02, errors=[uconvert(u"Hz", 1 / t) => "the node floats for only half the period, so the period can be 2t."])),
     hints = ["I = C dV/dt, so t = CΔV/I.", "The hold phase lasts T/2, so T/2 ≤ t."],
     solution = """t = CΔV/I = $(fmt(t)). With T/2 ≤ t, the clock must be at least \$f_{min}\$ = 1/(2t) = $(fmt(fmin)).""",
     comment = "Leakage rises steeply with temperature (it's mostly junction and subthreshold current), so hold times shrink when the chip is hot.")
end

register!(:dram_weak_one, :memory, "The DRAM cell's weak 1") do rng
    VDD = pick(rng, [3.3, 5.0]) * u"V"
    VT0 = pick(rng, [0.5, 0.6, 0.7, 0.8]) * u"V"
    γ = pick(rng, [0.4, 0.5, 0.6, 0.8])
    twoϕ = 0.7
    v = ustrip(u"V", VDD - VT0)
    for _ in 1:100
        v = ustrip(u"V", VDD) - (ustrip(u"V", VT0) + γ * (sqrt(twoϕ + v) - sqrt(twoϕ)))
    end
    V1 = v * u"V"; Vth = VDD - V1
    (statement = """A DRAM cell's NMOS access transistor has \$V_{T0}\$ = $(fmt(VT0)), γ = $(γ) V^½ and 2\$ϕ_b\$ = $(twoϕ) V; its body
     is grounded. The word line and bit line are both at \$V_{DD}\$ = $(fmt(VDD)) while a 1 is written. What voltage does the
     cell capacitor reach, and what is the access transistor's threshold at that point?""",
     answers = (Vcell = Numeric(V1; rtol=0.02, errors=[VDD - VT0 => "the cell node sits above the grounded body, so the body effect raises \$V_{th}\$.",
                                                       VDD => "an NMOS passes a poor 1: it turns off when \$V_{GS}\$ = \$V_{th}\$."]),
                Vth = Numeric(Vth; rtol=0.02)),
     hints = ["The cell stops charging when \$V_{GS}\$ = \$V_{DD}\$ − \$V_{cell}\$ falls to \$V_{th}\$.",
              "\$V_{th}\$ = \$V_{T0}\$ + γ(√(2\$ϕ_b\$ + \$V_{cell}\$) − √(2\$ϕ_b\$)) depends on \$V_{cell}\$: iterate \$V_{cell}\$ = \$V_{DD}\$ − \$V_{th}\$(\$V_{cell}\$), starting from \$V_{DD}\$ − \$V_{T0}\$."],
     solution = """Iterating \$V_{cell}\$ = \$V_{DD}\$ − \$V_{th}\$(\$V_{cell}\$) converges to \$V_{cell}\$ = $(fmt(V1)), where \$V_{th}\$ = $(fmt(Vth)).""",
     comment = "This is why Lab 4's cells store about 3.3 V from a 5 V supply. Real DRAMs boost the word line above \$V_{DD}\$ + \$V_{th}\$ to store a full 1.")
end

"A supply and threshold for which a stored 1 still lies above \$V_{DD}\$/2."
function dram_supply(rng)
    while true
        VDD = pick(rng, [3.3, 5.0]) * u"V"
        Vth = pick(rng, [0.7, 1.0, 1.3, 1.7]) * u"V"
        VDD / 2 - Vth >= 0.3u"V" && return VDD, Vth
    end
end

function bump(VDD, Cd, CBL, Vcell)
    VBL = (CBL * VDD / 2 + Cd * Vcell) / (CBL + Cd)
    uconvert(u"V", VBL), uconvert(u"mV", VBL - VDD / 2)
end

register!(:dram_charge_sharing, :memory, "DRAM read: charge sharing") do rng
    VDD, Vth = dram_supply(rng)
    Cd = pick(rng, [20, 25, 30, 40]) * u"fF"
    CBL = pick(rng, [0.2, 0.3, 0.5, 1.0]) * u"pF"
    one = rand(rng, Bool)
    Vcell = one ? VDD - Vth : 0.0u"V"
    VBL, b = bump(VDD, Cd, CBL, Vcell)
    (statement = """A DRAM bit line (\$C_{BL}\$ = $(fmt(CBL))) is precharged to \$V_{DD}\$/2 with \$V_{DD}\$ = $(fmt(VDD)). The cell
     (\$C_d\$ = $(fmt(Cd))) holds a $(one ? "1, stored as \$V_{DD}\$ − \$V_{th}\$ with \$V_{th}\$ = $(fmt(Vth))" : "0 (0 V)"). When the word line rises, what
     is the bit-line voltage, and what is the bump (the change from \$V_{DD}\$/2, with its sign)?""",
     answers = (VBL = Numeric(VBL; rtol=0.002), bump = Numeric(b; rtol=0.02,
                errors=vcat([uconvert(u"mV", (Vcell - VDD / 2) * Cd / CBL) => "the charge spreads over \$C_{BL}\$ + \$C_d\$, not just \$C_{BL}\$."],
                       (one ? [uconvert(u"mV", (VDD / 2) * Cd / (CBL + Cd)) => "a 1 is stored as \$V_{DD}\$ − \$V_{th}\$, not \$V_{DD}\$."] : [])))),
     hints = ["Charge is conserved when the two capacitors connect: \$C_{BL}\$\$V_{DD}\$/2 + \$C_d V_{cell}\$ = (\$C_{BL}\$ + \$C_d\$)\$V_{BL}\$.",
              "The bump is \$V_{BL}\$ − \$V_{DD}\$/2 = (\$V_{cell}\$ − \$V_{DD}\$/2)\$C_d\$/(\$C_{BL}\$ + \$C_d\$)."],
     solution = """\$V_{BL}\$ = (\$C_{BL}\$\$V_{DD}\$/2 + \$C_d V_{cell}\$)/(\$C_{BL}\$ + \$C_d\$) = $(fmt(VBL)), a bump of $(fmt(b)).""",
     comment = """The bump is tiny because \$C_{BL}\$ ≫ \$C_d\$, and a stored 1 gives a smaller bump than a 0 because of the
     weak 1. The sense amplifier must resolve it — and the read destroys the cell's charge, so the row must be written back.""")
end

register!(:dram_max_bitline, :memory, "DRAM: tallest column the sense amp can read") do rng
    local VDD, Vth, Cd, Vmin, Ccell, CBL
    for _ in 1:1000
        VDD, Vth = dram_supply(rng)
        Cd = pick(rng, [20, 25, 30, 40]) * u"fF"
        Vmin = pick(rng, [10, 15, 20, 25, 50]) * u"mV"
        Ccell = pick(rng, [0.5, 1.0, 2.0]) * u"fF"
        CBL = uconvert(u"pF", Cd * (VDD / 2 - Vth) / Vmin - Cd)
        CBL > 0.1u"pF" && break
    end
    n = floor(Int, ustrip(NoUnits, CBL / Ccell))
    (statement = """The sense amplifier needs a bump of at least $(fmt(Vmin)) in either direction. With \$V_{DD}\$ = $(fmt(VDD)),
     \$C_d\$ = $(fmt(Cd)) and a stored 1 of \$V_{DD}\$ − \$V_{th}\$ (\$V_{th}\$ = $(fmt(Vth))), what is the largest bit-line capacitance that
     still reads reliably? If each cell adds $(fmt(Ccell)) to the bit line (ignoring the wire and sense amp), about how many
     cells can one column hold?""",
     answers = (CBL = Numeric(CBL; rtol=0.02, errors=[uconvert(u"pF", Cd * (VDD / 2) / Vmin - Cd) => "the 1 gives the smaller bump (\$V_{DD}\$/2 − \$V_{th}\$ instead of \$V_{DD}\$/2): design for it."]),
                cells = Numeric(n; rtol=0.02)),
     hints = ["The weaker signal is the 1: bump = (\$V_{DD}\$/2 − \$V_{th}\$)\$C_d\$/(\$C_{BL}\$ + \$C_d\$).",
              "Set it equal to the minimum and solve for \$C_{BL}\$."],
     solution = """A 1 gives the smaller bump, (\$V_{DD}\$/2 − \$V_{th}\$)\$C_d\$/(\$C_{BL}\$ + \$C_d\$). Setting it to $(fmt(Vmin)):
     \$C_{BL}\$ = \$C_d\$(\$V_{DD}\$/2 − \$V_{th}\$)/\$V_{min}\$ − \$C_d\$ = $(fmt(CBL)), about $n cells.""",
     comment = "This is why big memories are divided into many short sub-arrays: Lab 4's Exercise 7 finds the same limit by simulation.")
end

register!(:dram_refresh, :memory, "DRAM refresh budget") do rng
    tret = pick(rng, [16, 32, 64, 128]) * u"ms"
    rows = pick(rng, [1024, 2048, 4096, 8192])
    tcyc = pick(rng, [20, 30, 50, 70, 100]) * u"ns"
    interval = uconvert(u"μs", tret / rows)
    overhead = uconvert(NoUnits, rows * tcyc / tret)
    (statement = """A DRAM bank has $rows rows, and every row must be refreshed within $(fmt(tret)). Each refresh (read the
     row and write it back) keeps the bank busy for $(fmt(tcyc)). If refreshes are spread evenly, how often must the
     controller issue one, and what fraction of the time is the bank busy refreshing (as a percentage)?""",
     answers = (interval = Numeric(interval; rtol=0.02), overhead = Numeric(100overhead; rtol=0.02)),
     hints = ["$rows refreshes must fit in $(fmt(tret)).", "Busy fraction = (rows × refresh time)/retention time."],
     solution = """One refresh every $(fmt(tret))/$rows = $(fmt(interval)); the bank is busy $rows × $(fmt(tcyc))/$(fmt(tret)) =
     $(fmtnum(100overhead)) % of the time.""",
     comment = "The overhead is small but grows with the number of rows, and refresh also costs power even when the memory is idle.")
end

register!(:sram_sizing, :memory, "6T SRAM sizing: read and write") do rng
    acc = pick(rng, [1.0, 1.5, 2.0])
    pd = acc * pick(rng, [1.0, 1.25, 2.0, 2.5, 3.0])
    pu = acc * pick(rng, [0.5, 0.75, 1.0, 1.5, 2.0])
    cr = pd / acc; pr = pu / acc
    outcome = cr < 1.5 ? :read_upset : pr > 1 ? :write_fails : :works
    (statement = """A 6T SRAM cell has W/L = $(acc) for the access transistors, $(pd) for the pull-down NMOS and $(pu)
     for the pull-up PMOS. Using the rules of thumb cell ratio (pull-down/access) ≳ 1.5 and pull-up ratio
     (pull-up/access) ≲ 1, what are its cell ratio and pull-up ratio, and how does it behave (`:works`,
     `:read_upset` or `:write_fails`)? Check the read rule first.""",
     answers = (cell_ratio = Numeric(cr; rtol=0.01), pullup_ratio = Numeric(pr; rtol=0.01),
                outcome = Choice(outcome, [:works, :read_upset, :write_fails];
                                 explain = Dict(:works => cr < 1.5 ? "with a weak pull-down the access transistor lifts the 0 node during a read and can flip the cell." : "the strong pull-up holds the 1 node up against the access transistor, so a write can't pull it low.",
                                                :read_upset => "the pull-down is strong enough (cell ratio ≥ 1.5), so a read doesn't disturb the 0 node.",
                                                :write_fails => cr < 1.5 ? "check the read rule first: the cell ratio is too small." : "the pull-up is weak enough for the access transistor to overpower it."))),
     hints = ["Read: the bit line (precharged high) pushes current into the 0 node through the access transistor; the pull-down must hold that node near 0.",
              "Write: the access transistor must pull the 1 node down against the pull-up PMOS."],
     solution = """Cell ratio = $(pd)/$(acc) = $(fmtnum(cr)); pull-up ratio = $(pu)/$(acc) = $(fmtnum(pr)). Outcome: `:$outcome`.""",
     comment = "The strength order pull-down > access > pull-up is what lets one cell be both read without upset and written reliably.")
end
