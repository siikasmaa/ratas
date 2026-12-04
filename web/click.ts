/** The Bluetooth connection to a Zwift Click. It writes the greeting and nothing else. */

import { ZWIFT_ASYNC, ZWIFT_COMPANY_ID, ZWIFT_GREETING, ZWIFT_GREETING_V2, ZWIFT_SERVICE, ZWIFT_SERVICE_V2, ZWIFT_SYNC_RX, ZWIFT_SYNC_TX } from "../src/zwift.ts";

export interface ClickEvents {
  status(text: string): void;
  report(device: string, bytes: number[]): void;
  gone(device: string): void;
}

/** Asks for one Click and follows it. A v2 is two pucks, so this is called once for each. */
export async function connectClick(events: ClickEvents): Promise<void> {
  const device = await navigator.bluetooth!.requestDevice({
    filters: [{ manufacturerData: [{ companyIdentifier: ZWIFT_COMPANY_ID }] }, { namePrefix: "Zwift" }],
    optionalServices: [ZWIFT_SERVICE_V2, ZWIFT_SERVICE],
  });
  // Two pucks may share a name.
  const name = `${device.name ?? "Zwift Click"} ${device.id.slice(0, 4)}`;
  device.addEventListener("gattserverdisconnected", () => {
    events.gone(name);
    events.status(`${name} disconnected`);
  });
  events.status(`connecting to ${name}`);
  const server = await device.gatt!.connect();
  const [service, greeting] = await server.getPrimaryService(ZWIFT_SERVICE_V2).then(
    (v2) => [v2, ZWIFT_GREETING_V2] as const,
    async () => [await server.getPrimaryService(ZWIFT_SERVICE), ZWIFT_GREETING] as const,
  );
  for (const id of [ZWIFT_ASYNC, ZWIFT_SYNC_TX]) {
    const c = await service.getCharacteristic(id);
    c.addEventListener("characteristicvaluechanged", () => {
      if (c.value) events.report(name, Array.from(new Uint8Array(c.value.buffer, c.value.byteOffset, c.value.byteLength)));
    });
    await c.startNotifications();
  }
  await (await service.getCharacteristic(ZWIFT_SYNC_RX)).writeValueWithoutResponse(Uint8Array.from(greeting));
  events.status(`connected to ${name}`);
}
