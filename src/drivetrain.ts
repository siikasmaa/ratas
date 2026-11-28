/** Drivetrain description: chainrings and cassette. */

export interface Drivetrain {
  /** Chainring tooth counts, smallest first. */
  rings: number[];
  /** Cassette cog tooth counts, smallest first. */
  cogs: number[];
  /**
   * True when the cogs were estimated from a range because no catalogue
   * cassette matched. The real cassette may differ by a tooth here and there.
   */
  estimated: boolean;
}

/** Catalogue cassettes, keyed by `range/speeds`. */
const CASSETTES: Record<string, number[]> = {
  // Shimano road, 11-speed
  "11-25/11": [11, 12, 13, 14, 15, 16, 17, 19, 21, 23, 25],
  "11-28/11": [11, 12, 13, 14, 15, 17, 19, 21, 23, 25, 28],
  "11-30/11": [11, 12, 13, 14, 15, 17, 19, 21, 24, 27, 30],
  "11-32/11": [11, 12, 13, 14, 16, 18, 20, 22, 25, 28, 32],
  "11-34/11": [11, 13, 15, 17, 19, 21, 23, 25, 27, 30, 34],
  // Shimano road, 12-speed
  "11-30/12": [11, 12, 13, 14, 15, 16, 17, 19, 21, 24, 27, 30],
  "11-34/12": [11, 12, 13, 14, 15, 17, 19, 21, 24, 27, 30, 34],
  "11-36/12": [11, 12, 13, 14, 15, 17, 19, 21, 24, 28, 32, 36],
  // Shimano MTB, 12-speed
  "10-45/12": [10, 12, 14, 16, 18, 21, 24, 28, 32, 36, 40, 45],
  "10-51/12": [10, 12, 14, 16, 18, 21, 24, 28, 33, 39, 45, 51],
  // SRAM road and gravel, 12-speed
  "10-28/12": [10, 11, 12, 13, 14, 15, 16, 17, 19, 21, 24, 28],
  "10-30/12": [10, 11, 12, 13, 14, 15, 17, 19, 21, 24, 27, 30],
  "10-33/12": [10, 11, 12, 13, 14, 15, 17, 19, 21, 24, 28, 33],
  "10-36/12": [10, 11, 12, 13, 15, 17, 19, 21, 24, 28, 32, 36],
  "10-44/12": [10, 11, 13, 15, 17, 19, 21, 24, 28, 32, 38, 44],
  // SRAM Eagle, 12-speed
  "10-50/12": [10, 12, 14, 16, 18, 21, 24, 28, 32, 36, 42, 50],
  "10-52/12": [10, 12, 14, 16, 18, 21, 24, 28, 32, 36, 42, 52],
};

/** The cassette ranges ratas knows by heart, as `range/speeds`. */
export const knownCassettes = (): string[] => Object.keys(CASSETTES);

function teeth(text: string, what: string): number {
  const n = Number(text);
  if (!Number.isInteger(n) || n < 8 || n > 70) {
    throw new Error(`"${text}" is not a plausible ${what} tooth count`);
  }
  return n;
}

/** Parses chainrings such as `50/34`, `34/50` or a single `40`. */
export function parseRings(input: string): number[] {
  const rings = input
    .trim()
    .split(/[/,]/)
    .map((t) => teeth(t, "chainring"));
  if (rings.length > 3) throw new Error("At most three chainrings are supported");
  if (new Set(rings).size !== rings.length) throw new Error("Chainrings must differ");
  return rings.sort((a, b) => a - b);
}

/**
 * Spreads `speeds` cogs between `min` and `max` in equal percentage steps.
 * Small cogs end up one tooth apart and large cogs several, which is how
 * real cassettes are built.
 */
export function estimateCogs(min: number, max: number, speeds: number): number[] {
  if (speeds < 2) throw new Error("A cassette needs at least two cogs");
  if (max - min + 1 < speeds) {
    throw new Error(`${speeds} cogs do not fit between ${min} and ${max} teeth`);
  }
  const cogs: number[] = [];
  for (let i = 0; i < speeds; i++) {
    const ideal = min * (max / min) ** (i / (speeds - 1));
    // Never repeat a cog, and leave room for the ones still to come.
    const low = (cogs[i - 1] ?? min - 1) + 1;
    const high = max - (speeds - 1 - i);
    cogs.push(Math.min(high, Math.max(low, Math.round(ideal))));
  }
  return cogs;
}

/**
 * Parses a cassette.
 *
 * - A full list: `11,12,13,14,15,17,19,21,24,27,30`
 * - A range: `11-34`. With `speeds` the matching catalogue cassette is used.
 *   Without it the widest catalogue cassette for that range is picked. An
 *   unknown range is estimated, see {@link estimateCogs}.
 */
export function parseCassette(input: string, speeds?: number): { cogs: number[]; estimated: boolean } {
  const s = input.trim();
  const range = /^(\d+)-(\d+)$/.exec(s);
  if (!range) {
    const cogs = s.split(/[,\s]+/).map((t) => teeth(t, "cog"));
    if (cogs.length < 2) throw new Error(`Cannot read cassette "${input}". Try 11-34 or a list of cogs.`);
    if (new Set(cogs).size !== cogs.length) throw new Error("Cassette cogs must differ");
    return { cogs: cogs.sort((a, b) => a - b), estimated: false };
  }

  const min = teeth(range[1]!, "cog");
  const max = teeth(range[2]!, "cog");
  if (min >= max) throw new Error(`Cassette range "${input}" must go from small to large`);

  if (speeds !== undefined) {
    const known = CASSETTES[`${min}-${max}/${speeds}`];
    return known
      ? { cogs: [...known], estimated: false }
      : { cogs: estimateCogs(min, max, speeds), estimated: true };
  }
  for (const n of [12, 11]) {
    const known = CASSETTES[`${min}-${max}/${n}`];
    if (known) return { cogs: [...known], estimated: false };
  }
  return { cogs: estimateCogs(min, max, Math.min(12, max - min + 1)), estimated: true };
}

/** Builds a drivetrain from descriptions such as `50/34` and `11-34`. */
export function parseDrivetrain(rings: string, cassette: string, speeds?: number): Drivetrain {
  return { rings: parseRings(rings), ...parseCassette(cassette, speeds) };
}

/** A short label such as `50/34 × 11-34 (12s)`. */
export function describe(d: Drivetrain): string {
  const rings = [...d.rings].reverse().join("/");
  return `${rings} × ${d.cogs[0]}-${d.cogs.at(-1)} (${d.cogs.length}s)`;
}
