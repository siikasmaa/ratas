import CoreBluetooth
import RatasKit

/// Finds one kind of Bluetooth accessory, stays connected to it and passes on its reports.
@MainActor
final class AccessoryCentral: NSObject, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    enum State: Equatable {
        case bluetoothOff, unauthorized, idle, scanning, connecting, connected
    }

    @MainActor
    struct Kind {
        /// Where the chosen accessory is remembered.
        var savedKey: String
        var service: CBUUID
        var reports: [CBUUID]
        /// Written once the reports are switched on, for an accessory that says nothing until greeted.
        var greeting: (to: CBUUID, bytes: [UInt8])?
        var advertises: (_ manufacturerData: [UInt8], _ services: [CBUUID]) -> Bool

        static let di2 = Kind(
            savedKey: "di2.peripheral",
            service: CBUUID(string: Shimano.informationService),
            reports: [CBUUID(string: Shimano.dflyChannels)],
            // Company identifier 0x044A, as it appears at the start of manufacturer data.
            advertises: { maker, services in maker.starts(with: [0x4A, 0x04]) || services.contains(CBUUID(string: Shimano.informationService)) }
        )

        static func click(_ side: ClickSide) -> Kind {
            Kind(
                savedKey: "click.\(side.rawValue).peripheral",
                service: CBUUID(string: Zwift.service),
                reports: [CBUUID(string: Zwift.asyncReports), CBUUID(string: Zwift.syncTx)],
                greeting: (CBUUID(string: Zwift.syncRx), Zwift.greeting),
                advertises: { maker, _ in maker.starts(with: Zwift.company + [side.type]) }
            )
        }
    }

    private(set) var state = State.idle
    private(set) var found: [CBPeripheral] = []
    private(set) var name: String?
    private(set) var battery: Int?

    var onChange: () -> Void = {}
    var onReport: ([UInt8]) -> Void = { _ in }

    private let kind: Kind
    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?

    private static let batteryService = CBUUID(string: "180F")
    private static let batteryLevel = CBUUID(string: "2A19")

    init(_ kind: Kind) {
        self.kind = kind
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    var isSaved: Bool { UserDefaults.standard.string(forKey: kind.savedKey) != nil }

    func scan() {
        guard central.state == .poweredOn else { return }
        found = []
        central.scanForPeripherals(withServices: nil)
        set(.scanning)
    }

    func connect(_ peripheral: CBPeripheral) {
        central.stopScan()
        UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: kind.savedKey)
        open(peripheral)
    }

    func forget() {
        UserDefaults.standard.removeObject(forKey: kind.savedKey)
        if let peripheral { central.cancelPeripheralConnection(peripheral) }
        peripheral = nil
        name = nil
        battery = nil
        set(.idle)
    }

    private func open(_ peripheral: CBPeripheral) {
        self.peripheral = peripheral
        peripheral.delegate = self
        name = peripheral.name
        // A connection request does not time out, so this also waits for a sleeping accessory to wake.
        central.connect(peripheral)
        set(.connecting)
    }

    private func reconnect() {
        guard central.state == .poweredOn,
              let saved = UserDefaults.standard.string(forKey: kind.savedKey).flatMap(UUID.init),
              let known = central.retrievePeripherals(withIdentifiers: [saved]).first
        else { return }
        open(known)
    }

    private func set(_ next: State) {
        state = next
        onChange()
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            set(.idle)
            reconnect()
        case .unauthorized:
            set(.unauthorized)
        default:
            set(.bluetoothOff)
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        let maker = (advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data).map(Array.init) ?? []
        let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        guard kind.advertises(maker, services) else { return }
        guard !found.contains(where: { $0.identifier == peripheral.identifier }) else { return }
        found.append(peripheral)
        onChange()
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        name = peripheral.name
        set(.connected)
        peripheral.discoverServices([kind.service, Self.batteryService])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        reconnect()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard isSaved else { return }
        reconnect()
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        for service in peripheral.services ?? [] {
            let wanted = service.uuid == kind.service ? kind.reports + [kind.greeting?.to].compactMap(\.self) : [Self.batteryLevel]
            peripheral.discoverCharacteristics(wanted, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let characteristics = service.characteristics ?? []
        for characteristic in characteristics where characteristic.uuid != kind.greeting?.to {
            peripheral.setNotifyValue(true, for: characteristic)
            if characteristic.uuid == Self.batteryLevel { peripheral.readValue(for: characteristic) }
        }
        if let greeting = kind.greeting, let input = characteristics.first(where: { $0.uuid == greeting.to }) {
            peripheral.writeValue(Data(greeting.bytes), for: input, type: input.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let value = characteristic.value else { return }
        if characteristic.uuid == Self.batteryLevel {
            guard let level = value.first else { return }
            battery = Int(level)
            onChange()
        } else {
            onReport(Array(value))
        }
    }
}
