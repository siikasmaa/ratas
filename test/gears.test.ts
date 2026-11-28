import { expect, test } from "bun:test";
import { parseDrivetrain } from "../src/drivetrain.ts";
import { allGears, cadenceAt, gearGrid, speedAt, summarise } from "../src/gears.ts";
import { parseWheel } from "../src/wheel.ts";

const wheel = parseWheel("2100mm");
const compact = parseDrivetrain("50/34", "11-34", 12);

test("grid has a row per ring, lowest gear first", () => {
  const grid = gearGrid(compact, wheel);
  expect(grid).toHaveLength(2);
  expect(grid[0]![0]).toMatchObject({ ring: 34, cog: 34, ratio: 1 });
  expect(grid[1]!.at(-1)).toMatchObject({ ring: 50, cog: 11 });
});

test("development, gear inches and speed", () => {
  const g = gearGrid(compact, wheel)[0]![0]!; // 34x34, ratio 1
  expect(g.development).toBeCloseTo(2.1, 6);
  expect(g.gearInches).toBeCloseTo(2100 / Math.PI / 25.4, 6);
  expect(speedAt(g, 90)).toBeCloseTo(11.34, 6);
  expect(cadenceAt(g, speedAt(g, 77))).toBeCloseTo(77, 6);
});

test("cross-chaining is flagged at both extremes of a double", () => {
  const grid = gearGrid(compact, wheel);
  const crossed = grid.flat().filter((g) => g.crossChained).map((g) => `${g.ring}x${g.cog}`);
  expect(crossed.sort()).toEqual(["34x11", "34x12", "50x30", "50x34"]);
});

test("a single ring is never cross-chained", () => {
  const grid = gearGrid(parseDrivetrain("40", "10-44"), wheel);
  expect(grid.flat().some((g) => g.crossChained)).toBe(false);
});

test("the middle ring of a triple is never cross-chained", () => {
  const grid = gearGrid(parseDrivetrain("52/39/30", "11-28"), wheel);
  expect(grid[1]!.some((g) => g.crossChained)).toBe(false);
  expect(grid[0]!.some((g) => g.crossChained)).toBe(true);
  expect(grid[2]!.some((g) => g.crossChained)).toBe(true);
});

test("allGears is sorted by ratio", () => {
  const ratios = allGears(compact, wheel).map((g) => g.ratio);
  expect(ratios).toEqual([...ratios].sort((a, b) => a - b));
  expect(ratios).toHaveLength(24);
});

test("summary", () => {
  const s = summarise(compact, wheel);
  expect(s.lowest).toMatchObject({ ring: 34, cog: 34 });
  expect(s.highest).toMatchObject({ ring: 50, cog: 11 });
  expect(s.rangePercent).toBeCloseTo((50 / 11) * 100, 6);
  expect(s.combinations).toBe(24);
  expect(s.distinct).toBeLessThan(24);
  expect(s.distinct).toBeGreaterThan(12);
});

test("a single ring has no duplicate gears", () => {
  const d = parseDrivetrain("40", "10-44");
  expect(summarise(d, wheel).distinct).toBe(12);
});
