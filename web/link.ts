/** The Bluetooth connection to a Di2. Read-only: nothing here writes to the bike. */

import { ETUBE_SERVICE, SBI_NAMES, SBI_SERVICE, SHIMANO_COMPANY_ID, shortId } from "../src/di2.ts";

export interface LinkEvents {
  status(text: string, connected: boolean): void;
  fact(name: string, value: string): void;
  /** A report arrived, or was read once after connecting. */
  frame(source: string, bytes: number[]): void;
  /** A plain-text listing of what the bike offers. */
  services(text: string): void;
}

const bytesOf = (view: DataView): number[] => Array.from(new Uint8Array(view.buffer, view.byteOffset, view.byteLength));
const text = (view: DataView): string => new TextDecoder().decode(view).replace(/\0+$/, "");
const message = (e: unknown): string => (e instanceof Error ? e.message : String(e));

export const bluetoothAvailable = (): boolean => typeof navigator !== "undefined" && !!navigator.bluetooth;

export async function connect(events: LinkEvents, anyDevice: boolean): Promise<() => void> {
  // A page may only open the services it names here, so all of them are listed up front.
  const optionalServices = [SBI_SERVICE, ETUBE_SERVICE, "battery_service", "device_information"];
  const device = await navigator.bluetooth!.requestDevice(
    anyDevice
      ? { acceptAllDevices: true, optionalServices }
      : {
          filters: [
            { manufacturerData: [{ companyIdentifier: SHIMANO_COMPANY_ID }] },
            { services: [SBI_SERVICE] },
            { namePrefix: "RD" },
            { namePrefix: "EW-" },
            { namePrefix: "SC-" },
            { namePrefix: "SHIMANO" },
          ],
          optionalServices,
        },
  );
  const name = device.name ?? "unnamed device";
  device.addEventListener("gattserverdisconnected", () => events.status(`${name} disconnected`, false));
  events.status(`connecting to ${name}`, false);
  const server = await device.gatt!.connect();
  const listing: string[] = [];

  // Each service is optional: an older unit may lack one, and the rest still works.
  const attempt = async (label: string, work: () => Promise<void>) => {
    try {
      await work();
    } catch (e) {
      listing.push(`${label}: ${message(e)}`);
    }
  };

  await attempt("battery", async () => {
    const level = await (await server.getPrimaryService("battery_service")).getCharacteristic("battery_level");
    events.fact("battery", `${(await level.readValue()).getUint8(0)} %`);
    level.addEventListener("characteristicvaluechanged", () => {
      if (level.value) events.fact("battery", `${level.value.getUint8(0)} %`);
    });
    await level.startNotifications().catch(() => {});
  });

  await attempt("device information", async () => {
    const info = await server.getPrimaryService("device_information");
    for (const [label, id] of [["maker", "manufacturer_name_string"], ["model", "model_number_string"], ["firmware", "firmware_revision_string"]] as const) {
      await info.getCharacteristic(id).then(async (c) => events.fact(label, text(await c.readValue())), () => {});
    }
  });

  await attempt("bicycle information service", async () => {
    const sbi = await server.getPrimaryService(SBI_SERVICE);
    for (const c of await sbi.getCharacteristics()) {
      const id = shortId(c.uuid);
      const p = c.properties;
      listing.push(`18ef ${id} ${SBI_NAMES[id] ?? "?"}: ${describe(p)}`);
      if (p.read) {
        await c.readValue().then((v) => events.frame(id, bytesOf(v)), (e) => listing.push(`  read failed: ${message(e)}`));
      }
      if (p.notify || p.indicate) {
        c.addEventListener("characteristicvaluechanged", () => {
          if (c.value) events.frame(id, bytesOf(c.value));
        });
        // The first subscription is where the system asks to pair, if the bike wants a bond.
        await c.startNotifications().catch((e) => listing.push(`  subscribe failed: ${message(e)}`));
      }
    }
  });

  await attempt("E-TUBE service", async () => {
    // Listed for the record only. Its session takes the derailleur out of normal operation.
    const etube = await server.getPrimaryService(ETUBE_SERVICE);
    for (const c of await etube.getCharacteristics()) listing.push(`18ff ${shortId(c.uuid)}: ${describe(c.properties)} (not opened)`);
  });

  events.services(listing.join("\n"));
  events.status(`connected to ${name}`, true);
  return () => server.disconnect();
}

function describe(p: BluetoothCharacteristicProperties): string {
  const names = (["read", "write", "writeWithoutResponse", "notify", "indicate"] as const).filter((k) => p[k]);
  return names.join(", ") || "none";
}
