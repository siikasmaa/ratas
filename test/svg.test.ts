import { expect, test } from "bun:test";
import { parseDrivetrain } from "../src/drivetrain.ts";
import { bandSvg, chainPath, drivetrainSvg, pitchRadius, sprocketPath } from "../src/svg.ts";
import { parseWheel } from "../src/wheel.ts";

const wheel = parseWheel("700x28");
const compact = parseDrivetrain("50/34", "11-34", 12);
const count = (text: string, needle: string) => text.split(needle).length - 1;

test("pitch radius follows the half-inch chain", () => {
  // Circumference is close to teeth × pitch for large sprockets.
  expect(pitchRadius(50)).toBeCloseTo((50 * 12.7) / (2 * Math.PI), 0);
  expect(pitchRadius(11)).toBeCloseTo(22.54, 1);
});

test("a sprocket outline has four corners per tooth", () => {
  const path = sprocketPath(0, 0, 11);
  expect(count(path, "L") + 1).toBe(44);
  expect(path).toEndWith("Z");
});

test("the chain wraps more than half of the larger sprocket", () => {
  // Large-arc flags: ring arc first, cog arc second.
  const flags = (path: string) => [...path.matchAll(/A\S+ \S+ 0 (\d) 1/g)].map((m) => m[1]);
  expect(flags(chainPath(0, 410, 0, 11, 50))).toEqual(["1", "0"]);
  expect(flags(chainPath(0, 410, 0, 52, 32))).toEqual(["0", "1"]);
});

test("the tour draws one chain and one readout per gear in the sequence", () => {
  const svg = drivetrainSvg(compact, { wheel, cadence: 90 });
  expect(count(svg, "stroke-dashoffset")).toBe(16);
  expect(count(svg, "<g")).toBe(count(svg, "</g>"));
  expect(svg).toContain(">34×34</text>");
  expect(svg).toContain(">50×11</text>");
  expect(svg).toContain("front shift");
});

test("the cassette animation closes on a whole number of turns", () => {
  const svg = drivetrainSvg(compact, { wheel, cadence: 90 });
  const values = /type="rotate" values="([^"]+)"/.exec(svg)![1]!.split(";");
  expect(values).toHaveLength(17);
  const last = Number(values.at(-1)!.split(" ")[0]);
  expect(last % 360).toBe(0);
  expect(last).toBeGreaterThan(0);
});

test("the cranks turn at the cadence, slowed down", () => {
  const crankPeriod = (svg: string) => Number(/type="rotate" from="[^"]+" to="[^"]+" dur="([\d.]+)s"/.exec(svg)![1]);
  const gear = { ring: 50, cog: 17 };
  expect(crankPeriod(drivetrainSvg(compact, { wheel, cadence: 90, gear }))).toBe(4);
  expect(crankPeriod(drivetrainSvg(compact, { wheel, cadence: 60, gear }))).toBe(6);
  expect(crankPeriod(drivetrainSvg(compact, { wheel, cadence: 120, gear, slowdown: 2 }))).toBe(1);

  const svg = drivetrainSvg(compact, { wheel, cadence: 75, gear });
  expect(svg).toContain(">75<tspan");
  expect(svg).toContain("slowed 6×");
});

test("a single gear is drawn without the tour", () => {
  const svg = drivetrainSvg(compact, { wheel, cadence: 90, gear: { ring: 50, cog: 17 } });
  expect(count(svg, "stroke-dashoffset")).toBe(1);
  expect(svg).not.toContain('attributeName="opacity"');
  expect(() => drivetrainSvg(compact, { wheel, cadence: 90, gear: { ring: 50, cog: 18 } })).toThrow(/not a gear/);
});

test("band chart has one bar per gear, moving right", () => {
  const svg = bandSvg(compact, { wheel, cadence: 90, band: [80, 100] });
  const bars = [...svg.matchAll(/<rect x="([\d.]+)" y="[\d.]+" width="([\d.]+)" height="14"/g)];
  expect(bars).toHaveLength(16);
  const starts = bars.map((m) => Number(m[1]));
  expect(starts).toEqual([...starts].sort((a, b) => a - b));
  expect(bars.every((m) => Number(m[2]) > 0)).toBe(true);
  expect(svg).toContain("▲ 50×19");
});
