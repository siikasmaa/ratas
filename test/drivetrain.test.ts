import { expect, test } from "bun:test";
import { describe, estimateCogs, knownCassettes, parseCassette, parseDrivetrain, parseRings } from "../src/drivetrain.ts";

test("rings are sorted smallest first whichever way they are written", () => {
  expect(parseRings("50/34")).toEqual([34, 50]);
  expect(parseRings("34/50")).toEqual([34, 50]);
  expect(parseRings("40")).toEqual([40]);
  expect(parseRings("52,39,30")).toEqual([30, 39, 52]);
});

test("rings reject bad input", () => {
  expect(() => parseRings("50/50")).toThrow();
  expect(() => parseRings("big")).toThrow();
  expect(() => parseRings("3")).toThrow();
  expect(() => parseRings("50/40/30/20")).toThrow();
});

test("a known range resolves to the catalogue cassette", () => {
  const c = parseCassette("11-34", 11);
  expect(c.estimated).toBe(false);
  expect(c.cogs).toEqual([11, 13, 15, 17, 19, 21, 23, 25, 27, 30, 34]);
});

test("without a speed count the 12-speed cassette wins", () => {
  expect(parseCassette("11-34").cogs).toHaveLength(12);
  expect(parseCassette("11-28").cogs).toHaveLength(11);
});

test("an explicit list is taken as written", () => {
  const c = parseCassette("28,24,21,19,17,15,14,13,12,11");
  expect(c.cogs).toEqual([11, 12, 13, 14, 15, 17, 19, 21, 24, 28]);
  expect(c.estimated).toBe(false);
});

test("an unknown range is estimated", () => {
  const c = parseCassette("11-42", 11);
  expect(c.estimated).toBe(true);
  expect(c.cogs).toHaveLength(11);
  expect(c.cogs[0]).toBe(11);
  expect(c.cogs.at(-1)).toBe(42);
});

test("estimated cogs strictly increase, even when packed tight", () => {
  for (const [min, max, n] of [[11, 42, 11], [11, 23, 12], [12, 25, 10], [9, 50, 13]] as const) {
    const cogs = estimateCogs(min, max, n);
    expect(cogs).toHaveLength(n);
    expect(cogs[0]).toBe(min);
    expect(cogs.at(-1)).toBe(max);
    for (let i = 1; i < cogs.length; i++) expect(cogs[i]!).toBeGreaterThan(cogs[i - 1]!);
  }
  expect(() => estimateCogs(11, 15, 11)).toThrow();
});

test("every catalogue cassette is consistent with its key", () => {
  for (const key of knownCassettes()) {
    const [range, speeds] = key.split("/");
    const { cogs } = parseCassette(range!, Number(speeds));
    expect(cogs).toHaveLength(Number(speeds));
    expect(`${cogs[0]}-${cogs.at(-1)}`).toBe(range!);
    expect([...cogs].sort((a, b) => a - b)).toEqual(cogs);
    expect(new Set(cogs).size).toBe(cogs.length);
  }
});

test("describe", () => {
  expect(describe(parseDrivetrain("50/34", "11-34", 12))).toBe("50/34 × 11-34 (12s)");
});
