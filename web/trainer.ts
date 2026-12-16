/** The Bluetooth connection to a smart trainer. It switches on everything the trainer notifies and writes only what it is asked to. */

import { FTMS_SERVICE, HEART_RATE_SERVICE } from "../src/trainer.ts";
import { ZWIFT_SERVICE, ZWIFT_SERVICE_V2 } from "../src/zwift.ts";

export interface TrainerEvents {
  status(text: string): void;
  /** Things worth a line in the log: what the trainer has, and what went wrong. */
  note(text: string): void;
  value(characteristic: string, bytes: number[]): void;
  gone(): void;
}

export interface TrainerLink {
  /** False when the trainer has no such characteristic. */
  send(characteristic: string, bytes: readonly number[]): Promise<boolean>;
  disconnect(): void;
}

export async function connectTrainer(events: TrainerEvents): Promise<TrainerLink> {
  // The page can only reach the services it names here.
  const services = [FTMS_SERVICE, ZWIFT_SERVICE_V2, ZWIFT_SERVICE, HEART_RATE_SERVICE];
  const device = await navigator.bluetooth!.requestDevice({
    filters: [{ services: [FTMS_SERVICE] }, { services: [ZWIFT_SERVICE_V2] }, { services: [ZWIFT_SERVICE] }, { namePrefix: "KICKR" }],
    optionalServices: services,
  });
  const name = device.name ?? "trainer";
  device.addEventListener("gattserverdisconnected", () => {
    events.note("Disconnected");
    events.status(`${name} disconnected`);
    events.gone();
  });
  events.status(`connecting to ${name}`);
  const server = await device.gatt!.connect();
  const found = new Map<string, BluetoothRemoteGATTCharacteristic>();
  for (const service of await server.getPrimaryServices()) {
    for (const c of await service.getCharacteristics()) {
      found.set(c.uuid, c);
      const can = Object.entries({ read: c.properties.read, write: c.properties.write, "write without response": c.properties.writeWithoutResponse, notify: c.properties.notify, indicate: c.properties.indicate })
        .filter(([, has]) => has)
        .map(([what]) => what);
      events.note(`Has ${service.uuid} / ${c.uuid} ${can.join(", ")}`);
      if (!c.properties.notify && !c.properties.indicate) continue;
      c.addEventListener("characteristicvaluechanged", () => {
        if (c.value) events.value(c.uuid, Array.from(new Uint8Array(c.value.buffer, c.value.byteOffset, c.value.byteLength)));
      });
      await c.startNotifications().catch((e: Error) => events.note(`No reports from ${c.uuid}: ${e.message}`));
    }
  }
  events.status(`connected to ${name}`);
  return {
    async send(characteristic, bytes) {
      const c = found.get(characteristic);
      if (!c) return false;
      // The FTMS control point only takes a write it can answer. Zwift's takes either.
      await (c.properties.write ? c.writeValueWithResponse(Uint8Array.from(bytes)) : c.writeValueWithoutResponse(Uint8Array.from(bytes)));
      return true;
    },
    disconnect: () => server.disconnect(),
  };
}
