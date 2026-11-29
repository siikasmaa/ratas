/**
 * Shimano Di2 over Bluetooth LE: the parts that are plain data handling.
 *
 * Shimano publishes none of this. The service layout and the D-Fly frame
 * come from community reverse engineering and have not been confirmed by
 * this project on hardware. Where the gear position sits is not known at
 * all, which is why {@link learnRules} works it out from samples.
 */

/** Tail of every Shimano UUID. The bytes spell `SHIMANO_BLE`. */
const BASE = "-5348-494d-414e-4f5f424c4500";

export const shimanoUuid = (short: number): string => `0000${short.toString(16).padStart(4, "0")}${BASE}`;

/** Shimano's Bluetooth company identifier, found in advertisements. */
export const SHIMANO_COMPANY_ID = 0x044a;

/** "Shimano Bicycle Information": what bike computers read. */
export const SBI_SERVICE = shimanoUuid(0x18ef);

/** The E-TUBE settings service. ratas lists it and never writes to it. */
export const ETUBE_SERVICE = shimanoUuid(0x18ff);

export const SBI_NAMES: Record<string, string> = {
  "2ac0": "feature",
  "2ac1": "periodic information",
  "2ac2": "D-Fly channels",
  "2ac3": "D-Fly switch",
  "2ac4": "control point",
  "2ac5": "system serial",
};

/** The four hex digits that tell Shimano characteristics apart, or the whole UUID for others. */
export function shortId(uuid: string): string {
  const u = uuid.toLowerCase();
  return u.endsWith(BASE) || u.endsWith("-0000-1000-8000-00805f9b34fb") ? u.slice(4, 8) : u;
}

export const toHex = (bytes: ArrayLike<number>): string =>
  Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join(" ");

/** Which bytes of `next` differ from `prev`. Bytes beyond the end of `prev` count as changed. */
export function changedBytes(prev: ArrayLike<number> | undefined, next: ArrayLike<number>): boolean[] {
  return Array.from(next, (b, i) => !prev || i >= prev.length || prev[i] !== b);
}

export type ChannelState = "idle" | "released" | "short" | "long" | "double";

export interface DflyFrame {
  counter: number;
  /** State of D-Fly channels 1 to 4, in order. */
  channels: ChannelState[];
}

/**
 * Decodes a D-Fly report: a counter followed by one byte per channel.
 * A high nibble of F means the channel has nothing to report, and the
 * bits 0x10, 0x20 and 0x40 mean a short, long and double press.
 */
export function decodeDfly(bytes: ArrayLike<number>): DflyFrame | null {
  if (bytes.length < 2 || bytes.length > 9) return null;
  const channels = Array.from(bytes).slice(1).map((v): ChannelState => {
    if (v >> 4 === 0xf) return "idle";
    if (v & 0x10) return "short";
    if (v & 0x20) return "long";
    if (v & 0x40) return "double";
    return "released";
  });
  return { counter: bytes[0]!, channels };
}

/**
 * Frames are grouped by where they came from and how long they are, because
 * one characteristic may carry several kinds of report.
 */
export const frameKey = (source: string, bytes: ArrayLike<number>): string => `${source}/${bytes.length}`;

/** The most recent frame of every kind, by {@link frameKey}. */
export type Snapshot = Record<string, number[]>;

/** The rider says "I am in position `index` now", and this is what the bike was sending. */
export interface Sample {
  index: number;
  frames: Snapshot;
}

/** Where a position is found in the frames: `index = sign × value + offset`. */
export interface Rule {
  key: string;
  byte: number;
  /** The whole byte, or its low or high four bits. */
  part: "byte" | "low" | "high";
  sign: 1 | -1;
  offset: number;
}

const pick = (value: number, part: Rule["part"]): number =>
  part === "byte" ? value : part === "low" ? value & 0x0f : value >> 4;

/**
 * Finds every place in the frames that tracks the sampled positions, counting
 * either up or down. At least two samples with different positions are needed.
 * Whole bytes are listed before half bytes, and a half byte is left out when
 * its whole byte already fits. More samples leave fewer candidates.
 */
export function learnRules(samples: Sample[]): Rule[] {
  const first = samples[0];
  if (!first || new Set(samples.map((s) => s.index)).size < 2) return [];
  const rules: Rule[] = [];
  for (const part of ["byte", "low", "high"] as const) {
    for (const [key, bytes] of Object.entries(first.frames)) {
      for (let byte = 0; byte < bytes.length; byte++) {
        for (const sign of [1, -1] as const) {
          const offset = first.index - sign * pick(bytes[byte]!, part);
          const rule: Rule = { key, byte, part, sign, offset };
          const whole = rules.some((r) => r.part === "byte" && r.key === key && r.byte === byte);
          if (!whole && samples.every((s) => applyRule(rule, s.frames) === s.index)) rules.push(rule);
        }
      }
    }
  }
  return rules;
}

/** The position a rule reads from a snapshot, or null when its frame has not been seen. */
export function applyRule(rule: Rule, frames: Snapshot): number | null {
  const value = frames[rule.key]?.[rule.byte];
  return value === undefined ? null : rule.sign * pick(value, rule.part) + rule.offset;
}
