import Foundation
import Combine
import CoreBluetooth

/// BLE discovery/connection scaffold for BLE-capable ELM327 adapters.
/// Classic Bluetooth ELM327 adapters generally cannot be accessed by ordinary iOS apps.
final class BluetoothOBDManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published var isConnected = false
    @Published var isScanning = false
    @Published var statusText = "Готов к поиску BLE-адаптера"
    @Published var coolant: Double?
    @Published var rpm: Double?
    @Published var voltage: Double?

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var tx: CBCharacteristic?
    private var rx: CBCharacteristic?
    private var responseBuffer = ""

    // Common BLE UART service used by many BLE OBD adapters (UUIDs vary by model).
    private let serviceUUIDs: [CBUUID]? = [
        CBUUID(string: "FFE0"),
        CBUUID(string: "FFF0")
    ]

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func startScan() {
        guard central.state == .poweredOn else {
            statusText = "Включите Bluetooth"
            return
        }
        isScanning = true
        statusText = "Поиск BLE-адаптеров…"
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
            guard let self, self.isScanning else { return }
            self.central.stopScan()
            self.isScanning = false
            if !self.isConnected { self.statusText = "Адаптер не найден. Проверьте тип ELM." }
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            statusText = "Bluetooth готов"
        } else {
            statusText = "Bluetooth недоступен"
            isConnected = false
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String : Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        guard name.localizedCaseInsensitiveContains("OBD") ||
              name.localizedCaseInsensitiveContains("ELM") ||
              name.localizedCaseInsensitiveContains("V-LINK") else { return }
        self.peripheral = peripheral
        self.peripheral?.delegate = self
        central.stopScan()
        isScanning = false
        statusText = "Подключение к \(name)…"
        central.connect(peripheral, options: nil)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        isConnected = true
        statusText = "BLE подключён • поиск сервисов"
        peripheral.discoverServices(serviceUUIDs)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        isConnected = false
        statusText = "Не удалось подключиться"
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        isConnected = false
        statusText = "Соединение потеряно"
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for service in services { peripheral.discoverCharacteristics(nil, for: service) }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let characteristics = service.characteristics else { return }
        for characteristic in characteristics {
            if characteristic.properties.contains(.write) || characteristic.properties.contains(.writeWithoutResponse) {
                tx = characteristic
            }
            if characteristic.properties.contains(.notify) || characteristic.properties.contains(.indicate) {
                rx = characteristic
                peripheral.setNotifyValue(true, for: characteristic)
            }
        }
        if tx != nil && rx != nil {
            statusText = "BLE канал готов • инициализация ELM"
            send("ATZ\r")
        }
    }

    private func send(_ command: String) {
        guard let peripheral, let tx else { return }
        let data = Data(command.utf8)
        let type: CBCharacteristicWriteType = tx.properties.contains(.write) ? .withResponse : .withoutResponse
        peripheral.writeValue(data, for: tx, type: type)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value, let chunk = String(data: data, encoding: .utf8) else { return }
        responseBuffer += chunk
        guard responseBuffer.contains(">") else { return }
        let response = responseBuffer
        responseBuffer = ""
        parseOBDResponse(response)
        // Polling is intentionally not started until adapter protocol/ECU support is verified.
    }

    private func parseOBDResponse(_ response: String) {
        let clean = response.replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: ">", with: " ")
        let tokens = clean.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let index = tokens.firstIndex(of: "41"), tokens.count > index + 2,
              let pid = UInt8(tokens[index + 1], radix: 16),
              let a = UInt8(tokens[index + 2], radix: 16) else { return }

        switch pid {
        case 0x05: coolant = Double(a) - 40
        case 0x0C where tokens.count > index + 3:
            if let b = UInt8(tokens[index + 3], radix: 16) { rpm = Double(Int(a) * 256 + Int(b)) / 4 }
        default: break
        }
    }
}
