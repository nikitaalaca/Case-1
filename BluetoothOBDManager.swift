import Foundation
import Combine
import CoreBluetooth

struct DTCCode: Identifiable, Equatable {
    let id = UUID()
    let code: String
    let description: String
}

struct TelemetrySample: Identifiable {
    let id = UUID()
    let time: Date
    let coolant: Double
    let rpm: Double
    let speed: Double
    let voltage: Double
}

enum DriveProfile: String, CaseIterable, Identifiable {
    case warmup = "Прогрев"
    case highway = "Трасса"
    case sport = "Спорт"
    case diagnostic = "Диагностика"

    var id: String { rawValue }
    var pollInterval: TimeInterval {
        switch self {
        case .warmup: return 0.70
        case .highway: return 0.45
        case .sport: return 0.28
        case .diagnostic: return 0.22
        }
    }
}

final class BluetoothOBDManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published private(set) var isConnected = false
    @Published private(set) var isScanning = false
    @Published var isDemoMode = false
    @Published var autoReconnect = true
    @Published var activeProfile: DriveProfile = .sport
    @Published var statusText = "Готов к поиску BLE-адаптера"

    // Основные датчики
    @Published var coolant: Double?
    @Published var rpm: Double?
    @Published var speedKmh: Double?
    @Published var throttlePct: Double?
    @Published var voltage: Double?
    @Published var adapterVoltage: Double?

    // Расширенные датчики OBD-II
    @Published var engineLoadPct: Double?      // 0104
    @Published var intakeTempC: Double?        // 010F
    @Published var mapKpa: Double?             // 010B
    @Published var timingAdvanceDeg: Double?   // 010E
    @Published var mafGs: Double?              // 0110
    @Published var stftPct: Double?            // 0106
    @Published var ltftPct: Double?            // 0107
    @Published var fuelLevelPct: Double?       // 012F
    @Published var runTimeSec: Int?            // 011F

    @Published var dtcCodes: [DTCCode] = []
    @Published var consoleLog: [String] = []
    @Published var history: [TelemetrySample] = []

    // Пороги тревог
    @Published var overheatThreshold: Double = 98.0
    @Published var lowVoltageThreshold: Double = 12.8
    @Published var highVoltageThreshold: Double = 14.6

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var tx: CBCharacteristic?
    private var rx: CBCharacteristic?
    private var responseBuffer = ""

    private var pollTimer: Timer?
    private var demoTimer: Timer?
    private var scanTimeoutWorkItem: DispatchWorkItem?
    private var pollIndex = 0
    private var didInitialize = false
    private var demoPhase: Double = 0
    private var demoRunTime: Int = 142

    private let serviceUUIDs = [CBUUID(string: "FFE0"), CBUUID(string: "FFF0")]

    private let vazDTCDictionary: [String: String] = [
        "P0102": "ДМРВ — низкий уровень сигнала",
        "P0103": "ДМРВ — высокий уровень сигнала",
        "P0112": "ДТВ — низкий сигнал",
        "P0115": "ДТОЖ — неисправность цепи",
        "P0117": "ДТОЖ — низкий уровень сигнала (проверь разъём)",
        "P0118": "ДТОЖ — высокий уровень сигнала (обрыв массы)",
        "P0122": "ДПДЗ — низкий уровень сигнала",
        "P0130": "Датчик кислорода (лямбда) — неисправность цепи",
        "P0171": "Слишком бедная смесь",
        "P0172": "Слишком богатая смесь",
        "P0300": "Множественные пропуски зажигания",
        "P0301": "Пропуски зажигания в 1-м цилиндре",
        "P0302": "Пропуски зажигания во 2-м цилиндре",
        "P0303": "Пропуски зажигания в 3-м цилиндре",
        "P0304": "Пропуски зажигания в 4-м цилиндре",
        "P0327": "Датчик детонации — низкий сигнал",
        "P0335": "ДПКВ — нет сигнала",
        "P0500": "Датчик скорости — нет сигнала",
        "P0505": "РХХ — нестабильный холостой ход",
        "P0562": "Бортсеть — пониженное напряжение",
        "P0563": "Бортсеть — повышенное напряжение"
    ]

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    deinit {
        stopPolling()
        stopDemo()
        scanTimeoutWorkItem?.cancel()
    }

    var isOverheating: Bool {
        guard let coolant else { return false }
        return coolant >= overheatThreshold
    }

    var isVoltageAlert: Bool {
        guard let v = voltage ?? adapterVoltage else { return false }
        return v < lowVoltageThreshold || v > highVoltageThreshold
    }

    var estimatedGear: String {
        guard let rpm, let speed = speedKmh, speed > 3 else { return "N" }
        let ratio = rpm / speed
        switch ratio {
        case 95...: return "1"
        case 62..<95: return "2"
        case 44..<62: return "3"
        case 32..<44: return "4"
        default: return "5"
        }
    }

    func setProfile(_ profile: DriveProfile) {
        activeProfile = profile
        if isConnected {
            startPolling()
        }
        appendLog("PROFILE → \(profile.rawValue) (\(profile.pollInterval)s)")
    }

    private func appendLog(_ line: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        let entry = "[\(formatter.string(from: Date()))] \(line)"
        consoleLog.append(entry)
        if consoleLog.count > 60 {
            consoleLog.removeFirst(consoleLog.count - 60)
        }
    }

    private func recordSample() {
        guard let c = coolant, let r = rpm else { return }
        let sample = TelemetrySample(
            time: Date(),
            coolant: c,
            rpm: r,
            speed: speedKmh ?? 0,
            voltage: voltage ?? adapterVoltage ?? 0
        )
        history.append(sample)
        if history.count > 60 {
            history.removeFirst(history.count - 60)
        }
    }

    // MARK: - Demo Mode

    func toggleDemoMode() {
        if isDemoMode {
            stopDemo()
            statusText = isConnected ? "Диагностика активна" : "Готов к поиску BLE-адаптера"
        } else {
            disconnect(keepDemoFlag: true)
            startDemo()
        }
    }

    func startDemo() {
        stopPolling()
        isDemoMode = true
        isScanning = false
        statusText = "DEMO · Эмуляция ВАЗ 2114 (M73)"
        appendLog("DEMO started")
        dtcCodes = [
            DTCCode(code: "P0115", description: vazDTCDictionary["P0115"] ?? "Ошибка ДТОЖ"),
            DTCCode(code: "P0505", description: vazDTCDictionary["P0505"] ?? "Ошибка РХХ")
        ]
        demoTimer?.invalidate()
        let timer = Timer(timeInterval: 0.35, repeats: true) { [weak self] _ in
            guard let self, self.isDemoMode else { return }
            self.demoPhase += 0.14
            self.demoRunTime += 1
            let wave = sin(self.demoPhase)
            let pulse = (sin(self.demoPhase * 0.42) + 1) * 0.5
            self.coolant = 89.5 + wave * 4.5
            self.rpm = 860.0 + pulse * 3100.0 + sin(self.demoPhase * 2.8) * 40.0
            self.speedKmh = max(0, pulse * 112.0)
            self.throttlePct = 10.0 + pulse * 64.0
            self.engineLoadPct = 22.0 + pulse * 58.0
            self.intakeTempC = 24.0 + wave * 2.5
            self.mapKpa = 36.0 + pulse * 58.0
            self.timingAdvanceDeg = 12.0 + pulse * 18.0
            self.mafGs = 2.8 + pulse * 18.4
            self.stftPct = wave * 3.1
            self.ltftPct = 1.6 + wave * 0.4
            self.fuelLevelPct = 64.0
            self.runTimeSec = self.demoRunTime
            self.voltage = 13.88 + wave * 0.28
            self.adapterVoltage = 13.96 + wave * 0.24
            self.recordSample()
        }
        RunLoop.main.add(timer, forMode: .common)
        demoTimer = timer
    }

    func stopDemo() {
        demoTimer?.invalidate()
        demoTimer = nil
        isDemoMode = false
        appendLog("DEMO stopped")
        if !isConnected {
            coolant = nil
            rpm = nil
            speedKmh = nil
            throttlePct = nil
            engineLoadPct = nil
            intakeTempC = nil
            mapKpa = nil
            timingAdvanceDeg = nil
            mafGs = nil
            stftPct = nil
            ltftPct = nil
            fuelLevelPct = nil
            runTimeSec = nil
            voltage = nil
            adapterVoltage = nil
            dtcCodes = []
            history = []
        }
    }

    // MARK: - BLE Scan & Connect

    func startScan() {
        stopDemo()
        guard central.state == .poweredOn else {
            statusText = central.state == .unknown ? "Запуск Bluetooth…" : "Включите Bluetooth"
            return
        }
        guard !isScanning else { return }

        scanTimeoutWorkItem?.cancel()
        isScanning = true
        statusText = "Поиск BLE ELM327…"
        appendLog("BLE scan started")

        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])

        let timeout = DispatchWorkItem { [weak self] in
            guard let self, self.isScanning else { return }
            self.central.stopScan()
            self.isScanning = false
            if !self.isConnected {
                self.statusText = "Адаптер не найден. Включите DEMO или проверьте BLE."
                self.appendLog("BLE scan timeout")
            }
        }
        scanTimeoutWorkItem = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: timeout)
    }

    func disconnect(keepDemoFlag: Bool = false) {
        stopPolling()
        scanTimeoutWorkItem?.cancel()
        isScanning = false
        if !keepDemoFlag { stopDemo() }
        if let peripheral {
            central.cancelPeripheralConnection(peripheral)
        }
        isConnected = false
        tx = nil
        rx = nil
        didInitialize = false
        if !isDemoMode {
            statusText = "Отключено"
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            if !isConnected && !isDemoMode {
                statusText = "Bluetooth готов"
            }
        } else {
            stopPolling()
            isConnected = false
            if !isDemoMode {
                statusText = "Bluetooth недоступен"
            }
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? ""
        let name = (peripheral.name ?? advName).trimmingCharacters(in: .whitespacesAndNewlines)
        let matchesName = ["OBD", "ELM", "V-LINK", "IOS-VLINK", "VEEPEAK", "CARISTA", "KONNWEI"]
            .contains { name.localizedCaseInsensitiveContains($0) }

        let advServices = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let matchesService = !Set(advServices).isDisjoint(with: Set(serviceUUIDs))

        guard matchesName || matchesService else { return }
        guard self.peripheral == nil || self.peripheral?.identifier == peripheral.identifier else { return }

        scanTimeoutWorkItem?.cancel()
        self.peripheral = peripheral
        peripheral.delegate = self
        central.stopScan()
        isScanning = false
        statusText = "Подключение к \(name.isEmpty ? "ELM327" : name)…"
        appendLog("Connecting to \(name.isEmpty ? "ELM327" : name)")
        central.connect(peripheral, options: nil)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        stopDemo()
        isConnected = true
        didInitialize = false
        responseBuffer = ""
        statusText = "Подключён · поиск сервисов"
        appendLog("BLE connected")
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        isConnected = false
        statusText = "Ошибка подключения: \(error?.localizedDescription ?? "BLE")"
        appendLog("BLE fail: \(error?.localizedDescription ?? "unknown")")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        stopPolling()
        isConnected = false
        tx = nil
        rx = nil
        didInitialize = false
        appendLog("BLE disconnected")
        if autoReconnect && !isDemoMode {
            statusText = "Переподключение…"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                self?.startScan()
            }
        } else {
            statusText = isDemoMode ? "DEMO · Эмуляция ВАЗ 2114 (M73)" : "Соединение потеряно"
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil, let services = peripheral.services else {
            statusText = "Ошибка сервисов BLE"
            return
        }
        for service in services {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard error == nil, let characteristics = service.characteristics else { return }
        for characteristic in characteristics {
            if characteristic.properties.contains(.write) || characteristic.properties.contains(.writeWithoutResponse) {
                tx = characteristic
            }
            if characteristic.properties.contains(.notify) || characteristic.properties.contains(.indicate) {
                rx = characteristic
                peripheral.setNotifyValue(true, for: characteristic)
            }
        }

        if tx != nil && rx != nil && !didInitialize {
            didInitialize = true
            statusText = "Инициализация ELM327…"
            send("ATZ\r")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                guard let self, self.isConnected else { return }
                self.send("ATE0\r")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    self.send("ATL0\r")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        self.send("ATSP0\r")
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                            self.startPolling()
                        }
                    }
                }
            }
        }
    }

    func readDTCs() {
        if isDemoMode {
            statusText = "DEMO · Найдено ошибок: \(dtcCodes.count)"
            appendLog("TX: 03 (DEMO)")
            return
        }
        guard isConnected else { return }
        send("03\r")
    }

    func clearDTCs() {
        if isDemoMode {
            dtcCodes = []
            statusText = "DEMO · Ошибки сброшены"
            appendLog("TX: 04 (DEMO clear)")
            return
        }
        guard isConnected else { return }
        send("04\r")
        dtcCodes = []
    }

    private func send(_ command: String) {
        guard let peripheral, let tx else { return }
        let clean = command.trimmingCharacters(in: .whitespacesAndNewlines)
        appendLog("TX: \(clean)")
        let type: CBCharacteristicWriteType = tx.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        peripheral.writeValue(Data(command.utf8), for: tx, type: type)
    }

    private func startPolling() {
        guard isConnected else { return }
        statusText = "Диагностика активна"
        pollTimer?.invalidate()
        let commands = [
            "010C\r", "010D\r", "0105\r", "0111\r",
            "0104\r", "0142\r", "ATRV\r", "010F\r",
            "010B\r", "010E\r", "0110\r", "0106\r",
            "0107\r", "012F\r", "011F\r"
        ]
        let timer = Timer(timeInterval: activeProfile.pollInterval, repeats: true) { [weak self] _ in
            guard let self, self.isConnected else { return }
            self.send(commands[self.pollIndex])
            self.pollIndex = (self.pollIndex + 1) % commands.count
        }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
        send("010C\r")
    }

    private func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let data = characteristic.value, let chunk = String(data: data, encoding: .utf8) else { return }
        responseBuffer += chunk
        guard responseBuffer.contains(">") else { return }
        let response = responseBuffer
        responseBuffer = ""
        let trimmed = response.trimmingCharacters(in: .whitespacesAndNewlines)
        appendLog("RX: \(trimmed.replacingOccurrences(of: "\r", with: " "))")
        parseOBDResponse(response)
    }

    private func parseOBDResponse(_ response: String) {
        let upper = response.uppercased()
        if upper.contains("NO DATA") || upper.contains("ERROR") || upper.contains("UNABLE") { return }

        if let range = upper.range(of: #"([0-9]+(?:\.[0-9]+)?)\s*V"#, options: .regularExpression),
           let value = Double(upper[range].replacingOccurrences(of: "V", with: "").trimmingCharacters(in: .whitespaces)) {
            adapterVoltage = value
        }

        let hexOnly = upper.filter(\.isHexDigit)
        guard hexOnly.count >= 4 else { return }

        var updated = false
        if let tail = payload(after: "4104", in: hexOnly), let a = byte(tail, at: 0) {
            engineLoadPct = Double(a) * 100.0 / 255.0
        }
        if let tail = payload(after: "4105", in: hexOnly), let a = byte(tail, at: 0) {
            coolant = Double(a) - 40.0; updated = true
        }
        if let tail = payload(after: "4106", in: hexOnly), let a = byte(tail, at: 0) {
            stftPct = (Double(a) - 128.0) * 100.0 / 128.0
        }
        if let tail = payload(after: "4107", in: hexOnly), let a = byte(tail, at: 0) {
            ltftPct = (Double(a) - 128.0) * 100.0 / 128.0
        }
        if let tail = payload(after: "410B", in: hexOnly), let a = byte(tail, at: 0) {
            mapKpa = Double(a)
        }
        if let tail = payload(after: "410C", in: hexOnly), let a = byte(tail, at: 0), let b = byte(tail, at: 2) {
            rpm = Double(a * 256 + b) / 4.0; updated = true
        }
        if let tail = payload(after: "410D", in: hexOnly), let a = byte(tail, at: 0) {
            speedKmh = Double(a); updated = true
        }
        if let tail = payload(after: "410E", in: hexOnly), let a = byte(tail, at: 0) {
            timingAdvanceDeg = Double(a) / 2.0 - 64.0
        }
        if let tail = payload(after: "410F", in: hexOnly), let a = byte(tail, at: 0) {
            intakeTempC = Double(a) - 40.0
        }
        if let tail = payload(after: "4110", in: hexOnly), let a = byte(tail, at: 0), let b = byte(tail, at: 2) {
            mafGs = Double(a * 256 + b) / 100.0
        }
        if let tail = payload(after: "4111", in: hexOnly), let a = byte(tail, at: 0) {
            throttlePct = Double(a) * 100.0 / 255.0
        }
        if let tail = payload(after: "411F", in: hexOnly), let a = byte(tail, at: 0), let b = byte(tail, at: 2) {
            runTimeSec = a * 256 + b
        }
        if let tail = payload(after: "412F", in: hexOnly), let a = byte(tail, at: 0) {
            fuelLevelPct = Double(a) * 100.0 / 255.0
        }
        if let tail = payload(after: "4142", in: hexOnly), let a = byte(tail, at: 0), let b = byte(tail, at: 2) {
            voltage = Double(a * 256 + b) / 1000.0; updated = true
        }
        if let dtcPayload = payload(after: "43", in: hexOnly) {
            parseDTCBytes(dtcPayload)
        }
        if updated { recordSample() }
    }

    private func payload(after pid: String, in hex: String) -> String? {
        guard let range = hex.range(of: pid) else { return nil }
        return String(hex[range.upperBound...])
    }

    private func parseDTCBytes(_ hex: String) {
        var found: [DTCCode] = []
        var idx = 0
        while idx + 3 < hex.count {
            guard let b1 = byte(hex, at: idx), let b2 = byte(hex, at: idx + 2) else { break }
            idx += 4
            if b1 == 0 && b2 == 0 { continue }
            let prefixMap = ["P", "C", "B", "U"]
            let prefix = prefixMap[(b1 >> 6) & 0x03]
            let d1 = (b1 >> 4) & 0x03
            let d2 = b1 & 0x0F
            let d3 = (b2 >> 4) & 0x0F
            let d4 = b2 & 0x0F
            let code = String(format: "%@%X%X%X%X", prefix, d1, d2, d3, d4)
            let desc = vazDTCDictionary[code] ?? "Код неисправности OBD-II"
            found.append(DTCCode(code: code, description: desc))
        }
        dtcCodes = found
    }

    private func byte(_ value: String, at offset: Int) -> Int? {
        let chars = Array(value)
        guard offset >= 0, offset + 1 < chars.count else { return nil }
        return Int(String(chars[offset...offset + 1]), radix: 16)
    }
}
