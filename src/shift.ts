/**
 * Sequential shifting: the best single path from the lowest gear to the
 * highest, in the manner of an electronic groupset's synchronised shift mode.
 */

import type { Drivetrain } from "./drivetrain.ts";
import { type Gear, gearGrid } from "./gears.ts";
import type { Wheel } from "./wheel.ts";

export interface Step {
  gear: Gear;
  /** Increase in ratio over the previous gear, in percent. Zero for the first gear. */
  jump: number;
  /**
   * Set when reaching this gear takes a front shift: the number of cogs the
   * rear derailleur moves towards larger cogs at the same time to soften it.
   */
  frontShift: { from: number; to: number; cogsBack: number } | null;
}

export interface Sequence {
  steps: Step[];
  /** Largest jump between consecutive gears, in percent. */
  maxJump: number;
  /** Mean jump, in percent. */
  meanJump: number;
}

interface Candidate {
  path: { ring: number; index: number }[];
  crossed: number;
  maxJump: number;
  roughness: number;
}

/**
 * Finds the sequence that climbs every chainring in turn. For each ring it
 * tries every cog as the point to shift the front, lands on the first gear
 * of the next ring that is noticeably harder than the one just left (a
 * landing within `minJump` percent would be a wasted shift), and keeps the
 * path that, in order of importance:
 *
 * 1. uses the fewest cross-chained gears,
 * 2. has the smallest largest jump,
 * 3. has the most even jumps overall.
 */
export function shiftSequence(d: Drivetrain, wheel: Wheel, minJump = 3): Sequence {
  const grid = gearGrid(d, wheel);
  let best: Candidate | null = null;

  const consider = (path: Candidate["path"]) => {
    const gears = path.map((p) => grid[p.ring]![p.index]!);
    let maxJump = 0;
    let roughness = 0;
    for (let i = 1; i < gears.length; i++) {
      const jump = Math.log(gears[i]!.ratio / gears[i - 1]!.ratio);
      maxJump = Math.max(maxJump, jump);
      roughness += jump * jump;
    }
    const c: Candidate = { path, crossed: gears.filter((g) => g.crossChained).length, maxJump, roughness };
    if (
      !best ||
      c.crossed < best.crossed ||
      (c.crossed === best.crossed &&
        (c.maxJump < best.maxJump - 1e-9 ||
          (Math.abs(c.maxJump - best.maxJump) <= 1e-9 && c.roughness < best.roughness)))
    ) {
      best = c;
    }
  };

  const walk = (ring: number, entry: number, path: Candidate["path"]) => {
    const row = grid[ring]!;
    if (ring === grid.length - 1) {
      const rest = row.slice(entry).map((_, i) => ({ ring, index: entry + i }));
      consider([...path, ...rest]);
      return;
    }
    const next = grid[ring + 1]!;
    const sofar = [...path];
    for (let exit = entry; exit < row.length; exit++) {
      sofar.push({ ring, index: exit });
      const landing = next.findIndex((g) => g.ratio > row[exit]!.ratio * (1 + Math.max(minJump, 1e-7) / 100));
      if (landing >= 0) walk(ring + 1, landing, sofar);
    }
  };
  walk(0, 0, []);

  // Rings a tooth or two apart may never clear minJump. Any harder gear will do then.
  if (!best) return shiftSequence(d, wheel, 0);
  const chosen = (best as Candidate).path;
  const steps: Step[] = chosen.map((p, i) => {
    const gear = grid[p.ring]![p.index]!;
    const prev = chosen[i - 1];
    if (!prev) return { gear, jump: 0, frontShift: null };
    const before = grid[prev.ring]![prev.index]!;
    return {
      gear,
      jump: (gear.ratio / before.ratio - 1) * 100,
      frontShift:
        prev.ring === p.ring ? null : { from: before.ring, to: gear.ring, cogsBack: prev.index - p.index },
    };
  });

  const jumps = steps.slice(1).map((s) => s.jump);
  return {
    steps,
    maxJump: Math.max(0, ...jumps),
    meanJump: jumps.length ? jumps.reduce((a, b) => a + b, 0) / jumps.length : 0,
  };
}
