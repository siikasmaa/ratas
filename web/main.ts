import { applyRule, changedBytes, decodeDfly, frameKey, learnRules, type Rule, type Sample, SBI_NAMES, type Snapshot, toHex } from "../src/di2.ts";
import { type Drivetrain, parseDrivetrain } from "../src/drivetrain.ts";
import { type Gear, gearGrid, speedAt } from "../src/gears.ts";
import { shiftSequence } from "../src/shift.ts";
import { bandSvg, drivetrainSvg } from "../src/svg.ts";
import { parseWheel, type Wheel } from "../src/wheel.ts";
import {
  FTMS_CONTROL_POINT,
  FTMS_INDOOR_BIKE_DATA,
  FTMS_REQUEST_CONTROL,
  FTMS_START,
  ftmsReading,
  ftmsResponse,
  ftmsSimulation,
  ftmsTargetPower,
  HEART_RATE_MEASUREMENT,
  heartRateBeats,
  type TrainerReading,
  ZWIFT_ASK_GEAR_RATIO,
  ZWIFT_TRAINER_GREETING,
  zwiftGearRatio,
  zwiftGrade,
  zwiftReading,
  zwiftTargetPower,
} from "../src/trainer.ts";
import { CLICK_BUTTONS, type ClickButton, decodeClick, ZWIFT_ASYNC, ZWIFT_SYNC_RX } from "../src/zwift.ts";
import { connectClick } from "./click.ts";
import { connectTrainer, type TrainerLink } from "./trainer.ts";
import { bluetoothAvailable, connect } from "./link.ts";

const $ = <T extends HTMLElement = HTMLElement>(id: string) => document.getElementById(id) as T;
const escape = (s: string) => s.replace(/[&<>"]/g, (c) => `&#${c.charCodeAt(0)};`);

// ---- The drivetrain and the selected gear ----

interface Model {
  drivetrain: Drivetrain;
  wheel: Wheel;
  cadence: number;
  grid: Gear[][];
  /** The shift sequence as [ring, position] pairs into the grid. */
  sequence: [number, number][];
}

let model: Model | null = null;
/** Ring index (0 is the smallest) and position along the cassette (0 is the largest cog). */
let current: [number, number] = [0, 0];
let touring = false;
let paused = matchMedia("(prefers-reduced-motion: reduce)").matches;

const fields = ["rings", "cassette", "tyre", "cadence"] as const;

function readSetup(): void {
  const value = (id: string) => $<HTMLInputElement>(id).value;
  const error = $("error");
  try {
    const drivetrain = parseDrivetrain(value("rings"), value("cassette"));
    const wheel = parseWheel(value("tyre"));
    const cadence = Number(value("cadence"));
    if (!(cadence >= 20 && cadence <= 250)) throw new Error("Cadence must be between 20 and 250 rpm");
    const grid = gearGrid(drivetrain, wheel);
    const sequence = shiftSequence(drivetrain, wheel).steps.map(
      (s): [number, number] => [drivetrain.rings.indexOf(s.gear.ring), grid[0]!.findIndex((g) => g.cog === s.gear.cog)],
    );
    model = { drivetrain, wheel, cadence, grid, sequence };
    current = [Math.min(current[0], grid.length - 1), Math.min(current[1], grid[0]!.length - 1)];
    error.hidden = true;
    const query = new URLSearchParams(fields.map((f) => [f, value(f)]));
    history.replaceState(null, "", `?${query}`);
    render();
  } catch (e) {
    error.textContent = (e as Error).message;
    error.hidden = false;
  }
}

function render(): void {
  if (!model) return;
  const { drivetrain, wheel, cadence, grid, sequence } = model;
  const gear = grid[current[0]]![current[1]]!;

  $("drawing").innerHTML = drivetrainSvg(drivetrain, {
    wheel,
    cadence,
    gear: touring ? undefined : { ring: gear.ring, cog: gear.cog },
  });
  applyPause();
  $("bands").innerHTML = bandSvg(drivetrain, { wheel, cadence, band: [Math.max(20, cadence - 10), cadence + 10] });

  const inSequence = new Set(sequence.map(([r, c]) => `${r},${c}`));
  let html = `<table><tr><th>cog</th>${drivetrain.rings.map((r) => `<th>${r}</th>`).join("")}</tr>`;
  for (let c = 0; c < grid[0]!.length; c++) {
    html += `<tr><th>${grid[0]![c]!.cog}</th>`;
    for (let r = 0; r < grid.length; r++) {
      const g = grid[r]![c]!;
      const classes = [
        inSequence.has(`${r},${c}`) ? "sequence" : "",
        g.crossChained ? "crossed" : "",
        !touring && r === current[0] && c === current[1] ? "current" : "",
      ].join(" ");
      html += `<td><button type="button" class="${classes}" data-ring="${r}" data-cog="${c}" title="${g.ring}×${g.cog}, ratio ${g.ratio.toFixed(2)}">${speedAt(g, cadence).toFixed(1)}</button></td>`;
    }
    html += "</tr>";
  }
  $("grid").innerHTML = `${html}</table>`;
  $("front").hidden = grid.length < 2;
  $("tour").setAttribute("aria-pressed", String(touring));
}

function applyPause(): void {
  const svg = $("drawing").querySelector("svg");
  if (paused) svg?.pauseAnimations();
  else svg?.unpauseAnimations();
  $("pause").setAttribute("aria-pressed", String(paused));
}

function togglePause(): void {
  paused = !paused;
  applyPause();
}

function select(ring: number, cog: number): void {
  if (!model) return;
  const rings = model.grid.length;
  const cogs = model.grid[0]!.length;
  current = [Math.min(rings - 1, Math.max(0, ring)), Math.min(cogs - 1, Math.max(0, cog))];
  touring = false;
  render();
}

/** Moves along the shift sequence. From a gear outside it, joins at the nearest ratio. */
function step(direction: 1 | -1): void {
  if (!model) return;
  const { sequence, grid } = model;
  let at = sequence.findIndex(([r, c]) => r === current[0] && c === current[1]);
  if (at < 0) {
    const ratio = grid[current[0]]![current[1]]!.ratio;
    const distance = ([r, c]: [number, number]) => Math.abs(Math.log(grid[r]![c]!.ratio / ratio));
    at = sequence.reduce((best, s, i) => (distance(s) < distance(sequence[best]!) ? i : best), 0);
  } else {
    at = Math.min(sequence.length - 1, Math.max(0, at + direction));
  }
  select(...sequence[at]!);
}

function shiftFront(direction: 1 | -1 | 0): void {
  if (!model || model.grid.length < 2) return;
  const rings = model.grid.length;
  // The button cycles through the rings. The arrow keys stop at the ends.
  select(direction === 0 ? (current[0] + 1) % rings : current[0] + direction, current[1]);
}

// ---- Di2 ----

const snapshot: Snapshot = {};
const lastChange: Record<string, boolean[]> = {};
const seen: Record<string, number> = {};
const capture: string[] = [];
let samples: { ring: number; cog: number; frames: Snapshot }[] = [];
let rules: { rear: Rule | null; front: Rule | null } = { rear: null, front: null };
let candidates = { rear: 0, front: 0 };
let disconnect: (() => void) | null = null;
const facts = new Map<string, string>();
const RULES_KEY = "ratas.di2.rules";

function onFrame(source: string, bytes: number[]): void {
  const key = frameKey(source, bytes);
  lastChange[key] = changedBytes(snapshot[key], bytes);
  snapshot[key] = bytes;
  seen[key] = (seen[key] ?? 0) + 1;
  capture.push(`${new Date().toISOString()} ${source} ${toHex(bytes)}`);
  if (capture.length > 5000) capture.shift();

  if (source === "2ac2") {
    const dfly = decodeDfly(bytes);
    if (dfly) {
      $("channels").hidden = false;
      $("channels").innerHTML = dfly.channels
        .map((state, i) => `<span class="channel ${state === "idle" || state === "released" ? "" : "on"}">D-Fly ${i + 1}: ${state}</span>`)
        .join("");
    }
  }
  followBike();
  renderFrames();
}

/** Moves the drawing to the gear the bike reports, once the rules are known. */
function followBike(): void {
  if (!model) return;
  const cog = rules.rear ? applyRule(rules.rear, snapshot) : null;
  const ring = rules.front ? applyRule(rules.front, snapshot) : null;
  const next: [number, number] = [ring ?? current[0], cog ?? current[1]];
  const valid = next[0] >= 0 && next[0] < model.grid.length && next[1] >= 0 && next[1] < model.grid[0]!.length;
  if (valid && (next[0] !== current[0] || next[1] !== current[1] || touring) && (cog !== null || ring !== null)) {
    select(...next);
  }
}

function renderFrames(): void {
  const rows = Object.keys(snapshot)
    .sort()
    .map((key) => {
      const source = key.split("/")[0]!;
      const bytes = snapshot[key]!;
      const cells = bytes
        .map((b, i) => `<span class="byte ${lastChange[key]![i] && seen[key]! > 1 ? "changed" : ""}" title="byte ${i}">${b.toString(16).padStart(2, "0")}</span>`)
        .join("");
      return `<tr><td>${source}</td><td>${escape(SBI_NAMES[source] ?? "")}</td><td>${cells}</td><td>×${seen[key]}</td></tr>`;
    });
  $("frames").innerHTML = `<table><tr><th>from</th><th></th><th>bytes</th><th>seen</th></tr>${rows.join("")}</table>`;
  $("count").textContent = `${capture.length} reports captured`;
}

function learn(): void {
  const toSamples = (index: (s: (typeof samples)[number]) => number): Sample[] => samples.map((s) => ({ index: index(s), frames: s.frames }));
  const rear = learnRules(toSamples((s) => s.cog));
  const front = learnRules(toSamples((s) => s.ring));
  candidates = { rear: rear.length, front: front.length };
  rules = { rear: rear[0] ?? rules.rear, front: front[0] ?? rules.front };
  try {
    localStorage.setItem(RULES_KEY, JSON.stringify(rules));
  } catch {
    // Without storage the rules last until the page is closed.
  }
  renderLearned();
}

function renderLearned(): void {
  const describe = (name: "rear" | "front") => {
    const rule = rules[name];
    if (!rule) return `${name}: not found yet`;
    const more = candidates[name] > 1 ? `, ${candidates[name] - 1} more possible, record another gear` : "";
    return `${name}: ${rule.key} byte ${rule.byte}${rule.part === "byte" ? "" : ` (${rule.part} half)`}${more}`;
  };
  $("learned").textContent = `${samples.length} recorded · ${describe("rear")} · ${describe("front")}`;
}

async function toggleConnection(): Promise<void> {
  if (disconnect) {
    disconnect();
    return;
  }
  const status = $("status");
  try {
    disconnect = await connect(
      {
        status(text, connected) {
          status.textContent = text;
          if (!connected && text.includes("disconnected")) disconnect = null;
          $("connect").textContent = disconnect || connected ? "Disconnect" : "Connect Di2";
          for (const id of ["teach", "traffic"]) $(id).hidden = !connected && capture.length === 0;
        },
        fact(name, value) {
          facts.set(name, value);
          $("facts").hidden = false;
          $("facts").innerHTML = [...facts].map(([k, v]) => `<dt>${escape(k)}</dt><dd>${escape(v)}</dd>`).join("");
        },
        frame: onFrame,
        services(text) {
          $("services").textContent = text;
          capture.push(...text.split("\n").map((line) => `# ${line}`));
        },
      },
      $<HTMLInputElement>("any").checked,
    );
    $("connect").textContent = "Disconnect";
  } catch (e) {
    disconnect = null;
    // Closing the chooser is not an error worth showing.
    status.textContent = (e as Error).name === "NotFoundError" ? "not connected" : `could not connect: ${(e as Error).message}`;
    $("connect").textContent = "Connect Di2";
  }
}

/** Offers the capture as a text file, for working out the protocol later. */
function saveCapture(): void {
  const head = [...facts].map(([k, v]) => `# ${k}: ${v}`);
  const marks = samples.map((s) => `# sample ring ${s.ring} cog ${s.cog}: ${JSON.stringify(s.frames)}`);
  const url = URL.createObjectURL(new Blob([[...head, ...capture, ...marks].join("\n") + "\n"], { type: "text/plain" }));
  const a = document.createElement("a");
  a.href = url;
  a.download = `di2-capture-${new Date().toISOString().slice(0, 19).replace(/:/g, "")}.txt`;
  a.click();
  URL.revokeObjectURL(url);
}

// ---- Zwift Click ----

const clickHeld = new Map<string, ClickButton[]>();
const clickBattery = new Map<string, number>();
const clickLog: string[] = [];

function onClickReport(device: string, bytes: number[]): void {
  const report = decodeClick(bytes);
  if (report?.type === "idle") return;
  if (report?.type === "buttons") clickHeld.set(device, report.held);
  if (report?.type === "battery") clickBattery.set(device, report.percent);
  if (report?.type === "stopped") $("click-stopped").hidden = false;
  const meaning = !report
    ? "?"
    : report.type === "buttons"
      ? report.held.join(" + ") || "nothing held"
      : report.type === "battery"
        ? `battery ${report.percent} %`
        : report.type;
  clickLog.unshift(`${new Date().toISOString().slice(11, 23)}  ${device}  ${toHex(bytes)}  ${meaning}`);
  clickLog.length = Math.min(clickLog.length, 200);
  renderClick();
}

function renderClick(): void {
  const held = new Set([...clickHeld.values()].flat());
  $("click-buttons").hidden = $("click-traffic").hidden = clickLog.length === 0;
  $("click-buttons").innerHTML =
    Object.keys(CLICK_BUTTONS)
      .map((name) => `<span class="channel ${held.has(name as ClickButton) ? "on" : ""}">${name}</span>`)
      .join("") + [...clickBattery].map(([device, percent]) => `<span class="channel">${escape(device)}: ${percent} %</span>`).join("");
  $("click-log").textContent = clickLog.join("\n");
}

async function addClick(): Promise<void> {
  const status = $("click-status");
  try {
    await connectClick({
      status: (text) => (status.textContent = text),
      report: onClickReport,
      gone(device) {
        clickHeld.delete(device);
        clickBattery.delete(device);
        renderClick();
      },
    });
    $("click-connect").textContent = "Connect another puck";
  } catch (e) {
    // Closing the chooser is not an error worth showing.
    if ((e as Error).name !== "NotFoundError") status.textContent = `could not connect: ${(e as Error).message}`;
  }
}

// ---- Trainer bench ----

let trainer: TrainerLink | null = null;
const trainerLog: string[] = [];
const trainerStart = performance.now();
/** The same numbers can come three ways. They are kept apart to see which ways this trainer uses. */
const trainerSays: { ftms?: TrainerReading; zwift?: TrainerReading; heartRate?: number } = {};

function trainerNote(text: string): void {
  trainerLog.push(`${((performance.now() - trainerStart) / 1000).toFixed(2).padStart(8)}  ${text}`);
  $("trainer-log").textContent = trainerLog.slice(-200).reverse().join("\n");
}

const describeReading = (r: TrainerReading) =>
  [r.power !== undefined && `${r.power} W`, r.cadence !== undefined && `${Math.round(r.cadence)} rpm`, r.speed !== undefined && `${r.speed.toFixed(1)} km/h`, r.heartRate !== undefined && `${r.heartRate} bpm`]
    .filter(Boolean)
    .join(", ");

function onTrainerValue(characteristic: string, bytes: number[]): void {
  let meaning = "";
  if (characteristic === FTMS_INDOOR_BIKE_DATA) {
    const reading = ftmsReading(bytes);
    if (reading) trainerSays.ftms = reading;
    meaning = reading ? describeReading(reading) : "not understood";
  } else if (characteristic === FTMS_CONTROL_POINT) {
    const answer = ftmsResponse(bytes);
    if (answer) meaning = `answer to ${toHex([answer.command])}: ${answer.result === 1 ? "done" : `refused, code ${answer.result}`}`;
  } else if (characteristic === HEART_RATE_MEASUREMENT) {
    const beats = heartRateBeats(bytes);
    if (beats !== null) trainerSays.heartRate = beats;
    meaning = beats === null ? "" : `${beats} bpm`;
  } else if (characteristic === ZWIFT_ASYNC) {
    const reading = zwiftReading(bytes);
    if (reading) {
      trainerSays.zwift = reading;
      meaning = describeReading(reading);
    }
  } else if (ZWIFT_TRAINER_GREETING.every((byte, i) => bytes[i] === byte)) {
    // The greeting comes back as it was sent.
    meaning = "greeted";
  }
  trainerNote(`← ${characteristic.slice(0, 8)}  ${toHex(bytes)}  ${meaning}`);
  renderTrainer();
}

function renderTrainer(): void {
  const rows: [string, string][] = [
    ["FTMS", trainerSays.ftms ? describeReading(trainerSays.ftms) : "nothing"],
    ["Zwift", trainerSays.zwift ? describeReading(trainerSays.zwift) : "nothing"],
    ["Heart rate service", trainerSays.heartRate === undefined ? "nothing" : `${trainerSays.heartRate} bpm`],
  ];
  $("trainer-readings").innerHTML = rows.map(([k, v]) => `<dt>${k}</dt><dd>${escape(v)}</dd>`).join("");
}

async function sendTrainer(what: string): Promise<void> {
  const watts = Number($<HTMLInputElement>("trainer-watts").value);
  const ratio = Number($<HTMLInputElement>("trainer-ratio").value);
  const grade = Number($<HTMLInputElement>("trainer-grade").value);
  const commands: Record<string, [to: string, bytes: readonly number[], label: string]> = {
    "ftms-control": [FTMS_CONTROL_POINT, FTMS_REQUEST_CONTROL, "FTMS take control"],
    "ftms-start": [FTMS_CONTROL_POINT, FTMS_START, "FTMS start"],
    "ftms-power": [FTMS_CONTROL_POINT, ftmsTargetPower(watts), `FTMS target ${watts} W`],
    "ftms-grade": [FTMS_CONTROL_POINT, ftmsSimulation(grade), `FTMS grade ${grade} %`],
    "zwift-greet": [ZWIFT_SYNC_RX, ZWIFT_TRAINER_GREETING, "Zwift RideOn"],
    "zwift-greet-0201": [ZWIFT_SYNC_RX, [...ZWIFT_TRAINER_GREETING, 0x02, 0x01], "Zwift RideOn 02 01"],
    "zwift-init": [ZWIFT_SYNC_RX, [0x41, 0x08, 0x05], "Zwift, what one project sends after the greeting"],
    "zwift-ratio": [ZWIFT_SYNC_RX, zwiftGearRatio(ratio), `Zwift gear ratio ${ratio}`],
    "zwift-ask": [ZWIFT_SYNC_RX, ZWIFT_ASK_GEAR_RATIO, "Zwift ask for the gear ratio"],
    "zwift-power": [ZWIFT_SYNC_RX, zwiftTargetPower(watts), `Zwift target ${watts} W`],
    "zwift-grade": [ZWIFT_SYNC_RX, zwiftGrade(grade), `Zwift grade ${grade} %`],
  };
  const [to, bytes, label] = commands[what]!;
  try {
    const sent = await trainer?.send(to, bytes);
    trainerNote(sent ? `→ ${toHex([...bytes])}  ${label}` : `Not sent, the trainer has no ${to}: ${label}`);
  } catch (e) {
    trainerNote(`Refused: ${label}: ${(e as Error).message}`);
  }
}

async function toggleTrainer(): Promise<void> {
  if (trainer) return trainer.disconnect();
  const status = $("trainer-status");
  try {
    trainer = await connectTrainer({
      status: (text) => (status.textContent = text),
      note: trainerNote,
      value: onTrainerValue,
      gone() {
        trainer = null;
        delete trainerSays.ftms;
        delete trainerSays.zwift;
        delete trainerSays.heartRate;
        renderTrainer();
        $("trainer-connect").textContent = "Connect a trainer";
      },
    });
    $("trainer-bench").hidden = false;
    $("trainer-connect").textContent = "Disconnect";
    renderTrainer();
  } catch (e) {
    // Closing the chooser is not an error worth showing.
    if ((e as Error).name !== "NotFoundError") status.textContent = `could not connect: ${(e as Error).message}`;
  }
}

function saveTrainerLog(): void {
  const url = URL.createObjectURL(new Blob([trainerLog.join("\n") + "\n"], { type: "text/plain" }));
  const a = document.createElement("a");
  a.href = url;
  a.download = `trainer-log-${new Date().toISOString().slice(0, 19).replace(/:/g, "")}.txt`;
  a.click();
  URL.revokeObjectURL(url);
}

// ---- Wiring ----

const params = new URLSearchParams(location.search);
for (const f of fields) {
  const given = params.get(f);
  if (given) $<HTMLInputElement>(f).value = given;
  $(f).addEventListener("input", readSetup);
}
$("setup").addEventListener("submit", (e) => e.preventDefault());

$("easier").addEventListener("click", () => step(-1));
$("harder").addEventListener("click", () => step(1));
$("front").addEventListener("click", () => shiftFront(0));
$("tour").addEventListener("click", () => {
  touring = !touring;
  render();
});
$("pause").addEventListener("click", togglePause);
$("grid").addEventListener("click", (e) => {
  const button = (e.target as HTMLElement).closest("button");
  if (button) select(Number(button.dataset.ring), Number(button.dataset.cog));
});
document.addEventListener("keydown", (e) => {
  if (e.target instanceof HTMLInputElement || e.metaKey || e.ctrlKey || e.altKey) return;
  // Space still presses a focused button.
  if (e.key === " " && e.target instanceof HTMLButtonElement) return;
  const action = {
    ArrowLeft: () => step(-1),
    ArrowRight: () => step(1),
    ArrowUp: () => shiftFront(1),
    ArrowDown: () => shiftFront(-1),
    " ": togglePause,
  }[e.key];
  if (action) {
    e.preventDefault();
    action();
  }
});

$("connect").addEventListener("click", toggleConnection);
$("record").addEventListener("click", () => {
  samples.push({ ring: current[0], cog: current[1], frames: structuredClone(snapshot) });
  learn();
});
$("forget").addEventListener("click", () => {
  samples = [];
  rules = { rear: null, front: null };
  candidates = { rear: 0, front: 0 };
  try {
    localStorage.removeItem(RULES_KEY);
  } catch {
    // Nothing was stored.
  }
  renderLearned();
});
$("save").addEventListener("click", saveCapture);
$("click-connect").addEventListener("click", addClick);
$("trainer-connect").addEventListener("click", toggleTrainer);
$("trainer-save").addEventListener("click", saveTrainerLog);
for (const button of document.querySelectorAll<HTMLElement>("[data-send]")) {
  button.addEventListener("click", () => sendTrainer(button.dataset.send!));
}

if (!bluetoothAvailable()) {
  $("unsupported").hidden = false;
  $<HTMLButtonElement>("connect").disabled = true;
  $<HTMLButtonElement>("click-connect").disabled = true;
  $<HTMLButtonElement>("trainer-connect").disabled = true;
}
try {
  const stored = JSON.parse(localStorage.getItem(RULES_KEY) ?? "null");
  if (stored) rules = { rear: stored.rear ?? null, front: stored.front ?? null };
} catch {
  // Start without remembered rules.
}
renderLearned();
readSetup();

// A hook for trying the page without a bike: feed it reports from the console.
Object.assign(window, { ratasFrame: onFrame, ratasClick: onClickReport });
