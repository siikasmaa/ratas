/** SVG output: a side view of the drivetrain, animated through its shift sequence. */

import { heat, hex } from "./color.ts";
import { describe, type Drivetrain } from "./drivetrain.ts";
import { type Gear, gearGrid, speedAt } from "./gears.ts";
import { shiftSequence, type Step } from "./shift.ts";
import type { Wheel } from "./wheel.ts";

/** Chain pitch in mm. The drawing is to scale: one SVG unit is one millimetre. */
const PITCH = 12.7;
const CHAINSTAY = 410;
const CRANK = 172.5;

const INK = "#e6edf3";
const MUTED = "#8b949e";
const PANEL = "#0d1117";
const FONT = "ui-monospace, SFMono-Regular, Menlo, Consolas, monospace";

const n = (v: number): string => String(Number(v.toFixed(2)));

/** Radius of the circle the chain rollers sit on. */
export const pitchRadius = (teeth: number): number => PITCH / (2 * Math.sin(Math.PI / teeth));

/** Outline of a sprocket: one trapezoid per tooth around the centre. */
export function sprocketPath(cx: number, cy: number, teeth: number): string {
  const r = pitchRadius(teeth);
  const root = r - 3.4;
  const tip = r + 2.6;
  const step = (2 * Math.PI) / teeth;
  const at = (radius: number, angle: number) => `${n(cx + radius * Math.cos(angle))} ${n(cy + radius * Math.sin(angle))}`;
  const parts: string[] = [];
  for (let k = 0; k < teeth; k++) {
    const a = k * step;
    parts.push(at(root, a - 0.3 * step), at(tip, a - 0.11 * step), at(tip, a + 0.11 * step), at(root, a + 0.3 * step));
  }
  return `M${parts.join("L")}Z`;
}

const circlePath = (cx: number, cy: number, r: number): string =>
  `M${n(cx - r)} ${n(cy)}a${n(r)} ${n(r)} 0 1 0 ${n(2 * r)} 0a${n(r)} ${n(r)} 0 1 0 ${n(-2 * r)} 0Z`;

/**
 * The closed line a chain follows around a cog at (x1, y) and a chainring at
 * (x2, y): along the top to the ring, round its front, back along the bottom
 * and round the back of the cog.
 */
export function chainPath(x1: number, x2: number, y: number, cogTeeth: number, ringTeeth: number): string {
  const r1 = pitchRadius(cogTeeth);
  const r2 = pitchRadius(ringTeeth);
  const sin = (r2 - r1) / (x2 - x1);
  const cos = Math.sqrt(1 - sin * sin);
  // The tangent points lean towards the smaller sprocket.
  const p = (cx: number, r: number, side: 1 | -1) => `${n(cx - r * sin)} ${n(y + side * r * cos)}`;
  return (
    `M${p(x1, r1, -1)}L${p(x2, r2, -1)}` +
    `A${n(r2)} ${n(r2)} 0 ${r2 >= r1 ? 1 : 0} 1 ${p(x2, r2, 1)}` +
    `L${p(x1, r1, 1)}` +
    `A${n(r1)} ${n(r1)} 0 ${r1 > r2 ? 1 : 0} 1 ${p(x1, r1, -1)}Z`
  );
}

export interface DrawOptions {
  wheel: Wheel;
  cadence: number;
  /** Draw this one gear instead of touring the shift sequence. */
  gear?: { ring: number; cog: number };
  /** Seconds each gear is shown for. */
  dwell?: number;
  /** How many times slower than life the cranks turn, so that the eye can follow the cassette and chain. */
  slowdown?: number;
}

export function drivetrainSvg(d: Drivetrain, opts: DrawOptions): string {
  const dwell = opts.dwell ?? 2;
  const slowdown = opts.slowdown ?? 6;
  const period = (60 / opts.cadence) * slowdown;
  const W = 760;
  const H = 470;
  const y = 252;
  const x1 = 132;
  const x2 = x1 + CHAINSTAY;

  let steps: Step[] = shiftSequence(d, opts.wheel).steps;
  if (opts.gear) {
    const { ring, cog } = opts.gear;
    const found = gearGrid(d, opts.wheel)
      .flat()
      .find((g) => g.ring === ring && g.cog === cog);
    if (!found) throw new Error(`${ring}×${cog} is not a gear of ${describe(d)}`);
    steps = [{ gear: found, jump: 0, frontShift: null }];
  }
  const count = steps.length;
  const total = count * dwell;
  const tour = count > 1;
  const cogColor = (cog: number) => {
    const i = d.cogs.indexOf(cog);
    return hex(heat(d.cogs.length > 1 ? 1 - i / (d.cogs.length - 1) : 0));
  };

  /** Shows an element only during slot `i` of the tour. */
  const during = (i: number): string => {
    if (!tour) return "";
    const from = n(i / count);
    const to = n((i + 1) / count);
    const [values, keyTimes] =
      i === 0 ? ["1;0", `0;${to}`] : i === count - 1 ? ["0;1", `0;${from}`] : ["0;1;0", `0;${from};${to}`];
    return `<animate attributeName="opacity" calcMode="discrete" values="${values}" keyTimes="${keyTimes}" dur="${total}s" repeatCount="indefinite"/>`;
  };
  const hidden = (i: number) => (i === 0 ? "" : ' opacity="0"');

  const spinRing = `<animateTransform attributeName="transform" type="rotate" from="0 ${x2} ${y}" to="360 ${x2} ${y}" dur="${period}s" repeatCount="indefinite"/>`;

  // The cassette turns at a different speed in every gear: one keyframe per shift.
  let angle = 0;
  const angles = [0];
  for (const s of steps) {
    angle += (s.gear.ratio * 360 * dwell) / period;
    angles.push(angle);
  }
  // Stretch by a hair so that the loop closes on a whole number of turns.
  const whole = Math.max(1, Math.round(angle / 360)) * 360;
  const spinCassette =
    `<animateTransform attributeName="transform" type="rotate" ` +
    `values="${angles.map((a) => `${n((a * whole) / angle)} ${x1} ${y}`).join(";")}" ` +
    `dur="${total}s" repeatCount="indefinite"/>`;

  const chain = (step: Step, i: number): string => {
    const path = chainPath(x1, x2, y, step.gear.cog, step.gear.ring);
    // Chain speed follows the ring: one pair of links passes per two teeth.
    const dur = n((period / step.gear.ring) * 2);
    return (
      `<g fill="none"${hidden(i)}>${during(i)}` +
      `<path d="${path}" stroke="#6e7681" stroke-width="3.6"/>` +
      `<path d="${path}" stroke="#d0d7de" stroke-width="6.4" stroke-linecap="round" stroke-dasharray="10.4 15">` +
      `<animate attributeName="stroke-dashoffset" from="0" to="${-2 * PITCH}" dur="${dur}s" repeatCount="indefinite"/>` +
      `</path></g>`
    );
  };

  const out: string[] = [];
  out.push(
    `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${H}" width="${W}" height="${H}" font-family="${FONT}">`,
    `<title>${describe(d)}</title>`,
    `<rect width="${W}" height="${H}" rx="14" fill="${PANEL}"/>`,
    `<text x="28" y="44" fill="${INK}" font-size="20" font-weight="700">${describe(d)}</text>`,
    `<text x="${W - 28}" y="44" fill="${MUTED}" font-size="13" text-anchor="end">${opts.wheel.label}</text>`,
    `<text x="${W - 28}" y="84" fill="${INK}" font-size="30" font-weight="700" text-anchor="end">${opts.cadence}` +
      `<tspan fill="${MUTED}" font-size="13" font-weight="400"> rpm</tspan></text>`,
    `<text x="${W - 28}" y="108" fill="${MUTED}" font-size="13" text-anchor="end">slowed ${slowdown}×</text>`,
  );

  // Far-side crank arm, behind everything.
  out.push(
    `<g>${spinRing}<line x1="${x2}" y1="${y}" x2="${x2}" y2="${y + CRANK}" stroke="#30363d" stroke-width="15" stroke-linecap="round"/></g>`,
  );

  // Cassette: largest cog at the back, each a step along the colour ramp.
  out.push(`<g>${spinCassette}`);
  for (const cog of [...d.cogs].reverse()) {
    out.push(`<path d="${sprocketPath(x1, y, cog)}" fill="${cogColor(cog)}" stroke="${PANEL}" stroke-width="1.2"/>`);
  }
  const hub = pitchRadius(d.cogs[0]!) - 9;
  out.push(`<circle cx="${x1}" cy="${y}" r="${n(hub)}" fill="#21262d" stroke="${PANEL}" stroke-width="1.2"/>`);
  for (let k = 0; k < 6; k++) {
    const a = (k * Math.PI) / 3;
    out.push(`<circle cx="${n(x1 + hub * 0.62 * Math.cos(a))}" cy="${n(y + hub * 0.62 * Math.sin(a))}" r="${n(hub * 0.14)}" fill="${MUTED}"/>`);
  }
  out.push(`</g>`);

  // Chainrings from the inner one outwards. The chain on a ring sits in front
  // of that ring and behind the larger rings outboard of it.
  d.rings.forEach((ring, index) => {
    const outer = index === d.rings.length - 1;
    const inner = Math.max(26, pitchRadius(ring) - 17);
    out.push(
      `<g>${spinRing}<path fill-rule="evenodd" d="${sprocketPath(x2, y, ring)}${circlePath(x2, y, inner)}" ` +
        `fill="${outer ? "#aab2bd" : "#768390"}" stroke="${PANEL}" stroke-width="1.2"/></g>`,
    );
    steps.forEach((s, i) => {
      if (s.gear.ring === ring) out.push(chain(s, i));
    });
  });

  // Spider and drive-side crank arm.
  const reach = Math.max(26, pitchRadius(d.rings.at(-1)!) - 15);
  out.push(`<g>${spinRing}`);
  for (let k = 0; k < 5; k++) {
    const a = -Math.PI / 2 + (k * 2 * Math.PI) / 5;
    out.push(
      `<line x1="${x2}" y1="${y}" x2="${n(x2 + reach * Math.cos(a))}" y2="${n(y + reach * Math.sin(a))}" stroke="#c9d1d9" stroke-width="11" stroke-linecap="round"/>`,
    );
  }
  out.push(
    `<line x1="${x2}" y1="${y}" x2="${x2}" y2="${y - CRANK}" stroke="${INK}" stroke-width="15" stroke-linecap="round"/>`,
    `<circle cx="${x2}" cy="${y - CRANK}" r="4.5" fill="${PANEL}"/>`,
    `<circle cx="${x2}" cy="${y}" r="11" fill="${PANEL}"/>`,
    `</g>`,
  );

  // Readout and progress strip.
  const cell = Math.min(26, (W - 56) / count);
  const stripX = (W - cell * count) / 2;
  steps.forEach((s, i) => {
    const color = hex(heat(tour ? i / (count - 1) : 0.5));
    const detail =
      `ratio ${s.gear.ratio.toFixed(2)} · ${speedAt(s.gear, opts.cadence).toFixed(1)} km/h · ` +
      `${s.gear.development.toFixed(2)} m per turn${s.frontShift ? " · front shift" : ""}`;
    if (tour) {
      out.push(`<rect x="${n(stripX + i * cell + 2)}" y="${H - 34}" width="${n(cell - 4)}" height="8" rx="4" fill="${color}" opacity="0.28"/>`);
    }
    out.push(
      `<g${hidden(i)}>${during(i)}` +
        `<text x="28" y="84" fill="${color}" font-size="30" font-weight="700">${gearLabel(s.gear)}</text>` +
        `<text x="28" y="108" fill="${MUTED}" font-size="13">${detail}</text>` +
        (tour ? `<rect x="${n(stripX + i * cell + 2)}" y="${H - 34}" width="${n(cell - 4)}" height="8" rx="4" fill="${color}"/>` : "") +
        `</g>`,
    );
  });

  out.push(`</svg>`);
  return out.join("\n");
}

const gearLabel = (g: Gear): string => `${g.ring}×${g.cog}`;

/** The speed bands of {@link shiftSequence} as a static SVG chart. */
export function bandSvg(d: Drivetrain, opts: { wheel: Wheel; cadence: number; band: [number, number] }): string {
  const [slow, fast] = opts.band;
  const steps = shiftSequence(d, opts.wheel).steps;
  const top = speedAt(steps.at(-1)!.gear, fast);
  const tick = top > 45 ? 10 : 5;
  const min = Math.floor(speedAt(steps[0]!.gear, slow) / tick) * tick;
  const max = Math.ceil(top / tick) * tick;

  const W = 760;
  const row = 22;
  const left = 96;
  const right = 40;
  const topY = 76;
  const bottom = topY + steps.length * row;
  const H = bottom + 58;
  const x = (kmh: number) => left + ((kmh - min) / (max - min)) * (W - left - right);

  const out = [
    `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${W} ${H}" width="${W}" height="${H}" font-family="${FONT}">`,
    `<title>${describe(d)}: speed at ${slow} to ${fast} rpm</title>`,
    `<rect width="${W}" height="${H}" rx="14" fill="${PANEL}"/>`,
    `<text x="28" y="44" fill="${INK}" font-size="20" font-weight="700">${describe(d)}</text>`,
    `<text x="${W - 28}" y="44" fill="${MUTED}" font-size="13" text-anchor="end">${opts.wheel.label} · ${slow} to ${fast} rpm</text>`,
  ];

  for (let v = min; v <= max; v += tick) {
    out.push(
      `<line x1="${n(x(v))}" y1="${topY - 6}" x2="${n(x(v))}" y2="${bottom + 4}" stroke="#21262d" stroke-width="1"/>`,
      `<text x="${n(x(v))}" y="${bottom + 22}" fill="${MUTED}" font-size="12" text-anchor="middle">${v}</text>`,
    );
  }
  out.push(`<text x="${W - right}" y="${bottom + 42}" fill="${MUTED}" font-size="12" text-anchor="end">km/h</text>`);

  steps.forEach((s, i) => {
    const color = hex(heat(steps.length > 1 ? i / (steps.length - 1) : 0.5));
    const cy = topY + i * row + row / 2;
    const lo = x(speedAt(s.gear, slow));
    const hi = x(speedAt(s.gear, fast));
    out.push(
      `<text x="${left - 14}" y="${n(cy + 4)}" fill="${s.frontShift ? INK : MUTED}" font-size="12" text-anchor="end">` +
        `${s.frontShift ? "▲ " : ""}${gearLabel(s.gear)}</text>`,
      `<rect x="${n(lo)}" y="${n(cy - 7)}" width="${n(hi - lo)}" height="14" rx="7" fill="${color}"/>`,
      // The dot marks the speed at the target cadence.
      `<circle cx="${n(x(speedAt(s.gear, opts.cadence)))}" cy="${n(cy)}" r="2.6" fill="${PANEL}"/>`,
    );
  });

  if (steps.some((s) => s.frontShift)) {
    out.push(`<text x="28" y="${bottom + 42}" fill="${MUTED}" font-size="12">▲ front shift · dot: ${opts.cadence} rpm</text>`);
  }
  out.push(`</svg>`);
  return out.join("\n");
}
