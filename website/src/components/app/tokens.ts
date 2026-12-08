/**
 * The design-system tokens, as the app components use them. Colour is always a stop from globals.css at a
 * --mag-* opacity step; sizes are the Fibonacci numbers of scale.css; type is the phi steps. SVG user units are
 * pixels, so the numbers below are the same Fibonacci and type-step values the CSS tokens resolve to.
 */

export type StopName =
  | "space-grey-50" | "space-grey-300" | "space-grey-500" | "space-grey-950"
  | "deep-space-50" | "deep-space-200" | "deep-space-300" | "deep-space-950"
  | "aurora-green-50" | "aurora-pink-50" | "sodium-airglow-50" | "oxygen-airglow-50"
  | "aurora-green-400" | "aurora-pink-400" | "sodium-airglow-400" | "oxygen-airglow-400";

/** A colour stop, optionally at a --mag-* opacity step (1 is 63%, 5 is 10%, 10 is 1%). */
export const stop = (name: StopName, mag = 0): string =>
  mag === 0 ? `var(--color-${name})` : `color-mix(in srgb, var(--color-${name}) var(--mag-${mag}), transparent)`;

/** Fibonacci spacing, size and radius values in pixels (SVG user units). */
export const F = { f1: 1, f2: 2, f3: 3, f5: 5, f8: 8, f13: 13, f21: 21, f34: 34, f55: 55, f89: 89, f144: 144 } as const;

/** Type steps in pixels: s-2 10, s-1 13, s0 16, s1 20. */
export const T = { s2n: 10, s1n: 13, s0: 16, s1: 20 } as const;

/** Step -2 tracking converted from em to SVG user units, matching scale.css. */
export const MICRO_TRACKING = T.s2n * 0.0043;

/** Colours of the graph layers, by what they mean. */
export const GRAPH = {
  ink: "space-grey-50",
  cloud: "space-grey-50",
  moon: "deep-space-300",
  moonLine: "deep-space-200",
  rise: "aurora-pink-400",
  now: "sodium-airglow-400",
  prime: "aurora-green-400",
} as const satisfies Record<string, StopName>;

/** The accent tones, named by the colour they are: the system's own colour names. */
export type Tone = "deep-space" | "aurora-green" | "aurora-pink" | "sodium-airglow" | "oxygen-airglow";

/** The stop each tone uses. */
export const TONE_STOP: Record<Tone, StopName> = {
  "deep-space": "deep-space-200",
  "aurora-green": "aurora-green-400",
  "aurora-pink": "aurora-pink-400",
  "sodium-airglow": "sodium-airglow-400",
  "oxygen-airglow": "oxygen-airglow-400",
};

/** The stop the words of a toned pill use: the tone palette's 50 (deep space 50 is the accent ink). */
export const TONE_INK: Record<Tone, StopName> = {
  "deep-space": "deep-space-50",
  "aurora-green": "aurora-green-50",
  "aurora-pink": "aurora-pink-50",
  "sodium-airglow": "sodium-airglow-50",
  "oxygen-airglow": "oxygen-airglow-50",
};

/** The tones a pill may take: the default look and the three that carry a category. Named by colour, never by hue. */
export type PillTone = Extract<Tone, "deep-space" | "aurora-green" | "sodium-airglow" | "oxygen-airglow">;

export const TONE_LABEL: Record<Tone, string> = {
  "deep-space": "Deep space",
  "aurora-green": "Aurora green",
  "aurora-pink": "Aurora pink",
  "sodium-airglow": "Sodium airglow",
  "oxygen-airglow": "Oxygen airglow",
};

/** The Dart enum member for a tone: `aurora-pink` is `AstrTone.auroraPink`. */
export const dartTone = (tone: Tone): string => tone.replace(/-(\w)/g, (_, c: string) => c.toUpperCase());

/**
 * Durations in milliseconds by spacing step: T(f) = round(f^1.5) ms, Kepler's third law. PROPOSAL.
 * f13 to f144 are the interface steps; f1 to f8 are the derivation only. Mirrors --time-f* in scale.css;
 * check-docs.mjs fails if they drift. There is no Dart mirror yet, by design.
 */
export const TIME = {
  f1: 1, f2: 3, f3: 5, f5: 11, f8: 23, f13: 47, f21: 96, f34: 198, f55: 408, f89: 840, f144: 1728,
} as const;

/** Control points (x1, y1, x2, y2) of the three orbit curves, fitted to the Kepler-equation profiles. Mirrors --ease-orbit-* in scale.css. */
export const EASE_ORBIT = {
  in: [0.358, 0, 0.667, 0.484],
  out: [0.325, 0.519, 0.637, 1],
  inOut: [0.357, 0, 0.629, 1],
} as const;

/**
 * Springs from a damped harmonic oscillator with natural period t0 = TIME.f55. The linear() lists are sampled over
 * the horizon, TIME.f89, so they are valid only with a duration of TIME.f89. PROPOSAL. Mirrors --ease-spring* in scale.css
 * when the build delivers them as tokens; the strings stay here in both cases so an inline style is always possible.
 */
export const SPRING = {
  t0: TIME.f55,
  horizon: TIME.f89,
  bouncy: {
    zeta: 0.381966011,
    linear: "linear(0, 0.0081, 0.0312, 0.0675, 0.1153, 0.1727, 0.2378, 0.3089, 0.3843, 0.4624, 0.5418, 0.6209, 0.6986, 0.7739, 0.8456, 0.913, 0.9755, 1.0325, 1.0836, 1.1286, 1.1673, 1.1997, 1.2258, 1.246, 1.2603, 1.2691, 1.2728, 1.2718, 1.2666, 1.2576, 1.2454, 1.2304, 1.2132, 1.1942, 1.1739, 1.1527, 1.1311, 1.1095, 1.0881, 1.0674, 1.0475, 1.0287, 1.0113, 0.9953, 0.9809, 0.9681, 0.9571, 0.9478, 0.9402, 0.9342, 0.9299, 0.9271, 0.9257, 0.9256, 0.9267, 0.9289, 0.932, 0.9359, 0.9404, 0.9455, 0.951, 0.9567, 0.9626, 0.9685, 0.9743, 0.9801, 0.9856, 0.9908, 0.9956, 1.0001, 1.0042, 1.0078, 1.0109, 1.0136, 1.0158, 1.0175, 1.0188, 1.0197, 1.0202, 1.0203, 1.0201, 1.0196, 1.0188, 1.0178, 1.0166, 1.0153, 1.0138, 1.0123, 1.0107, 1.0091, 1.0074, 1.0059, 1.0044, 1.0029, 1.0016, 1.0003, 0.9992, 0.9981, 0.9972, 0.9965, 1)",
  },
  soft: {
    zeta: 0.618033989,
    linear: "linear(0, 0.0081, 0.0306, 0.065, 0.109, 0.1604, 0.2174, 0.2783, 0.3414, 0.4054, 0.4693, 0.532, 0.5927, 0.6508, 0.7057, 0.7571, 0.8046, 0.8481, 0.8875, 0.9228, 0.9541, 0.9814, 1.0049, 1.0249, 1.0415, 1.0549, 1.0655, 1.0735, 1.0791, 1.0826, 1.0844, 1.0845, 1.0833, 1.0809, 1.0776, 1.0736, 1.0691, 1.0641, 1.0589, 1.0535, 1.048, 1.0427, 1.0374, 1.0324, 1.0276, 1.023, 1.0188, 1.015, 1.0114, 1.0082, 1.0054, 1.0029, 1.0007, 0.9988, 0.9973, 0.996, 0.995, 0.9942, 0.9936, 0.9932, 0.9929, 0.9928, 0.9929, 0.993, 0.9933, 0.9936, 0.9939, 0.9943, 0.9948, 0.9952, 0.9957, 0.9961, 0.9966, 0.997, 0.9974, 0.9978, 0.9982, 0.9985, 0.9989, 0.9992, 0.9994, 0.9996, 0.9998, 1, 1.0002, 1.0003, 1.0004, 1.0005, 1.0005, 1.0006, 1.0006, 1.0006, 1.0006, 1.0006, 1.0006, 1.0006, 1.0005, 1.0005, 1.0005, 1)",
  },
} as const;
