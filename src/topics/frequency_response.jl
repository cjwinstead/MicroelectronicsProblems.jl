# ───────────────────────── frequency response ─────────────────────────
# Textbook chapter 1: single-pole filters, Bode plots, band-pass amplifiers, harmonics and
# aliasing. Ported and extended from the Octave bank's "introduction" assignment.

topic!(:frequency_response, "Frequency response of amplifiers")

"Frequencies and decibels at a sensible precision."
fmtf(f) = fmt(f)
db(x) = 20log10(abs(x))
fmtdb(x) = fmtnum(x) * " dB"
"dB answers: within 0.25 dB."
dB(x; errors=[]) = Numeric(float(x); rtol=0.0, atol=0.25, errors)
"Phase answers, in degrees: within 1.5°."
deg(x; errors=[]) = Numeric(float(x); rtol=0.0, atol=1.5, errors)

const LOWPASS_ART = """
  in---R1---*---out
            |
            C1
            |
           gnd
"""
const HIGHPASS_ART = """
  in---C1---*---out
            |
            R1
            |
           gnd
"""

register!(:rc_filter, :frequency_response, "RC filter: cutoff, amplitude and phase") do rng
    low = rand(rng, Bool)
    R = resistor(rng, 1e3, 100e3); C = decade(rng, 1e-11, 1e-7; mantissas=(1, 2.2, 4.7)) * u"F"
    fc = uconvert(u"kHz", 1 / (2π * R * C)); x = pick(rng, [0.2, 0.5, 2, 5])
    f = round(typeof(1.0u"kHz"), fc * x; sigdigits=2); VA = pick(rng, [0.5, 1, 2, 5]) * u"V"
    x = ustrip(NoUnits, f / fc)
    H = low ? 1 / sqrt(1 + x^2) : x / sqrt(1 + x^2)
    ph = low ? -atand(x) : 90 - atand(x)
    (statement = """The filter below has \$R_1\$ = $(fmt(R)) and \$C_1\$ = $(fmt(uconvert(u"nF", C))). Is it `:lowpass` or `:highpass`? Find its 3 dB
     cutoff frequency \$f_c\$ (in Hz, not rad/s). For an input sine of amplitude $(fmt(VA)) at $(fmt(f)), find the output amplitude and
     the phase of the output relative to the input, in degrees.""",
     answers = (kind = Choice(low ? :lowpass : :highpass, [:lowpass, :highpass]),
                fc = Numeric(fc; rtol=0.02, errors=[uconvert(u"kHz", 1 / (R * C)) => "that's \$ω_c\$ in rad/s: divide by 2π to get Hz."]),
                Vout = Numeric(uconvert(u"V", VA * H); rtol=0.02, errors=[uconvert(u"V", VA * (low ? min(1, 1 / x) : min(1, x))) => "the straight-line Bode approximation isn't accurate this close to \$f_c\$; use the exact magnitude."]),
                phase = deg(ph; errors=[-ph => "check the sign: a low-pass filter lags (negative) and a high-pass filter leads (positive)."])),
     hints = ["At DC the capacitor is an open circuit; at high frequency it is a short. Which one passes DC?",
              "\$f_c\$ = 1/(2π\$R_1C_1\$).",
              low ? "|H| = 1/√(1 + (f/\$f_c\$)²) and the phase is −arctan(f/\$f_c\$)." : "|H| = (f/\$f_c\$)/√(1 + (f/\$f_c\$)²) and the phase is 90° − arctan(f/\$f_c\$)."],
     solution = """The $(low ? "resistor passes DC, so it is a low-pass" : "capacitor blocks DC, so it is a high-pass") filter with \$f_c\$ = 1/(2π\$R_1C_1\$) = $(fmt(fc)).
     f/\$f_c\$ = $(fmtnum(x)), so |H| = $(fmtnum(H)), the output amplitude is $(fmt(uconvert(u"V", VA * H))) and the phase is $(fmtnum(ph))°.""",
     figure = showfig(low ? LOWPASS_ART : HIGHPASS_ART, Dict("R1" => R, "C1" => C)),
     comment = "At the cutoff itself the amplitude is 1/√2 (−3 dB) and the phase is ±45°.")
end

register!(:bode_extrapolation, :frequency_response, "Reading a Bode plot: DC gain and unity-gain frequency") do rng
    A0 = pick(rng, [40, 50, 60, 70, 80, 90, 100]); fc = decade(rng, 10, 1e4) * u"Hz"
    f1 = fc * pick(rng, [20, 50, 100, 200]); A1 = A0 - 20log10(ustrip(NoUnits, f1 / fc))
    fu = uconvert(u"MHz", fc * 10^(A0 / 20)); VA = pick(rng, [1, 2, 5]) * u"mV"
    G = 10^(A1 / 20)
    (statement = """An amplifier has a single-pole low-pass response with its 3 dB cutoff at \$f_c\$ = $(fmt(fc)). At $(fmt(uconvert(u"kHz", f1))) its gain is measured
     to be $(fmtnum(A1)) dB. Using the 20 dB/decade rule, find its DC gain in dB, its unity-gain frequency, and the output
     amplitude for a $(fmt(VA)) input at $(fmt(uconvert(u"kHz", f1))).""",
     answers = (A0 = dB(A0; errors=[A1 - (A0 - A1) => "the gain is *higher* at low frequency: add the decibels lost above \$f_c\$."]),
                fu = Numeric(fu; rtol=0.04, errors=[uconvert(u"MHz", fc * A0) => "convert the gain from dB to V/V first."]),
                Vout = Numeric(uconvert(u"mV", VA * G); rtol=0.03, errors=[uconvert(u"mV", VA * 10^(A1 / 10)) => "for voltages, use 20 log₁₀, so the ratio is \$10^{dB/20}\$."])),
     hints = ["The number of decades from \$f_c\$ to f is log₁₀(f/\$f_c\$), and each costs 20 dB.",
              "Below \$f_c\$ the gain is flat, so the DC gain is the measured gain plus those decibels.",
              "The gain in V/V times the frequency is constant above \$f_c\$, so \$f_u\$ = \$A_0f_c\$ with \$A_0\$ in V/V."],
     solution = """From \$f_c\$ to f there are log₁₀($(fmtnum(ustrip(NoUnits, f1 / fc)))) = $(fmtnum(log10(ustrip(NoUnits, f1 / fc)))) decades, or $(fmtdb(A0 - A1)). The DC gain is $(fmtnum(A1)) + $(fmtnum(A0 - A1)) = $(A0) dB
     = $(fmtnum(10^(A0 / 20))) V/V, so \$f_u\$ = $(fmt(fu)). At f the gain is \$10^{$(fmtnum(A1))/20}\$ = $(vv(G)) and the output is $(fmt(uconvert(u"mV", VA * G))).""",
     comment = "The gain-bandwidth product is the single most useful number for an op amp, and you just used it to read a whole response from one measurement.")
end

const BANDPASS_ART = """
  +--RSIG--CC--*--@in        +--ROUT--*----*---out
  |            |             |        |    |
 Vsig          RIN           E1       RL   CL
  |            |             |        |    |
 gnd          gnd           gnd      gnd  gnd
"""
bpfig(d) = ampfig(BANDPASS_ART, d, Dict("E1" => raw"$A_{vo}v_{in}$", "RSIG" => raw"$R_{sig}$", "RIN" => raw"$R_{in}$", "ROUT" => raw"$R_{out}$",
    "CC" => raw"$C_{C1}$", "CL" => raw"$C_{out}$", "RL" => raw"$R_L$", "Vsig" => raw"$v_{sig}$"))

register!(:bandpass_amplifier, :frequency_response, "Band-pass amplifier: mid-band gain and bandwidth") do rng
    Avo = pick(rng, [10, 20, 50, 100]); Rsig = resistor(rng, 1e3, 10e3); Rin = pick(rng, [2, 5, 10, 20]) * Rsig
    Rout = resistor(rng, 500, 5e3); RL = pick(rng, [1, 2, 5, 10]) * Rout
    CC = pick(rng, [0.1, 0.22, 0.47, 1.0]) * u"μF"; CL = pick(rng, [10, 22, 47, 100]) * u"pF"
    Am = Avo * ustrip(NoUnits, Rin / (Rin + Rsig) * RL / (RL + Rout))
    fL = uconvert(u"Hz", 1 / (2π * CC * (Rin + Rsig))); fH = uconvert(u"MHz", 1 / (2π * CL * par(Rout, RL)))
    (statement = """In the amplifier below, \$A_{vo}\$ = $(Avo) V/V, \$R_{sig}\$ = $(fmt(Rsig)), \$R_{in}\$ = $(fmt(Rin)), \$R_{out}\$ = $(fmt(Rout)), \$R_L\$ = $(fmt(RL)), the coupling
     capacitor is \$C_{C1}\$ = $(fmt(uconvert(u"nF", CC))) and the parasitic load capacitance is \$C_{out}\$ = $(fmt(CL)). Find the mid-band gain in dB, and the lower and upper 3 dB
     frequencies \$f_L\$ and \$f_H\$ in Hz.""",
     answers = (Am = dB(db(Am); errors=[db(Avo) => "include both coupling dividers.", 10log10(Am) => "voltage gains use 20 log₁₀."]),
                fL = Numeric(fL; rtol=0.03, errors=[uconvert(u"Hz", 1 / (2π * CC * Rin)) => "the coupling capacitor sees \$R_{in}\$ in *series* with \$R_{sig}\$.", uconvert(u"Hz", 1 / (CC * (Rin + Rsig))) => "that's in rad/s; divide by 2π."]),
                fH = Numeric(fH; rtol=0.03, errors=[uconvert(u"MHz", 1 / (2π * CL * Rout)) => "\$C_{out}\$ sees \$R_{out}\$ ∥ \$R_L\$."])),
     hints = ["In mid-band, \$C_{C1}\$ is a short and \$C_{out}\$ is open: use the loaded-gain formula.",
              "For each capacitor, turn off the source and ask what resistance it sees between its terminals.",
              "\$C_{C1}\$ sees \$R_{sig}\$ + \$R_{in}\$, and \$C_{out}\$ sees \$R_{out}\$ ∥ \$R_L\$."],
     solution = """Mid-band: $(Avo) × $(fmtnum(ustrip(NoUnits, Rin / (Rin + Rsig)))) × $(fmtnum(ustrip(NoUnits, RL / (RL + Rout)))) = $(vv(Am)) = $(fmtdb(db(Am))).
     \$f_L\$ = 1/(2π\$C_{C1}\$(\$R_{sig}\$ + \$R_{in}\$)) = $(fmt(fL)) and \$f_H\$ = 1/(2π\$C_{out}\$(\$R_{out}\$ ∥ \$R_L\$)) = $(fmt(fH)).""",
     figure = bpfig(Dict("RSIG" => Rsig, "RIN" => Rin, "ROUT" => Rout, "RL" => RL, "CC" => CC, "CL" => CL)),
     netlist = linear_netlist(BANDPASS_ART, Dict("RSIG" => Rsig, "RIN" => Rin, "ROUT" => Rout, "RL" => RL, "CC" => CC, "CL" => CL, "Vsig" => "DC 0 AC 1", "E1" => (Avo, ("in", "0")))),
     comment = "Coupling capacitors set the low end of the band and parasitic capacitances set the high end.")
end

register!(:coupling_design, :frequency_response, "Design a coupling capacitor and check the bandwidth") do rng
    Rsig = resistor(rng, 100, 10e3); Rin = resistor(rng, 10e3, 200e3); fL = pick(rng, [5, 10, 20, 50, 100]) * u"Hz"
    Rout = resistor(rng, 100, 5e3); fH = pick(rng, [20, 50, 100, 200, 500, 1000]) * u"kHz"; RL = pick(rng, [2, 5, 10, 20]) * Rout
    CC = uconvert(u"nF", 1 / (2π * fL * (Rsig + Rin))); CL = uconvert(u"pF", 1 / (2π * fH * par(Rout, RL)))
    f = fL / 10; att = db(1 / sqrt(1 + 100) )
    (statement = """An audio amplifier with \$R_{in}\$ = $(fmt(Rin)) and \$R_{out}\$ = $(fmt(Rout)) is AC-coupled to a source with \$R_{sig}\$ = $(fmt(Rsig)), and drives a load of
     $(fmt(RL)). Find the smallest coupling capacitor that puts the lower 3 dB frequency at (or below) $(fmt(fL)), and the largest load
     capacitance that keeps the upper 3 dB frequency at (or above) $(fmt(fH)). Relative to mid-band, by how many decibels is a signal at
     $(fmt(uconvert(u"Hz", f))) attenuated with that coupling capacitor (a positive number)?""",
     answers = (CC = Numeric(CC; rtol=0.03, errors=[uconvert(u"nF", 1 / (fL * (Rsig + Rin))) => "the cutoff is given in Hz: include 2π."]),
                Cmax = Numeric(CL; rtol=0.03, errors=[uconvert(u"pF", 1 / (2π * fH * Rout)) => "\$C\$ sees \$R_{out}\$ ∥ \$R_L\$."]), loss = dB(-att)),
     hints = ["\$f_L\$ = 1/(2π\$C_C\$(\$R_{sig}\$ + \$R_{in}\$)).", "\$f_H\$ = 1/(2π\$C_L\$(\$R_{out}\$ ∥ \$R_L\$)).", "One decade below a high-pass cutoff, how far has the 20 dB/decade line fallen?"],
     solution = """\$C_C\$ = 1/(2π\$f_L\$(\$R_{sig}\$ + \$R_{in}\$)) = $(fmt(CC)); \$C_{max}\$ = 1/(2π\$f_H\$(\$R_{out}\$ ∥ \$R_L\$)) = $(fmt(CL)). One decade below cutoff the loss is
     20 log₁₀√(1 + 10²) = $(fmtnum(-att)) dB.""",
     comment = "A larger input resistance lets you use a smaller coupling capacitor, one more reason to like a high \$R_{in}\$.")
end

register!(:harmonics_aliasing, :frequency_response, "Harmonic distortion and aliasing") do rng
    f0 = pick(rng, [1, 2, 3, 4, 5]) * u"kHz"; k = pick(rng, [2, 3]); a1 = pick(rng, [1, 2, 4, 5]) * u"V"
    d = pick(rng, [20, 26, 30, 34, 40, 46]); ak = uconvert(u"mV", a1 * 10^(-d / 20))
    r = pick(rng, [0.55, 0.6, 0.65, 0.7, 0.75, 0.8, 0.85, 0.9]); fk = k * f0; fs = round(typeof(1.0u"kHz"), fk / r; digits=1); fa = fs - fk
    (statement = """A $(fmt(f0)) sine of amplitude $(fmt(a1)) comes out of an amplifier with one visible harmonic, number $(k), which is $(d) dB below the
     fundamental. Find the amplitude of that harmonic, and the smallest sampling rate that captures it without aliasing. A
     student's oscilloscope samples at only \$f_S\$ = $(fmt(fs)). At what frequency does the harmonic appear on its FFT display?""",
     answers = (amplitude = Numeric(ak; rtol=0.03, errors=[uconvert(u"mV", a1 * 10^(-d / 10)) => "amplitudes use 20 log₁₀; 10 log₁₀ is for power."]),
                fsmin = Numeric(uconvert(u"kHz", 2fk); rtol=0.01, errors=[2 * f0 => "that captures the fundamental, but the harmonic is at $(k)\$f_0\$."]),
                falias = Numeric(uconvert(u"kHz", fa); rtol=0.02, errors=[fk => "that's its true frequency, which is above \$f_S\$/2."])),
     hints = ["Harmonic k is at k\$f_0\$.", "−$(d) dB is a ratio of \$10^{-$(d)/20}\$.", "A signal between \$f_S\$/2 and \$f_S\$ appears as an image at \$f_S\$ − f."],
     solution = """The ratio is \$10^{-$(d)/20}\$ = $(fmtnum(10^(-d / 20))), so the amplitude is $(fmt(ak)). The harmonic is at $(fmt(fk)), so \$f_S\$ must be at least $(fmt(2fk)).
     At $(fmt(fs)), the image is at \$f_S\$ − $(fmt(fk)) = $(fmt(fa)).""",
     comment = "If a peak on an FFT moves *backwards* when you raise the input frequency, it is an alias. Raise the sampling rate before you trust the spectrum.")
end
