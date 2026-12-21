import Foundation
import Combine
import CoreBluetooth

/// BLE UART OBD-II support. Classic Bluetooth ELM327 adapters are not exposed to
/// third-party iOS apps; use a BLE adapter with a UART-style service.
final class BluetoothOBDManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published private(set) var isConnected = false
    @Published private(set) var isScanning = false
    @Published var statusText = "Готов к поиску BLE-адаптера"
    @Published var coolant: Double?
    @Published var rpm: Double?
    @Published var voltage: Double?
    @Published var adapterVoltage: Double?

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var tx: CBCharacteristic?
    private var rx: CBCharacteristic?
    private var responseBuffer = ""
    private var pollTimer: Timer?
    private var pollIndex = 0
    private var didInitialize = false

    private let serviceUUIDs = [CBUUID(string: "FFE0"), CBUUID(string: "FFF0")]

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func startScan() {
        guard central.state == .poweredOn else {
            statusText = central.state == .unknown ? "Запуск Bluetooth…" : "Включите Bluetooth"
            return
        }
        guard !isScanning else { return }
        isScanning = true
        statusText = "Поиск BLE-адаптеров…"
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            guard let self, self.isScanning else { return }
            self.central.stopScan()
            self.isScanning = false
            if !self.isConnected { self.statusText = "Адаптер не найден. Нужен BLE ELM327." }
        }
    }

    func disconnect() {
        stopPolling()
        if let peripheral { central.cancelPeripheralConnection(peripheral) }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn { statusText = "Bluetooth готов" }
        else {
            stopPolling()
            isConnected = false
            statusText = "Bluetooth недоступен"
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        guard name.localizedCaseInsensitiveContains("OBD") || name.localizedCaseInsensitiveContains("ELM") ||
              name.localizedCaseInsensitiveContains("V-LINK") else { return }
        self.peripheral = peripheral
        peripheral.delegate = self
        central.stopScan()
        isScanning = false
        statusText = "Подключение к \(name)…"
        central.connect(peripheral, options: nil)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        isConnected = true
        didInitialize = false
        statusText = "Подключён • поиск OBD-сервиса"
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        isConnected = false
        statusText = "Не удалось подключиться: \(error?.localizedDescription ?? "ошибка BLE")"
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        stopPolling()
        isConnected = false
        tx = nil; rx = nil; didInitialize = false
        statusText = "Соединение потеряно"
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil, let services = peripheral.services else {
            statusText = "Ошибка поиска BLE-сервисов"; return
        }
        for service in services { peripheral.discoverCharacteristics(nil, for: service) }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard error == nil, let characteristics = service.characteristics else { return }
        for characteristic in characteristics {
            if characteristic.properties.contains(.write) || characteristic.properties.contains(.writeWithoutResponse) { tx = characteristic }
            if characteristic.properties.contains(.notify) || characteristic.properties.contains(.indicate) {
                rx = characteristic
                peripheral.setNotifyValue(true, for: characteristic)
            }
        }
        if tx != nil && rx != nil && !didInitialize {
            didInitialize = true
            statusText = "Инициализация ELM327…"
            send("ATZ\r")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                guard let self, self.isConnected else { return }
                self.send("ATE0\r")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    self.send("ATSP0\r")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.startPolling() }
                }
            }
        }
    }

    private func send(_ command: String) {
        guard let peripheral, let tx else { return }
        let type: CBCharacteristicWriteType = tx.properties.contains(.write) ? .withResponse : .withoutResponse
        peripheral.writeValue(Data(command.utf8), for: tx, type: type)
    }

    private func startPolling() {
        guard isConnected else { return }
        statusText = "Диагностика активна"
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self, self.isConnected else { return }
            let commands = ["0105\r", "010C\r", "0142\r", "ATRV\r"]
            self.send(commands[self.pollIndex])
            self.pollIndex = (self.pollIndex + 1) % commands.count
        }
        send("0105\r")
    }

    private func stopPolling() {
        pollTimer?.invalidate(); pollTimer = nil
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let data = characteristic.value, let chunk = String(data: data, encoding: .utf8) else { return }
        responseBuffer += chunk
        guard responseBuffer.contains(">") else { return }
        let response = responseBuffer
        responseBuffer = ""
        parseOBDResponse(response)
    }

    private func parseOBDResponse(_ response: String) {
        let upper = response.uppercased()
        let compact = upper.filter { $0.isHexDigit || $0 == "." }
        if upper.contains("V") {
            let pattern = #"([0-9]+(?:\.[0-9]+)?)\s*V"#
            if let range = upper.range(of: pattern, options: .regularExpression),
               let value = Double(upper[range].replacingOccurrences(of: "V", with: "").trimmingCharacters(in: .whitespaces)) {
                adapterVoltage = value
            }
        }
        let bytes = compact
        guard bytes.count >= 6 else { return }
        // Responses may contain echoed commands; locate the first 41 PID response.
        for pid in ["4105", "410C", "4142"] {
            guard let range = bytes.range(of: pid) else { continue }
            let tail = String(bytes[range.upperBound...])
            switch pid {
            case "4105":
                if let a = byte(tail, at: 0) { coolant = Double(a) - 40 }
            case "410C":
                if let a = byte(tail, at: 0), let b = byte(tail, at: 2) { rpm = Double(a * 256 + b) / 4 }
            case "4142":
                if let a = byte(tail, at: 0), let b = byte(tail, at: 2) { voltage = Double(a * 256 + b) / 1000 }
            default: break
            }
        }
    }

    private func byte(_ value: String, at offset: Int) -> Int? {
        let chars = Array(value)
        guard offset + 1 < chars.count else { return nil }
        return Int(String(chars[offset...offset + 1]), radix: 16)
    }
}
