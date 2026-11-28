/** Wheel size parsing: turns a tyre description into a rolling circumference. */

export interface Wheel {
  /** The input, normalised for display. */
  label: string;
  /** Bead seat diameter in mm (ISO 5775), or null when a circumference was given directly. */
  bead: number | null;
  /** Tyre width in mm, or null when a circumference was given directly. */
  width: number | null;
  /** Rolling circumference in mm. */
  circumference: number;
}

/** Bead seat diameters for the traditional size names. */
const BEAD: Record<string, number> = {
  "700c": 622,
  "700": 622,
  "29": 622,
  "28": 622,
  "650b": 584,
  "27.5": 584,
  "650c": 571,
  "26": 559,
  "24": 507,
  "20": 406,
  "16": 305,
};

const round = (n: number) => Math.round(n * 10) / 10;

/**
 * Parses a wheel description.
 *
 * Accepted forms:
 * - ISO: `28-622`
 * - French: `700x28c`, `700x28`, `650bx47`
 * - Inch: `29x2.25`, `27.5x2.4`, `26x2.0`
 * - A measured circumference: `2105mm`
 *
 * The circumference is estimated as π × (bead + 2 × width). A real tyre
 * squashes a little under load, so a roll-out measurement is more accurate.
 */
export function parseWheel(input: string): Wheel {
  const s = input.trim().toLowerCase().replace(/\s+/g, "");

  const direct = /^(\d{3,4}(?:\.\d+)?)mm$/.exec(s);
  if (direct) {
    const circumference = Number(direct[1]);
    return { label: `${circumference} mm`, bead: null, width: null, circumference };
  }

  const iso = /^(\d{2,3})-(\d{3})$/.exec(s);
  if (iso) return fromBead(Number(iso[2]), Number(iso[1]));

  const named = /^(\d+(?:\.\d+)?[abc]?)x(\d+(?:\.\d+)?)c?$/.exec(s);
  if (named) {
    const size = named[1]!;
    const bead = BEAD[size];
    if (bead === undefined) throw new Error(`Unknown wheel size "${size}" in "${input}"`);
    const raw = Number(named[2]);
    // Widths below 10 can only be inches: no tyre is 2.25 mm wide.
    const width = raw < 10 ? raw * 25.4 : raw;
    return fromBead(bead, width);
  }

  throw new Error(`Cannot read wheel size "${input}". Try 700x28, 28-622, 29x2.25 or 2105mm.`);
}

function fromBead(bead: number, width: number): Wheel {
  if (width <= 0 || bead <= 0) throw new Error("Wheel dimensions must be positive");
  return {
    label: `${round(width)}-${bead}`,
    bead,
    width: round(width),
    circumference: round(Math.PI * (bead + 2 * width)),
  };
}
