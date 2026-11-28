import { expect, test } from "bun:test";
import { parseWheel } from "../src/wheel.ts";

test("ISO size", () => {
  const w = parseWheel("28-622");
  expect(w.bead).toBe(622);
  expect(w.width).toBe(28);
  expect(w.circumference).toBeCloseTo(Math.PI * 678, 1);
});

test("French size, with and without the c", () => {
  expect(parseWheel("700x28c")).toEqual(parseWheel("28-622"));
  expect(parseWheel("700x28")).toEqual(parseWheel("28-622"));
  expect(parseWheel("700C x 28")).toEqual(parseWheel("28-622"));
});

test("650b", () => {
  expect(parseWheel("650bx47").bead).toBe(584);
});

test("inch sizes convert the width to millimetres", () => {
  const w = parseWheel("29x2.25");
  expect(w.bead).toBe(622);
  expect(w.width).toBeCloseTo(57.2, 1);
  expect(parseWheel("27.5x2.4").bead).toBe(584);
  expect(parseWheel("26x2.0").bead).toBe(559);
});

test("measured circumference is used as given", () => {
  const w = parseWheel("2105mm");
  expect(w.circumference).toBe(2105);
  expect(w.bead).toBeNull();
});

test("rejects nonsense", () => {
  expect(() => parseWheel("big")).toThrow();
  expect(() => parseWheel("123x28")).toThrow(/Unknown wheel size/);
});
