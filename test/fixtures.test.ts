import { expect, test } from "bun:test";
import { decodeDfly } from "../src/di2.ts";
import { encodeButtons, encodeStatus, type ObcButton, readAppMessages } from "../src/obc.ts";
import { ftmsReading, ftmsResponse, ftmsSimulation, ftmsTargetPower, heartRateBeats, zwiftGearRatio, zwiftGrade, zwiftReading, zwiftTargetPower } from "../src/trainer.ts";
import { decodeClick } from "../src/zwift.ts";
import click from "../fixtures/click.json";
import dfly from "../fixtures/dfly.json";
import obc from "../fixtures/obc.json";
import trainer from "../fixtures/trainer.json";

// The same files are read by the Swift tests in apple/RatasKit, so that the two decoders agree.

test("D-Fly fixtures", () => {
  for (const { bytes, frame } of dfly) expect(decodeDfly(bytes)).toEqual(frame as ReturnType<typeof decodeDfly>);
});

test("OpenBikeControl fixtures", () => {
  for (const { states, bytes } of obc.buttons) expect(Array.from(encodeButtons(states as [ObcButton, number][]))).toEqual(bytes);
  for (const { battery, ready, bytes } of obc.status) expect(Array.from(encodeStatus(battery, ready))).toEqual(bytes);
  for (const { bytes, messages, rest } of obc.read) expect(readAppMessages(bytes)).toEqual({ messages, rest } as ReturnType<typeof readAppMessages>);
});

test("Zwift Click fixtures", () => {
  for (const { bytes, report } of click) expect(decodeClick(bytes)).toEqual(report as ReturnType<typeof decodeClick>);
});

test("trainer fixtures", () => {
  const encoders: Record<string, (value: number) => number[]> = {
    "zwift gearRatio": zwiftGearRatio,
    "zwift grade": zwiftGrade,
    "zwift targetPower": zwiftTargetPower,
    "ftms targetPower": ftmsTargetPower,
    "ftms grade": ftmsSimulation,
  };
  for (const { protocol, command, value, bytes } of trainer.commands) expect(encoders[`${protocol} ${command}`]!(value)).toEqual(bytes);
  for (const { protocol, bytes, reading } of trainer.readings) expect((protocol === "zwift" ? zwiftReading : ftmsReading)(bytes)).toEqual(reading);
  for (const { bytes, beats } of trainer.heartRate) expect(heartRateBeats(bytes)).toBe(beats);
  for (const { bytes, response } of trainer.responses) expect(ftmsResponse(bytes)).toEqual(response);
});
