/**
 * OpenBikeControl, the open protocol trainer apps such as MyWhoosh use to
 * take button presses from a controller. ratas plays the controller: it
 * advertises {@link OBC_SERVICE_TYPE} over Bonjour, listens on a TCP port
 * and the app connects to it.
 *
 * https://github.com/OpenBikeControl/openbikecontrol-protocol
 */

export const OBC_SERVICE_TYPE = "_openbikecontrol._tcp";

/** Goes in the `service-uuids` TXT record. */
export const OBC_SERVICE_UUID = "d273f680-d548-419d-b9d1-fa0472345229";

export const OBC_BUTTONS = {
  shiftUp: 0x01,
  shiftDown: 0x02,
  up: 0x10,
  down: 0x11,
  left: 0x12,
  right: 0x13,
  select: 0x14,
  back: 0x15,
  menu: 0x16,
  home: 0x17,
  steerLeft: 0x18,
  steerRight: 0x19,
  emote: 0x20,
  pushToTalk: 0x21,
  screenshot: 0x24,
  increaseDifficulty: 0x30,
  decreaseDifficulty: 0x31,
  skipInterval: 0x32,
  pause: 0x33,
  resume: 0x34,
  lap: 0x35,
  previousInterval: 0x36,
  uTurn: 0x37,
  changeMode: 0x38,
  takeBreak: 0x39,
  joinRider: 0x3a,
  changeRoute: 0x3b,
  cruiseControl: 0x3c,
  cameraView: 0x40,
  hudToggle: 0x44,
  mapToggle: 0x45,
  spectateRider: 0x46,
  powerUp1: 0x50,
  powerUp2: 0x51,
  powerUp3: 0x52,
} as const;

export type ObcButton = keyof typeof OBC_BUTTONS;

export const obcButtonName = (id: number): ObcButton | undefined =>
  (Object.keys(OBC_BUTTONS) as ObcButton[]).find((name) => OBC_BUTTONS[name] === id);

/** A button state message. State 1 is pressed and 0 released; the analog buttons take 2 to 255. */
export function encodeButtons(states: [button: ObcButton, state: number][]): Uint8Array {
  return Uint8Array.from([0x01, ...states.flatMap(([button, state]) => [OBC_BUTTONS[button], state & 0xff])]);
}

/** A device status message. `battery` is a percentage, or null when there is none to report. */
export function encodeStatus(battery: number | null, ready: boolean): Uint8Array {
  return Uint8Array.from([0x02, battery === null ? 0xff : Math.max(0, Math.min(100, Math.round(battery))), ready ? 1 : 0]);
}

export type AppMessage =
  | { type: "keepAlive" }
  | { type: "haptic"; pattern: number; duration: number; intensity: number }
  /** An empty `buttons` means the app takes every button. */
  | { type: "appInfo"; appId: string; appVersion: string; buttons: number[] }
  | { type: "unknown"; bytes: number[] };

/**
 * Splits what the app has sent into messages. The stream has no framing, so
 * the lengths come from the message types. Bytes of a message that has not
 * fully arrived are returned in `rest`, to be put in front of the next read.
 */
export function readAppMessages(bytes: ArrayLike<number>): { messages: AppMessage[]; rest: number[] } {
  const data = Array.from(bytes);
  const messages: AppMessage[] = [];
  let at = 0;
  while (at < data.length) {
    const type = data[at]!;
    if (type === 0x00) {
      // Not in the specification: MyWhoosh sends a lone zero every few seconds.
      messages.push({ type: "keepAlive" });
      at += 1;
    } else if (type === 0x03) {
      if (at + 4 > data.length) break;
      messages.push({ type: "haptic", pattern: data[at + 1]!, duration: data[at + 2]!, intensity: data[at + 3]! });
      at += 4;
    } else if (type === 0x04) {
      const idLength = data[at + 2];
      const versionLength = idLength === undefined ? undefined : data[at + 3 + idLength];
      const count = versionLength === undefined ? undefined : data[at + 4 + idLength! + versionLength];
      if (count === undefined) break;
      const idStart = at + 3;
      const versionStart = idStart + idLength! + 1;
      const buttonsStart = versionStart + versionLength! + 1;
      if (buttonsStart + count > data.length) break;
      const text = (start: number, length: number) => new TextDecoder().decode(Uint8Array.from(data.slice(start, start + length)));
      messages.push({
        type: "appInfo",
        appId: text(idStart, idLength!),
        appVersion: text(versionStart, versionLength!),
        buttons: data.slice(buttonsStart, buttonsStart + count),
      });
      at = buttonsStart + count;
    } else {
      // Without a length there is no way to find the next message.
      messages.push({ type: "unknown", bytes: data.slice(at) });
      at = data.length;
    }
  }
  return { messages, rest: data.slice(at) };
}
