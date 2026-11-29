/** The colour ramp of the drawings: easy gears cool, hard gears hot. */

export type Rgb = [number, number, number];

const STOPS: Rgb[] = [
  [79, 140, 255],
  [47, 214, 163],
  [255, 210, 63],
  [255, 90, 95],
];

/** Colour at position `t` between 0 (easiest) and 1 (hardest). */
export function heat(t: number): Rgb {
  const x = Math.min(1, Math.max(0, t)) * (STOPS.length - 1);
  const i = Math.min(STOPS.length - 2, Math.floor(x));
  const a = STOPS[i]!;
  const b = STOPS[i + 1]!;
  const f = x - i;
  return [0, 1, 2].map((k) => Math.round(a[k]! + (b[k]! - a[k]!) * f)) as Rgb;
}

export const hex = (c: Rgb): string => `#${c.map((v) => v.toString(16).padStart(2, "0")).join("")}`;
