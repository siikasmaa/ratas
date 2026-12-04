/**
 * The Zwift Click over Bluetooth LE. The Click v2 is a pair of pucks, each
 * a Bluetooth device of its own: the left has four arrows and minus, the
 * right has A, B, Y, Z and plus. The original Click is one unit with plus
 * and minus.
 *
 * Zwift locks the left puck of a v2: about a minute after the greeting it
 * says it has stopped, unless the Zwift app has connected to it within the
 * last day or so. Nothing here gets around that.
 *
 * Zwift publishes none of this. The layout comes from the BikeControl
 * project and has not been confirmed by this project on hardware.
 *
 * https://github.com/jonasbark/swiftcontrol
 */

/** The service of the original Click. */
export const ZWIFT_SERVICE = "00000001-19ca-4651-86e5-fa29dcdd09d1";
/** The service of the Click v2. Its characteristics are the same three. */
export const ZWIFT_SERVICE_V2 = "0000fc82-0000-1000-8000-00805f9b34fb";
/** Notifies the button and battery reports. */
export const ZWIFT_ASYNC = "00000002-19ca-4651-86e5-fa29dcdd09d1";
/** Takes the greeting. */
export const ZWIFT_SYNC_RX = "00000003-19ca-4651-86e5-fa29dcdd09d1";
/** Indicates the answer to the greeting. */
export const ZWIFT_SYNC_TX = "00000004-19ca-4651-86e5-fa29dcdd09d1";

/** Bluetooth company identifier at the start of the manufacturer data. The byte after it is one of {@link ZWIFT_CLICK_TYPES}. */
export const ZWIFT_COMPANY_ID = 0x094a;
export const ZWIFT_CLICK_TYPES = { original: 0x09, right: 0x0a, left: 0x0b } as const;

const RIDE_ON = [0x52, 0x69, 0x64, 0x65, 0x4f, 0x6e];

/** "RideOn". A Click reports nothing until its greeting is written to {@link ZWIFT_SYNC_RX}; sent without a key, the reports come unencrypted. */
export const ZWIFT_GREETING: readonly number[] = RIDE_ON;
export const ZWIFT_GREETING_V2: readonly number[] = [...RIDE_ON, 0x02, 0x03];

/** The bit of each button in a v2 report. A cleared bit is a held button. */
export const CLICK_BUTTONS = {
  left: 0x0001,
  up: 0x0002,
  right: 0x0004,
  down: 0x0008,
  a: 0x0010,
  b: 0x0020,
  y: 0x0040,
  z: 0x0080,
  minus: 0x0100,
  plus: 0x1000,
} as const;

export type ClickButton = keyof typeof CLICK_BUTTONS;

export const CLICK_SIDES: Record<"left" | "right", readonly ClickButton[]> = {
  left: ["left", "up", "right", "down", "minus"],
  right: ["a", "b", "y", "z", "plus"],
};

export type ClickReport =
  /** Sent on every change and repeated while a button is held. `held` is in the order of {@link CLICK_BUTTONS}. */
  | { type: "buttons"; held: ClickButton[] }
  | { type: "battery"; percent: number }
  /** Sent while nothing happens. */
  | { type: "idle" }
  /** A locked puck has stopped reporting. */
  | { type: "stopped" };

/** The varint fields of a protobuf message by field number, or null when it is cut short. Fields of other kinds are skipped. */
function varintFields(bytes: number[]): Map<number, number> | null {
  const fields = new Map<number, number>();
  let at = 0;
  const varint = () => {
    let value = 0;
    for (let shift = 0; shift < 35; shift += 7) {
      const byte = bytes[at++];
      if (byte === undefined) return null;
      value += (byte & 0x7f) * 2 ** shift;
      if (byte < 0x80) return value;
    }
    return null;
  };
  while (at < bytes.length) {
    const key = varint();
    if (key === null) return null;
    const kind = key & 7;
    const value = kind === 0 || kind === 2 ? varint() : 0;
    if (value === null) return null;
    if (kind === 0) fields.set(Math.floor(key / 8), value);
    else if (kind === 1) at += 8;
    else if (kind === 2) at += value;
    else if (kind === 5) at += 4;
    else return null;
    if (at > bytes.length) return null;
  }
  return fields;
}

/** Decodes a notification of {@link ZWIFT_ASYNC}: a type byte followed by a protobuf message. Null for anything else, such as the answer to the greeting. */
export function decodeClick(bytes: ArrayLike<number>): ClickReport | null {
  const [type, ...message] = Array.from(bytes);
  if (type === 0x15) return { type: "idle" };
  if (type === 0xff) return message[0] === 0x05 ? { type: "stopped" } : null;
  if (type !== 0x23 && type !== 0x37 && type !== 0x19) return null;
  const fields = varintFields(message);
  if (!fields) return null;
  if (type === 0x19) {
    const percent = fields.get(1);
    return percent === undefined ? null : { type: "battery", percent };
  }
  const names = Object.keys(CLICK_BUTTONS) as ClickButton[];
  if (type === 0x23) {
    const map = fields.get(1);
    if (map === undefined) return null;
    return { type: "buttons", held: names.filter((name) => Math.floor(map / CLICK_BUTTONS[name]) % 2 === 0) };
  }
  // The original Click: plus and minus as fields 1 and 2. Zero is held, and a field left out of a protobuf message reads as zero.
  const original: Partial<Record<ClickButton, number>> = { plus: 1, minus: 2 };
  return { type: "buttons", held: names.filter((name) => original[name] !== undefined && (fields.get(original[name]) ?? 0) === 0) };
}
