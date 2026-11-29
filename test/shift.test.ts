import { expect, test } from "bun:test";
import { parseDrivetrain } from "../src/drivetrain.ts";
import { shiftSequence } from "../src/shift.ts";
import { parseWheel } from "../src/wheel.ts";

const wheel = parseWheel("700x28");
const names = (d: ReturnType<typeof parseDrivetrain>) =>
  shiftSequence(d, wheel).steps.map((s) => `${s.gear.ring}x${s.gear.cog}`);

test("a single ring is just the cassette, easiest first", () => {
  const d = parseDrivetrain("40", "10-44");
  const seq = shiftSequence(d, wheel);
  expect(seq.steps.map((s) => s.gear.cog)).toEqual([...d.cogs].reverse());
  expect(seq.steps.every((s) => s.frontShift === null)).toBe(true);
});

test("a double starts at the lowest gear and ends at the highest", () => {
  const seq = names(parseDrivetrain("50/34", "11-34", 12));
  expect(seq[0]).toBe("34x34");
  expect(seq.at(-1)).toBe("50x11");
});

test("ratios only ever go up", () => {
  for (const [rings, cassette] of [["50/34", "11-34"], ["52/36", "11-30"], ["48/35", "10-33"], ["52/39/30", "11-28"], ["46/30", "11-36"]] as const) {
    const { steps } = shiftSequence(parseDrivetrain(rings, cassette), wheel);
    for (let i = 1; i < steps.length; i++) {
      expect(steps[i]!.gear.ratio).toBeGreaterThan(steps[i - 1]!.gear.ratio);
      expect(steps[i]!.jump).toBeGreaterThan(0);
    }
  }
});

test("one front shift per extra ring, softened by the rear", () => {
  const seq = shiftSequence(parseDrivetrain("50/34", "11-34", 12), wheel);
  const fronts = seq.steps.filter((s) => s.frontShift);
  expect(fronts).toHaveLength(1);
  expect(fronts[0]!.frontShift).toMatchObject({ from: 34, to: 50 });
  expect(fronts[0]!.frontShift!.cogsBack).toBeGreaterThan(0);

  const triple = shiftSequence(parseDrivetrain("52/39/30", "11-28"), wheel);
  expect(triple.steps.filter((s) => s.frontShift)).toHaveLength(2);
});

test("cross-chained gears are avoided when the drivetrain allows it", () => {
  const seq = shiftSequence(parseDrivetrain("50/34", "11-34", 12), wheel);
  expect(seq.steps.some((s) => s.gear.crossChained)).toBe(false);
});

test("the front shift is not the worst jump on a compact", () => {
  const seq = shiftSequence(parseDrivetrain("50/34", "11-34", 12), wheel);
  const front = seq.steps.find((s) => s.frontShift)!;
  expect(front.jump).toBeLessThanOrEqual(seq.maxJump);
  expect(seq.maxJump).toBeLessThan(15);
  expect(seq.meanJump).toBeGreaterThan(0);
});

test("the front shift never lands on a near-duplicate gear", () => {
  const seq = shiftSequence(parseDrivetrain("50/34", "11-34", 12), wheel);
  expect(seq.steps.find((s) => s.frontShift)!.jump).toBeGreaterThanOrEqual(3);
});

test("rings one tooth apart still produce a sequence", () => {
  const seq = shiftSequence(parseDrivetrain("40/39", "11-28"), wheel);
  expect(seq.steps.at(-1)!.gear).toMatchObject({ ring: 40, cog: 11 });
});
