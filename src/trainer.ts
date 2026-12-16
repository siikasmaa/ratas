/**
 * A smart trainer over Bluetooth LE, by the standard Fitness Machine Service
 * (FTMS) and by Zwift's own protocol.
 *
 * Zwift's protocol is not published. The messages come from Makinolo's
 * write-up and the projects built on it, and have not been confirmed by this
 * project on a trainer. A trainer that has been greeted over it is said to
 * stop answering FTMS, so a session uses one or the other.
 *
 * https://github.com/incyclist/devices/blob/main/protos/zwift_hub.proto
 */

const uuid16 = (id: number) => `0000${id.toString(16).padStart(4, "0")}-0000-1000-8000-00805f9b34fb`;

export const FTMS_SERVICE = uuid16(0x1826);
export const FTMS_INDOOR_BIKE_DATA = uuid16(0x2ad2);
/** Takes the commands and indicates the answer to each. */
export const FTMS_CONTROL_POINT = uuid16(0x2ad9);
export const FTMS_STATUS = uuid16(0x2ada);
export const HEART_RATE_SERVICE = uuid16(0x180d);
export const HEART_RATE_MEASUREMENT = uuid16(0x2a37);

/** What a trainer says about the ride. A trainer leaves out what it does not measure. */
export interface TrainerReading {
  /** Watts. */
  power?: number;
  /** Revolutions a minute. */
  cadence?: number;
  /** Kilometres an hour, of the flywheel taken as a wheel. */
  speed?: number;
  /** Beats a minute, when the trainer passes on a strap. */
  heartRate?: number;
}

const int16 = (value: number) => {
  const v = Math.max(-32768, Math.min(32767, Math.round(value))) & 0xffff;
  return [v & 0xff, v >> 8];
};

/** Has to be accepted before any other command is. */
export const FTMS_REQUEST_CONTROL: readonly number[] = [0x00];
export const FTMS_START: readonly number[] = [0x07];

/** ERG: the trainer holds this power whatever the cadence. */
export const ftmsTargetPower = (watts: number): number[] => [0x05, ...int16(watts)];

/** Grade in percent, wind in m/s, the coefficient of rolling resistance, and the drag area times half the air density in kg/m. */
export const ftmsSimulation = (grade: number, wind = 0, rolling = 0.004, drag = 0.51): number[] => [
  0x11,
  ...int16(wind * 1000),
  ...int16(grade * 100),
  Math.min(255, Math.round(rolling * 10000)),
  Math.min(255, Math.round(drag * 100)),
];

/** The answer to a command: its first byte, and a result where 1 is success and 5 is "control not permitted". */
export function ftmsResponse(bytes: readonly number[]): { command: number; result: number } | null {
  return bytes.length >= 3 && bytes[0] === 0x80 ? { command: bytes[1]!, result: bytes[2]! } : null;
}

/** Decodes an Indoor Bike Data report. */
export function ftmsReading(bytes: readonly number[]): TrainerReading | null {
  if (bytes.length < 2) return null;
  const flags = bytes[0]! | (bytes[1]! << 8);
  let at = 2;
  const take = (length: number): number | null => {
    if (at + length > bytes.length) return null;
    let value = 0;
    for (let i = 0; i < length; i++) value |= bytes[at + i]! << (8 * i);
    at += length;
    return value;
  };
  const reading: TrainerReading = {};
  // [flag, length, what to do with the value]. The first flag is the other way round: the speed is there when it is clear.
  const fields: [boolean, number, ((value: number) => void)?][] = [
    [(flags & 0x0001) === 0, 2, (v) => (reading.speed = v / 100)],
    [(flags & 0x0002) !== 0, 2],
    [(flags & 0x0004) !== 0, 2, (v) => (reading.cadence = v / 2)],
    [(flags & 0x0008) !== 0, 2],
    [(flags & 0x0010) !== 0, 3],
    [(flags & 0x0020) !== 0, 2],
    [(flags & 0x0040) !== 0, 2, (v) => (reading.power = (v << 16) >> 16)],
    [(flags & 0x0080) !== 0, 2],
    [(flags & 0x0100) !== 0, 5],
    [(flags & 0x0200) !== 0, 1, (v) => (reading.heartRate = v)],
  ];
  for (const [present, length, use] of fields) {
    if (!present) continue;
    // Five bytes do not fit the bit operations, and nothing reads them.
    const value = length > 4 ? (take(4), take(length - 4)) : take(length);
    if (value === null) return null;
    use?.(value);
  }
  return reading;
}

/** Beats a minute from a Heart Rate Measurement. */
export function heartRateBeats(bytes: readonly number[]): number | null {
  if (bytes.length < 2) return null;
  if ((bytes[0]! & 1) === 0) return bytes[1]!;
  return bytes.length >= 3 ? bytes[1]! | (bytes[2]! << 8) : null;
}

// ---- Zwift's protocol. It shares its characteristics with the Click: see zwift.ts. ----

function varint(value: number): number[] {
  const out: number[] = [];
  let rest = Math.max(0, Math.round(value));
  while (rest >= 0x80) {
    out.push((rest % 0x80) | 0x80);
    rest = Math.floor(rest / 0x80);
  }
  out.push(rest);
  return out;
}

const field = (number: number, value: number) => [number << 3, ...varint(value)];
const zigzag = (value: number) => (value < 0 ? -2 * value - 1 : 2 * value);
const nested = (number: number, body: number[]) => [(number << 3) | 2, ...varint(body.length), ...body];

/** A trainer takes no commands until greeted. Sources disagree on whether bytes follow the word. */
export const ZWIFT_TRAINER_GREETING: readonly number[] = [0x52, 0x69, 0x64, 0x65, 0x4f, 0x6e];

/** The trainer works out the real ratio from cadence and flywheel speed, and makes up the difference in resistance. */
export const zwiftGearRatio = (ratio: number): number[] => [0x04, ...nested(5, field(2, ratio * 10000))];

/** The slope the trainer should simulate, in percent. */
export const zwiftGrade = (percent: number): number[] => [0x04, ...nested(4, field(2, zigzag(Math.round(percent * 100))))];

export const zwiftTargetPower = (watts: number): number[] => [0x04, ...field(3, watts)];

/** Asks for the gear ratio in use. The answer starts with 0x3c. */
export const ZWIFT_ASK_GEAR_RATIO: readonly number[] = [0x00, 0x08, 0x88, 0x04];

/** Decodes the ride data a greeted trainer notifies. */
export function zwiftReading(bytes: readonly number[]): TrainerReading | null {
  if (bytes[0] !== 0x03) return null;
  let at = 1;
  const read = (): number | null => {
    let value = 0;
    for (let scale = 1; at < bytes.length; scale *= 0x80) {
      const byte = bytes[at++]!;
      value += (byte & 0x7f) * scale;
      if (byte < 0x80) return value;
    }
    return null;
  };
  const fields = new Map<number, number>();
  while (at < bytes.length) {
    const key = read();
    if (key === null) return null;
    const wire = key & 7;
    if (wire === 0) {
      const value = read();
      if (value === null) return null;
      fields.set(key >> 3, value);
      continue;
    }
    const length = wire === 1 ? 8 : wire === 5 ? 4 : wire === 2 ? read() : null;
    if (length === null || at + length > bytes.length) return null;
    at += length;
  }
  const reading: TrainerReading = {};
  if (fields.has(1)) reading.power = fields.get(1)!;
  if (fields.has(2)) reading.cadence = fields.get(2)!;
  if (fields.has(3)) reading.speed = fields.get(3)! / 100;
  if (fields.has(4)) reading.heartRate = fields.get(4)!;
  return reading;
}
