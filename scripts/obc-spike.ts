/**
 * Pretends to be an OpenBikeControl controller, to find out what MyWhoosh
 * does with one before the iOS app exists. macOS only: Bonjour is
 * registered with `dns-sd`.
 *
 *   bun scripts/obc-spike.ts
 *
 * Then in MyWhoosh, on the same Wi-Fi: Connection screen, the
 * OpenBikeControl icon, Yes, and pick "ratas".
 */
import { createServer, type AddressInfo, type Socket } from "node:net";
import { hostname } from "node:os";
import { encodeButtons, encodeStatus, OBC_SERVICE_TYPE, OBC_SERVICE_UUID, obcButtonName, readAppMessages, type ObcButton } from "../src/obc.ts";
import { toHex } from "../src/di2.ts";

const KEYS: Record<string, ObcButton> = {
  k: "shiftUp",
  i: "shiftDown",
  a: "steerLeft",
  d: "steerRight",
  u: "uTurn",
  c: "cameraView",
  h: "hudToggle",
  m: "mapToggle",
  e: "emote",
  p: "pause",
  "1": "powerUp1",
  "\r": "select",
  "\x7f": "back",
};

const PRESS_MS = 80;

const apps = new Map<Socket, { rest: number[] }>();

// A terminal in raw mode does not return the carriage on its own.
const log = (line: string) => process.stdout.write(`${line}\r\n`);
const send = (bytes: Uint8Array) => {
  for (const app of apps.keys()) app.write(bytes);
};

const server = createServer((socket) => {
  const state = { rest: [] as number[] };
  apps.set(socket, state);
  socket.setNoDelay(true);
  log(`connected: ${socket.remoteAddress}`);
  socket.write(encodeStatus(null, true));
  socket.on("data", (chunk: Buffer) => {
    const { messages, rest } = readAppMessages([...state.rest, ...chunk]);
    state.rest = rest;
    for (const message of messages) {
      if (message.type === "keepAlive") continue;
      if (message.type === "appInfo") {
        const buttons = message.buttons.map((id) => obcButtonName(id) ?? `0x${id.toString(16)}`);
        log(`app: ${message.appId} ${message.appVersion}, takes ${buttons.length ? buttons.join(", ") : "every button"}`);
      } else if (message.type === "haptic") {
        log(`haptic: pattern ${message.pattern}, duration ${message.duration}, intensity ${message.intensity}`);
      } else {
        log(`unknown: ${toHex(message.bytes)}`);
      }
    }
  });
  socket.on("error", () => {});
  socket.on("close", () => {
    apps.delete(socket);
    log("disconnected");
  });
});
await new Promise<void>((resolve) => server.listen(Number(process.env.PORT ?? 0), "0.0.0.0", resolve));
const port = (server.address() as AddressInfo).port;

const bonjour = Bun.spawn(
  [
    "dns-sd", "-R", "ratas", OBC_SERVICE_TYPE, "local", String(port),
    "version=1", `id=ratas-${hostname()}`, "name=ratas", `service-uuids=${OBC_SERVICE_UUID}`, "manufacturer=ratas", "model=spike",
  ],
  { stdout: "ignore", stderr: "inherit" },
);

const quit = () => {
  clearInterval(status);
  bonjour.kill();
  if (process.stdin.isTTY) process.stdin.setRawMode(false);
  process.exit(0);
};

const status = setInterval(() => send(encodeStatus(null, true)), 30_000);

log(`listening on port ${port}, advertised as "ratas"`);
log(Object.entries(KEYS).map(([key, button]) => `${key === "\r" ? "enter" : key === "\x7f" ? "backspace" : key} ${button}`).join("  "));
log("q quits");

if (process.stdin.isTTY) process.stdin.setRawMode(true);
process.stdin.on("data", (chunk: Buffer) => {
  for (const key of chunk.toString()) {
    if (key === "q" || key === "\x03") quit();
    const button = KEYS[key];
    if (!button) continue;
    if (apps.size === 0) {
      log(`${button}: no app connected`);
      continue;
    }
    send(encodeButtons([[button, 1]]));
    setTimeout(() => send(encodeButtons([[button, 0]])), PRESS_MS);
    log(button);
  }
});
process.stdin.on("end", quit);
