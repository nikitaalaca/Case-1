import SwiftUI
import MapKit
import Charts

struct DashboardView: View {
    @EnvironmentObject private var obd: BluetoothOBDManager
    @EnvironmentObject private var media: MediaPlayerManager

    @State private var selectedTab = 0
    @State private var showSafety = false
    @State private var showHUD = false
    @State private var showConsole = false
    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 53.1959, longitude: 45.0183),
            span: MKCoordinateSpan(latitudeDelta: 0.12, longitudeDelta: 0.12)
        )
    )

    private let accent = Color(red: 0.30, green: 0.72, blue: 1.0)

    var body: some View {
        ZStack {
            liquidGlassBackdrop
            VStack(spacing: 0) {
                topBar
                Group {
                    switch selectedTab {
                    case 0: home
                    case 1: maps
                    case 2: mediaView
                    case 3: diagnostics
                    default: settings
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity.combined(with: .scale(scale: 0.985)))

                bottomBar
            }
        }
        .preferredColorScheme(.dark)
        .fullScreenCover(isPresented: $showHUD) {
            HUDClusterView()
                .environmentObject(obd)
        }
        .sheet(isPresented: $showConsole) {
            consoleSheet
        }
        .alert("Безопасность", isPresented: $showSafety) {
            Button("Понятно", role: .cancel) { }
        } message: {
            Text("Используйте приложение только на стоянке. Не отвлекайтесь от дороги во время движения.")
        }
    }

    private var liquidGlassBackdrop: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.025, green: 0.045, blue: 0.095),
                    Color(red: 0.055, green: 0.105, blue: 0.20),
                    Color(red: 0.02, green: 0.03, blue: 0.07)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .fill((obd.isOverheating ? Color.red : accent).opacity(0.24))
                .frame(width: 340, height: 340)
                .blur(radius: 95)
                .offset(x: -120, y: -220)
            Circle()
                .fill(Color.purple.opacity(0.18))
                .frame(width: 300, height: 300)
                .blur(radius: 100)
                .offset(x: 150, y: 180)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.6), value: obd.isOverheating)
    }

    private var topBar: some View {
        GlassContainer(spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    Image(systemName: "steeringwheel")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 42, height: 42)
                }
                .liquidGlass(cornerRadius: 15)

                VStack(alignment: .leading, spacing: 2) {
                    Text("VAZ DRIVE")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .tracking(1.1)
                    Text("2114 · 1.6 8V · M73")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                }

                Spacer()

                Button { showHUD = true } label: {
                    Image(systemName: "gauge.with.dots.needle.67percent")
                        .font(.system(size: 14, weight: .semibold))
                        .padding(9)
                        .liquidGlassCapsule(tint: accent, interactive: true)
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        obd.toggleDemoMode()
                    }
                } label: {
                    Text(obd.isDemoMode ? "DEMO ON" : "DEMO")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(obd.isDemoMode ? .cyan : .white.opacity(0.8))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .liquidGlassCapsule(tint: obd.isDemoMode ? .cyan : .clear, interactive: true)
                }
                .buttonStyle(.plain)

                HStack(spacing: 5) {
                    Circle()
                        .fill(obd.isConnected ? Color.green : (obd.isDemoMode ? Color.cyan : Color.orange))
                        .frame(width: 7, height: 7)
                    Text(obd.isConnected ? "LIVE" : (obd.isDemoMode ? "DEMO" : "OFF"))
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 8)
                .liquidGlassCapsule()
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 8)
        }
    }

    private var home: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.52))
                        Text(Date.now.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 40, weight: .light, design: .rounded))
                            .monospacedDigit()
                    }
                    Spacer()
                    Image(systemName: "car.side.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(
                            LinearGradient(colors: [.white, accent], startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                        .shadow(color: accent.opacity(0.35), radius: 22)
                }
                .padding(16)
                .liquidGlass(cornerRadius: 26)

                GlassContainer(spacing: 10) {
                    HStack(spacing: 10) {
                        shortcut("Карты", icon: "map.fill", color: .cyan) { selectedTab = 1 }
                        shortcut("Музыка", icon: "waveform", color: .purple) { selectedTab = 2 }
                        shortcut("Авто", icon: "waveform.path.ecg", color: .green) { selectedTab = 3 }
                        shortcut("HUD", icon: "speedometer", color: .orange) { showHUD = true }
                    }
                }

                HStack(spacing: 8) {
                    ForEach(DriveProfile.allCases) { profile in
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                obd.setProfile(profile)
                            }
                        } label: {
                            Text(profile.rawValue)
                                .font(.system(size: 10.5, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .liquidGlassCapsule(tint: obd.activeProfile == profile ? accent : .clear, interactive: true)
                                .foregroundStyle(obd.activeProfile == profile ? .white : .white.opacity(0.65))
                        }
                        .buttonStyle(.plain)
                    }
                }

                vehicleCard

                HStack(spacing: 11) {
                    infoCard("Автомобиль", value: "ВАЗ 2114", detail: "1.6 · 8 клапанов", icon: "car.side.fill")
                    infoCard("Контроллер", value: "M73", detail: "Ителма · E3", icon: "cpu")
                }

                Button { showSafety = true } label: {
                    Label("Безопасность за рулём", systemImage: "hand.raised.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.46))
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 18)
        }
    }

    private var vehicleCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("СОСТОЯНИЕ АВТОМОБИЛЯ")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1)
                        .foregroundStyle(.white.opacity(0.48))
                    if obd.isOverheating {
                        Text("Внимание: перегрев ОЖ!")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.red)
                    } else if obd.isVoltageAlert {
                        Text("Отклонение напряжения бортсети")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.orange)
                    } else {
                        Text(obd.isConnected ? "Данные в реальном времени" : (obd.isDemoMode ? "Симуляция датчиков активна" : "Ожидание подключения OBD"))
                            .font(.system(size: 12, weight: .medium))
                    }
                }
                Spacer()
                Text(obd.isConnected ? "LIVE" : (obd.isDemoMode ? "DEMO" : "IDLE"))
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(obd.isConnected ? .green : (obd.isDemoMode ? .cyan : .orange))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background((obd.isConnected ? Color.green : (obd.isDemoMode ? Color.cyan : Color.orange)).opacity(0.15), in: Capsule())
            }

            HStack(spacing: 0) {
                metric("ОЖ", value: obd.coolant.map { "\(Int($0))°" } ?? "—", icon: "thermometer.medium", color: obd.isOverheating ? .red : .orange)
                metric("Обороты", value: obd.rpm.map { "\(Int($0))" } ?? "—", icon: "gauge.with.needle", color: accent)
                metric("Скорость", value: obd.speedKmh.map { "\(Int($0))" } ?? "—", icon: "speedometer", color: .mint)
                metric("Бортсеть", value: (obd.voltage ?? obd.adapterVoltage).map { String(format: "%.1fV", $0) } ?? "—", icon: "bolt.fill", color: obd.isVoltageAlert ? .red : .yellow)
            }

            Divider().overlay(.white.opacity(0.1))

            HStack(spacing: 8) {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .foregroundStyle(accent)
                Text(obd.statusText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.68))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button {
                    obd.isConnected ? obd.disconnect() : obd.startScan()
                } label: {
                    Text(obd.isConnected ? "ОТКЛ." : (obd.isScanning ? "ПОИСК…" : "НАЙТИ ELM"))
                        .font(.system(size: 9, weight: .bold))
                        .tracking(0.3)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .liquidGlassCapsule(tint: accent, interactive: true)
                        .foregroundStyle(.white)
                }
                .disabled(obd.isScanning)
            }
        }
        .padding(16)
        .liquidGlass(cornerRadius: 26, tint: obd.isOverheating ? .red : .clear)
    }

    private var maps: some View {
        VStack(spacing: 12) {
            pageHeading("Карты", subtitle: "Навигация CarPlay")
            HStack(spacing: 8) {
                mapQuickButton("АЗС", icon: "fuelpump.fill", query: "АЗС")
                mapQuickButton("Мойка", icon: "drop.fill", query: "Автомойка")
                mapQuickButton("СТО", icon: "wrench.and.screwdriver.fill", query: "Автосервис")
            }
            Map(position: $cameraPosition) {
                UserAnnotation()
            }
            .mapControls {
                MapUserLocationButton()
                MapCompass()
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(alignment: .bottom) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Apple Maps")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Открыть внешний маршрут")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    Spacer()
                    Button {
                        if let url = URL(string: "maps://") {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Label("Открыть", systemImage: "arrow.up.right")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .liquidGlassCapsule(tint: accent, interactive: true)
                    }
                }
                .padding(12)
                .liquidGlass(cornerRadius: 18)
                .padding(12)
            }
        }
        .padding(16)
    }

    private func mapQuickButton(_ title: String, icon: String, query: String) -> some View {
        Button {
            let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
            if let url = URL(string: "http://maps.apple.com/?q=\(encoded)") {
                UIApplication.shared.open(url)
            }
        } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 11, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .liquidGlass(cornerRadius: 14, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private var mediaView: some View {
        VStack(alignment: .leading, spacing: 16) {
            pageHeading("Медиасистема", subtitle: media.authStatusText)
            VStack(spacing: 18) {
                if let art = media.artwork {
                    Image(uiImage: art)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 118, height: 118)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .shadow(color: .purple.opacity(0.35), radius: 18)
                } else {
                    ZStack {
                        Circle()
                            .fill(Color.purple.opacity(0.22))
                            .frame(width: 108, height: 108)
                            .blur(radius: 14)
                        Image(systemName: "waveform.circle.fill")
                            .font(.system(size: 74))
                            .foregroundStyle(.purple.gradient)
                    }
                }

                VStack(spacing: 4) {
                    Text(media.title)
                        .font(.system(size: 17, weight: .semibold))
                        .lineLimit(1)
                    Text(media.artist)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.58))
                        .lineLimit(1)
                }

                if !media.isAuthorized {
                    Button {
                        media.requestAccessAndRefresh()
                    } label: {
                        Label("Разрешить доступ к Apple Music", systemImage: "music.note")
                            .font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .liquidGlassCapsule(tint: .purple, interactive: true)
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 28) {
                    Button { media.previousTrack() } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 22))
                            .padding(12)
                            .liquidGlassCapsule(interactive: true)
                    }

                    Button { media.togglePlayPause() } label: {
                        Image(systemName: media.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 26))
                            .frame(width: 64, height: 64)
                            .liquidGlassCapsule(tint: accent, interactive: true)
                    }

                    Button { media.nextTrack() } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 22))
                            .padding(12)
                            .liquidGlassCapsule(interactive: true)
                    }
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
            .padding(26)
            .liquidGlass(cornerRadius: 28, tint: .purple)
            Spacer()
        }
        .padding(16)
    }

    private var diagnostics: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    pageHeading("Диагностика", subtitle: "OBD-II · Все датчики")
                    Button { showConsole = true } label: {
                        Image(systemName: "terminal")
                            .padding(10)
                            .liquidGlass(cornerRadius: 12, interactive: true)
                    }
                    .buttonStyle(.plain)
                }

                vehicleCard

                if !obd.history.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("ГРАФИКИ ОЖ И ОБОРОТОВ")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(1)
                            .foregroundStyle(.white.opacity(0.45))

                        Chart(obd.history) { sample in
                            LineMark(x: .value("Время", sample.time), y: .value("ОЖ", sample.coolant))
                                .foregroundStyle(.orange)
                                .interpolationMethod(.catmullRom)
                        }
                        .frame(height: 100)

                        Chart(obd.history) { sample in
                            AreaMark(x: .value("Время", sample.time), y: .value("RPM", sample.rpm))
                                .foregroundStyle(accent.opacity(0.24))
                            LineMark(x: .value("Время", sample.time), y: .value("RPM", sample.rpm))
                                .foregroundStyle(accent)
                                .interpolationMethod(.catmullRom)
                        }
                        .frame(height: 100)
                    }
                    .padding(16)
                    .liquidGlass(cornerRadius: 24)
                }

                VStack(alignment: .leading, spacing: 11) {
                    Text("ПОЛНЫЙ СПИСОК ДАТЧИКОВ")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1)
                        .foregroundStyle(.white.opacity(0.45))
                    diagnosticRow("Температура ОЖ (0105)", value: obd.coolant.map { "\(Int($0)) °C" } ?? "—", icon: "thermometer")
                    diagnosticRow("Обороты (010C)", value: obd.rpm.map { "\(Int($0)) об/мин" } ?? "—", icon: "gauge.with.needle")
                    diagnosticRow("Скорость (010D)", value: obd.speedKmh.map { "\(Int($0)) км/ч" } ?? "—", icon: "speedometer")
                    diagnosticRow("Нагрузка двигателя (0104)", value: obd.engineLoadPct.map { String(format: "%.1f %%", $0) } ?? "—", icon: "chart.bar.fill")
                    diagnosticRow("Дроссель TPS (0111)", value: obd.throttlePct.map { String(format: "%.1f %%", $0) } ?? "—", icon: "slider.horizontal.3")
                    diagnosticRow("Воздух на впуске IAT (010F)", value: obd.intakeTempC.map { "\(Int($0)) °C" } ?? "—", icon: "wind")
                    diagnosticRow("Давление MAP (010B)", value: obd.mapKpa.map { "\(Int($0)) кПа" } ?? "—", icon: "barometer")
                    diagnosticRow("УОЗ (010E)", value: obd.timingAdvanceDeg.map { String(format: "%.1f°", $0) } ?? "—", icon: "bolt.horizontal")
                    diagnosticRow("Расход воздуха MAF (0110)", value: obd.mafGs.map { String(format: "%.2f г/с", $0) } ?? "—", icon: "aqi.medium")
                    diagnosticRow("STFT корр. топлива (0106)", value: obd.stftPct.map { String(format: "%.1f %%", $0) } ?? "—", icon: "percent")
                    diagnosticRow("LTFT корр. топлива (0107)", value: obd.ltftPct.map { String(format: "%.1f %%", $0) } ?? "—", icon: "percent")
                    diagnosticRow("Уровень топлива (012F)", value: obd.fuelLevelPct.map { "\(Int($0)) %" } ?? "—", icon: "fuelpump.fill")
                    diagnosticRow("Время работы (011F)", value: obd.runTimeSec.map { "\($0 / 60)м \($0 % 60)с" } ?? "—", icon: "clock")
                    diagnosticRow("Напряжение ЭБУ (0142)", value: obd.voltage.map { String(format: "%.2f V", $0) } ?? "—", icon: "bolt")
                    diagnosticRow("Напряжение адаптера (ATRV)", value: obd.adapterVoltage.map { String(format: "%.2f V", $0) } ?? "—", icon: "car.battery.2")
                }
                .padding(16)
                .liquidGlass(cornerRadius: 24)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("КОДЫ ОШИБОК (DTC)")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(1)
                            .foregroundStyle(.white.opacity(0.45))
                        Spacer()
                        Button("Считать") { obd.readDTCs() }
                            .font(.system(size: 11, weight: .semibold))
                        Button("Сбросить") { obd.clearDTCs() }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.orange)
                    }

                    if obd.dtcCodes.isEmpty {
                        Text("Ошибок не обнаружено")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.5))
                    } else {
                        ForEach(obd.dtcCodes) { item in
                            HStack(alignment: .top) {
                                Text(item.code)
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.orange)
                                Text(item.description)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                        }
                    }
                }
                .padding(16)
                .liquidGlass(cornerRadius: 24)
            }
            .padding(16)
        }
    }

    private var settings: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                pageHeading("Настройки", subtitle: "VAZ DRIVE · v1.4 Liquid Glass")
                VStack(spacing: 0) {
                    settingRow("Демо-режим", detail: obd.isDemoMode ? "Включён (все датчики M73)" : "Выключен", icon: "sparkles") {
                        obd.toggleDemoMode()
                    }
                    Divider().overlay(.white.opacity(0.1))
                    settingRow("Подключение OBD", detail: obd.statusText, icon: "antenna.radiowaves.left.and.right") {
                        obd.startScan()
                    }
                    Divider().overlay(.white.opacity(0.1))
                    settingRow("Лог ELM327", detail: "Показать сырые команды TX/RX", icon: "terminal") {
                        showConsole = true
                    }
                    Divider().overlay(.white.opacity(0.1))
                    settingRow("О приложении", detail: "VAZ DRIVE · версия 1.4", icon: "info.circle") {
                        showSafety = true
                    }
                }
                .padding(.horizontal, 15)
                .liquidGlass(cornerRadius: 24)

                VStack(alignment: .leading, spacing: 12) {
                    Text("ПОРОГИ ТРЕВОГ")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1)
                        .foregroundStyle(.white.opacity(0.45))

                    HStack {
                        Text("Перегрев ОЖ")
                        Spacer()
                        Text("\(Int(obd.overheatThreshold)) °C").monospacedDigit()
                    }
                    .font(.system(size: 12))
                    Slider(value: $obd.overheatThreshold, in: 90...108, step: 1)
                        .tint(.orange)

                    Toggle("Автопереподключение BLE", isOn: $obd.autoReconnect)
                        .font(.system(size: 12))
                        .tint(accent)
                }
                .padding(16)
                .liquidGlass(cornerRadius: 24)

                Text("Для работы с ЭБУ нужен совместимый BLE OBD-II адаптер. Обычные ELM327 Bluetooth Classic на iOS не поддерживаются.")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .padding(16)
        }
    }

    private var consoleSheet: some View {
        NavigationStack {
            List(obd.consoleLog.reversed(), id: \.self) { line in
                Text(line)
                    .font(.system(size: 11, design: .monospaced))
            }
            .navigationTitle("Лог ELM327")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { showConsole = false }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var bottomBar: some View {
        GlassContainer(spacing: 4) {
            HStack(spacing: 0) {
                tab("house.fill", "Главная", 0)
                tab("map.fill", "Карты", 1)
                tab("music.note", "Музыка", 2)
                tab("waveform.path.ecg", "Авто", 3)
                tab("slider.horizontal.3", "Ещё", 4)
            }
            .padding(.top, 10)
            .padding(.bottom, 8)
            .liquidGlass(cornerRadius: 26)
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
    }

    private func tab(_ icon: String, _ title: String, _ index: Int) -> some View {
        Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                selectedTab = index
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold))
                Text(title).font(.system(size: 9, weight: .medium))
            }
            .foregroundStyle(selectedTab == index ? accent : .white.opacity(0.48))
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private func shortcut(_ title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(color)
                Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity, minHeight: 70, alignment: .leading)
            .padding(12)
            .liquidGlass(cornerRadius: 20, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private func metric(_ title: String, value: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(color)
            Text(value).font(.system(size: 17, weight: .semibold, design: .rounded)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
            Text(title).font(.system(size: 9, weight: .medium)).foregroundStyle(.white.opacity(0.46)).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func infoCard(_ title: String, value: String, detail: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: icon).foregroundStyle(accent)
            Text(title).font(.system(size: 10)).foregroundStyle(.white.opacity(0.48))
            Text(value).font(.system(size: 15, weight: .semibold))
            Text(detail).font(.system(size: 10)).foregroundStyle(.white.opacity(0.42))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .liquidGlass(cornerRadius: 21)
    }

    private func pageHeading(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 29, weight: .bold, design: .rounded))
            Text(subtitle).font(.system(size: 12)).foregroundStyle(.white.opacity(0.48))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func diagnosticRow(_ title: String, value: String, icon: String) -> some View {
        HStack {
            Image(systemName: icon).foregroundStyle(accent).frame(width: 22)
            Text(title).font(.system(size: 12))
            Spacer()
            Text(value).font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(.white.opacity(0.82))
        }
    }

    private func settingRow(_ title: String, detail: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(accent).frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    Text(detail).font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.28))
            }
            .padding(.vertical, 13)
        }
        .buttonStyle(.plain)
    }
}
