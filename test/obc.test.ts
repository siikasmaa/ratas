import { expect, test } from "bun:test";
import { encodeButtons, encodeStatus, obcButtonName, readAppMessages } from "../src/obc.ts";

const ascii = (s: string) => Array.from(new TextEncoder().encode(s));
const appInfo = [0x04, 0x01, 8, ...ascii("mywhoosh"), 5, ...ascii("5.7.0"), 3, 0x01, 0x02, 0x37];

test("button state", () => {
  expect(Array.from(encodeButtons([["shiftUp", 1]]))).toEqual([0x01, 0x01, 0x01]);
  expect(Array.from(encodeButtons([["shiftDown", 0], ["cameraView", 3]]))).toEqual([0x01, 0x02, 0x00, 0x40, 0x03]);
  expect(obcButtonName(0x37)).toBe("uTurn");
  expect(obcButtonName(0x7f)).toBeUndefined();
});

test("device status", () => {
  expect(Array.from(encodeStatus(81.6, true))).toEqual([0x02, 82, 1]);
  expect(Array.from(encodeStatus(null, false))).toEqual([0x02, 0xff, 0]);
});

test("app information", () => {
  expect(readAppMessages(appInfo)).toEqual({
    messages: [{ type: "appInfo", appId: "mywhoosh", appVersion: "5.7.0", buttons: [0x01, 0x02, 0x37] }],
    rest: [],
  });
});

test("several messages in one read", () => {
  const { messages, rest } = readAppMessages([0x00, ...appInfo, 0x03, 0x02, 0x00, 0x80, 0x00]);
  expect(messages.map((m) => m.type)).toEqual(["keepAlive", "appInfo", "haptic", "keepAlive"]);
  expect(messages[2]).toEqual({ type: "haptic", pattern: 2, duration: 0, intensity: 0x80 });
  expect(rest).toEqual([]);
});

test("a message cut short waits for the rest", () => {
  for (let cut = 1; cut < appInfo.length; cut++) {
    const first = readAppMessages(appInfo.slice(0, cut));
    expect(first.messages).toEqual([]);
    expect(readAppMessages([...first.rest, ...appInfo.slice(cut)]).messages).toHaveLength(1);
  }
  expect(readAppMessages([0x00, 0x03, 0x01])).toEqual({ messages: [{ type: "keepAlive" }], rest: [0x03, 0x01] });
});

test("an unknown type takes the rest of the read", () => {
  expect(readAppMessages([0x00, 0x7e, 0x01, 0x02])).toEqual({
    messages: [{ type: "keepAlive" }, { type: "unknown", bytes: [0x7e, 0x01, 0x02] }],
    rest: [],
  });
});
