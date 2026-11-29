import { expect, test } from "bun:test";
import { applyRule, changedBytes, decodeDfly, frameKey, learnRules, SBI_SERVICE, shimanoUuid, shortId, toHex } from "../src/di2.ts";

test("uuids", () => {
  expect(SBI_SERVICE).toBe("000018ef-5348-494d-414e-4f5f424c4500");
  expect(shortId(shimanoUuid(0x2ac2))).toBe("2ac2");
  expect(shortId("00002A19-0000-1000-8000-00805F9B34FB")).toBe("2a19");
  expect(shortId("12345678-1234-1234-1234-123456789abc")).toBe("12345678-1234-1234-1234-123456789abc");
});

test("hex and diff", () => {
  expect(toHex(new Uint8Array([0, 15, 255]))).toBe("00 0f ff");
  expect(changedBytes([1, 2, 3], [1, 9, 3, 4])).toEqual([false, true, false, true]);
  expect(changedBytes(undefined, [1, 2])).toEqual([true, true]);
});

test("D-Fly report", () => {
  expect(decodeDfly([0x20, 0xf0, 0xf0, 0xf0, 0xf0])).toEqual({ counter: 0x20, channels: ["idle", "idle", "idle", "idle"] });
  expect(decodeDfly([0x21, 0x10, 0x20, 0x40, 0x00])!.channels).toEqual(["short", "long", "double", "released"]);
  // The counter in the low nibble does not change the reading.
  expect(decodeDfly([0x22, 0x13, 0xf3])!.channels).toEqual(["short", "idle"]);
  expect(decodeDfly([0x01])).toBeNull();
});

test("frames are keyed by source and length", () => {
  expect(frameKey("2ac1", [1, 2, 3])).toBe("2ac1/3");
});

// A made-up report: byte 2 holds the rear position from 1, byte 3 the front in its high nibble.
const report = (rear: number, front: number, noise: number) => ({ "2ac1/5": [0x01, noise, rear + 1, (front << 4) | 0x03, 0x64] });

test("learns where the rear position is", () => {
  const samples = [
    { index: 0, frames: report(0, 0, 7) },
    { index: 4, frames: report(4, 0, 9) },
    { index: 9, frames: report(9, 1, 3) },
  ];
  const rules = learnRules(samples);
  expect(rules).toHaveLength(1);
  expect(rules[0]).toEqual({ key: "2ac1/5", byte: 2, part: "byte", sign: 1, offset: -1 });
  expect(applyRule(rules[0]!, report(6, 1, 0))).toBe(6);
});

test("learns a position that counts the other way, in half a byte", () => {
  // Front ring index 1 is sent as 0, index 0 as 1.
  const frames = (front: number) => ({ "2ac1/2": [0x55, ((1 - front) << 4) | 0x0a] });
  const rules = learnRules([
    { index: 0, frames: frames(0) },
    { index: 1, frames: frames(1) },
  ]);
  expect(rules).toContainEqual({ key: "2ac1/2", byte: 1, part: "high", sign: -1, offset: 1 });
  expect(rules.every((r) => applyRule(r, frames(1)) === 1)).toBe(true);
});

test("needs two different positions, and finds nothing in unrelated bytes", () => {
  expect(learnRules([])).toEqual([]);
  expect(learnRules([{ index: 3, frames: report(3, 0, 1) }, { index: 3, frames: report(3, 0, 2) }])).toEqual([]);
  expect(learnRules([{ index: 0, frames: { a: [5, 5] } }, { index: 1, frames: { a: [5, 5] } }])).toEqual([]);
});

test("a rule gives null until its frame arrives", () => {
  expect(applyRule({ key: "x/1", byte: 0, part: "byte", sign: 1, offset: 0 }, {})).toBeNull();
});
