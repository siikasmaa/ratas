/** Gear calculations: every chainring and cog combination of a drivetrain. */

import type { Drivetrain } from "./drivetrain.ts";
import type { Wheel } from "./wheel.ts";

export interface Gear {
  ring: number;
  cog: number;
  /** Wheel revolutions per crank revolution. */
  ratio: number;
  /** Metres travelled per crank revolution. */
  development: number;
  /** Diameter in inches of the directly driven wheel this gear is equal to. */
  gearInches: number;
  /**
   * True when the chain runs at an extreme angle: the inner ring with the
   * outermost cogs, or the outer ring with the innermost cogs.
   */
  crossChained: boolean;
}

/** Speed in km/h at a cadence in rpm. */
export const speedAt = (gear: Gear, cadence: number): number => (gear.development * cadence * 60) / 1000;

/** Cadence in rpm needed to hold a speed in km/h. */
export const cadenceAt = (gear: Gear, kmh: number): number => (kmh * 1000) / 60 / gear.development;

/** How many cogs at each end of the cassette count as cross-chained. */
const crossDepth = (cogCount: number): number => Math.round(cogCount / 6);

/**
 * All gears of a drivetrain, as one array per chainring (smallest ring first),
 * each ordered from the lowest gear (largest cog) to the highest.
 */
export function gearGrid(d: Drivetrain, wheel: Wheel): Gear[][] {
  const depth = crossDepth(d.cogs.length);
  const smallCogLimit = d.cogs[depth - 1] ?? 0;
  const largeCogLimit = d.cogs[d.cogs.length - depth] ?? Infinity;
  const lastRing = d.rings.length - 1;

  return d.rings.map((ring, ringIndex) =>
    [...d.cogs].reverse().map((cog) => {
      const ratio = ring / cog;
      return {
        ring,
        cog,
        ratio,
        development: (ratio * wheel.circumference) / 1000,
        gearInches: (ratio * wheel.circumference) / Math.PI / 25.4,
        crossChained:
          lastRing > 0 &&
          ((ringIndex === 0 && cog <= smallCogLimit) || (ringIndex === lastRing && cog >= largeCogLimit)),
      };
    }),
  );
}

/** All gears in one list, lowest first. Ties keep the smaller ring first. */
export function allGears(d: Drivetrain, wheel: Wheel): Gear[] {
  return gearGrid(d, wheel)
    .flat()
    .sort((a, b) => a.ratio - b.ratio || a.ring - b.ring);
}

export interface Summary {
  lowest: Gear;
  highest: Gear;
  /** Highest ratio divided by lowest, as a percentage: 400 means a 4:1 spread. */
  rangePercent: number;
  /** Number of chainring and cog combinations. */
  combinations: number;
  /**
   * Gears left once near-duplicates are merged. Two gears within
   * `tolerance` of each other count as one.
   */
  distinct: number;
}

export function summarise(d: Drivetrain, wheel: Wheel, tolerance = 0.03): Summary {
  const gears = allGears(d, wheel);
  const lowest = gears[0]!;
  const highest = gears.at(-1)!;
  let distinct = 0;
  let last = 0;
  for (const g of gears) {
    if (g.ratio > last * (1 + tolerance)) {
      distinct++;
      last = g.ratio;
    }
  }
  return {
    lowest,
    highest,
    rangePercent: (highest.ratio / lowest.ratio) * 100,
    combinations: gears.length,
    distinct,
  };
}
