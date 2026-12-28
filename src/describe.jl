# ───────────────────────── schematics in words ─────────────────────────
# Each schematic image carries a description of its circuit as alternative text, so students
# who use a screen reader get the same circuit. It is read off the drawing's connections.

const KIND_WORDS = Dict(:R => "resistor", :C => "capacitor", :L => "inductor", :D => "diode", :V => "voltage source", :I => "current source",
    :sV => "signal source", :sI => "signal current source", :cV => "dependent voltage source", :cI => "dependent current source",
    :nmos => "NMOS", :pmos => "PMOS", :npn => "NPN transistor", :pnp => "PNP transistor")

"The circuit of a schematic in words: each part, and the nodes it connects."
function describe(fig)
    try
        nn = with_logger(() -> SchematicSVG.nodenames(fig), NullLogger())
        node(pt) = (n = nn.netname(pt); n == "0" ? "ground" : startswith(n, r"n\d+$") ? "node " * n[2:end] : n)
        clean(s) = replace(SchematicSVG.plaintext(s), r"[\[\]()\n\"]" => " ") |> strip
        parts = String[]
        for d in fig.items
            if d isa SchematicSVG.Current
                into = arrow_target(fig, d)
                into === nothing || push!(parts, "current $(clean(d.label)) flows into $into")
            end
            d isa SchematicSVG.Device || continue
            ns = node.(SchematicSVG.devicepins(d))
            note = clean(d.note)
            val = isempty(note) ? "" : " ($note)"
            if d isa SchematicSVG.Bipole
                d.kind in (:open, :box, :short) && continue
                w = get(KIND_WORDS, d.kind, "part")
                gain = d.kind in (:cV, :cI) ? clean(replace(d.label, r"}(?=[A-Za-z])" => "} times ")) : ""
                isempty(gain) || gain == d.name || (val *= " of value $gain,")
                conn = d.kind == :D ? "from $(ns[1]) (anode) to $(ns[2]) (cathode)" :
                       d.kind in (:V, :sV, :cV) ? "with + at $(ns[1]) and − at $(ns[2])" :
                       d.kind in (:I, :sI, :cI) ? "pushing current from $(ns[1]) to $(ns[2])" : "from $(ns[1]) to $(ns[2])"
                push!(parts, "$w $(d.name)$val $conn")
            elseif d isa SchematicSVG.Transistor
                t = d.kind in (:nmos, :pmos) ? ("drain", "gate", "source") : ("collector", "base", "emitter")
                push!(parts, "$(KIND_WORDS[d.kind]) $(d.name)$val: " * join(("$a at $b" for (a, b) in zip(t, ns)), ", "))
            elseif d isa SchematicSVG.Opamp
                push!(parts, "op amp $(d.name)$val: + input at $(ns[1]), − input at $(ns[2]), output at $(ns[3])")
            else
                push!(parts, "$(d.name) connected to " * join(ns, ", "))
            end
        end
        isempty(parts) ? "Schematic" : "Schematic. " * uppercasefirst(join(parts, "; ")) * "."
    catch
        "Schematic"
    end
end

"The part that a current arrow points into: the first one in line with it."
function arrow_target(fig, c)
    dx, dy = sign(c.b.x - c.a.x), sign(c.b.y - c.a.y)
    best, dist = nothing, Inf
    for d in fig.items
        d isa SchematicSVG.Bipole || continue
        for p in SchematicSVG.devicepins(d)
            along = (p.x - c.b.x) * dx + (p.y - c.b.y) * dy
            aside = abs((p.x - c.b.x) * dy) + abs((p.y - c.b.y) * dx)
            aside < 1e-6 && -1e-6 < along < dist && ((best, dist) = (d.name, along))
        end
    end
    best
end
