import { expect, test } from "bun:test";
import { heat, hex } from "../src/color.ts";

test("the ramp runs from blue to red and clamps", () => {
  expect(hex(heat(0))).toBe("#4f8cff");
  expect(hex(heat(1))).toBe("#ff5a5f");
  expect(heat(-1)).toEqual(heat(0));
  expect(heat(2)).toEqual(heat(1));
  expect(hex(heat(1 / 3))).toBe("#2fd6a3");
});
