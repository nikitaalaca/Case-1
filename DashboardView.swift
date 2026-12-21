import SwiftUI
import MapKit
import MediaPlayer

struct DashboardView: View {
    @EnvironmentObject private var obd: BluetoothOBDManager
    @State private var selectedTab = 0
    @State private var showSafety = false

    private let accent = Color(red: 0.28, green: 0.68, blue: 1.0)
    private let background = Color(red: 0.025, green: 0.035, blue: 0.06)

    var body: some View {
        ZStack {
            LinearGradient(colors: [background, Color(red: 0.055, green: 0.075, blue: 0.12)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                Group {
                    switch selectedTab {
                    case 0: home
                    case 1: maps
                    case 2: media
                    case 3: diagnostics
                    default: settings
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                bottomBar
            }
        }
        .preferredColorScheme(.dark)
        .alert("Безопасность", isPresented: $showSafety) {
            Button("Понятно", role: .cancel) { }
        } message: { Text("Используйте приложение только на стоянке. Не отвлекайтесь от дороги во время движения.") }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 13).fill(accent.opacity(0.16)).frame(width: 42, height: 42)
                Image(systemName: "steeringwheel").font(.system(size: 22, weight: .semibold)).foregroundStyle(accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("VAZ DRIVE").font(.system(size: 17, weight: .bold, design: .rounded)).tracking(1.1)
                Text("2114  ·  1.6 8V  ·  M73 ITELMA").font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.43))
            }
            Spacer()
            HStack(spacing: 6) {
                Circle().fill(obd.isConnected ? Color.green : Color.orange).frame(width: 7, height: 7)
                Text(obd.isConnected ? "BLE LIVE" : "OFFLINE").font(.system(size: 9, weight: .bold, design: .rounded)).tracking(0.5)
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())
        }
        .padding(.horizontal, 20).padding(.top, 9).padding(.bottom, 12)
    }

    private var home: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide))).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.48))
                        Text(Date.now.formatted(date: .omitted, time: .shortened)).font(.system(size: 39, weight: .light, design: .rounded)).monospacedDigit()
                    }
                    Spacer()
                    Image(systemName: "car.side.fill").font(.system(size: 55)).foregroundStyle(accent.opacity(0.9)).shadow(color: accent.opacity(0.25), radius: 18)
                }
                HStack(spacing: 10) {
                    shortcut("Карты", icon: "map.fill", color: .cyan) { selectedTab = 1 }
                    shortcut("Музыка", icon: "waveform", color: .purple) { selectedTab = 2 }
                    shortcut("Авто", icon: "waveform.path.ecg", color: .green) { selectedTab = 3 }
                }
                vehicleCard
                HStack(spacing: 11) {
                    infoCard("Автомобиль", value: "ВАЗ 2114", detail: "1.6 · 8 клапанов", icon: "car.side.fill")
                    infoCard("Контроллер", value: "M73", detail: "Ителма", icon: "cpu")
                }
                Button { showSafety = true } label: {
                    Label("Безопасность за рулём", systemImage: "hand.raised.fill")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.42))
                }.buttonStyle(.plain).frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 20)
        }
    }

    private var vehicleCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("СОСТОЯНИЕ АВТОМОБИЛЯ").font(.system(size: 10, weight: .bold)).tracking(1).foregroundStyle(.white.opacity(0.45))
                    Text(obd.isConnected ? "Данные в реальном времени" : "Ожидание подключения OBD").font(.system(size: 12, weight: .medium))
                }
                Spacer()
                Text(obd.isConnected ? "LIVE" : "DEMO").font(.system(size: 9, weight: .bold)).foregroundStyle(obd.isConnected ? .green : .orange).padding(.horizontal, 9).padding(.vertical, 6).background((obd.isConnected ? Color.green : Color.orange).opacity(0.12), in: Capsule())
            }
            HStack(spacing: 0) {
                metric("Температура", value: obd.coolant.map { "\(Int($0))°" } ?? "—", icon: "thermometer.medium", color: .orange)
                metric("Обороты", value: obd.rpm.map { "\(Int($0))" } ?? "—", icon: "gauge.with.needle", color: accent)
                metric("Напряжение", value: obd.voltage.map { String(format: "%.1f V", $0) } ?? obd.adapterVoltage.map { String(format: "%.1f V", $0) } ?? "—", icon: "bolt.fill", color: .yellow)
            }
            Divider().overlay(.white.opacity(0.08))
            HStack(spacing: 8) {
                Image(systemName: "antenna.radiowaves.left.and.right").foregroundStyle(accent)
                Text(obd.statusText).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.62)).lineLimit(1)
                Spacer(minLength: 4)
                Button { obd.isConnected ? obd.disconnect() : obd.startScan() } label: {
                    Text(obd.isConnected ? "ОТКЛ." : (obd.isScanning ? "ПОИСК…" : "НАЙТИ ELM"))
                        .font(.system(size: 9, weight: .bold)).tracking(0.3).padding(.horizontal, 12).padding(.vertical, 9)
                        .background(accent.opacity(0.17), in: Capsule()).foregroundStyle(accent)
                }.disabled(obd.isScanning)
            }
        }
        .padding(17).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 25).stroke(.white.opacity(0.07), lineWidth: 1))
    }

    private var maps: some View {
        VStack(spacing: 14) {
            pageHeading("Карты", subtitle: "Навигация iPhone")
            Map(coordinateRegion: .constant(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 53.1959, longitude: 45.0183), span: MKCoordinateSpan(latitudeDelta: 0.12, longitudeDelta: 0.12)))).clipShape(RoundedRectangle(cornerRadius: 25)).overlay(alignment: .bottom) {
                HStack { Image(systemName: "location.fill"); Text("Откройте навигацию в предпочитаемом приложении") }.font(.system(size: 11, weight: .medium)).padding(12).frame(maxWidth: .infinity).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 15)).padding(12)
            }
            .overlay(RoundedRectangle(cornerRadius: 25).stroke(.white.opacity(0.08), lineWidth: 1))
        }.padding(18)
    }

    private var media: some View {
        VStack(alignment: .leading, spacing: 18) {
            pageHeading("Медиасистема", subtitle: "Воспроизведение iPhone")
            VStack(spacing: 16) {
                Image(systemName: "waveform.circle.fill").font(.system(size: 76)).foregroundStyle(.purple.gradient)
                Text("Музыка управляется iOS").font(.system(size: 17, weight: .semibold))
                Text("Используйте системный плеер или подключённую аудиосистему автомобиля.").font(.system(size: 12)).foregroundStyle(.white.opacity(0.48)).multilineTextAlignment(.center)
                Button { selectedTab = 0 } label: { Label("Открыть медиатеку", systemImage: "music.note.list").font(.system(size: 13, weight: .semibold)).padding(.horizontal, 18).padding(.vertical, 12).background(accent.opacity(0.18), in: Capsule()).foregroundStyle(accent) }
            }.frame(maxWidth: .infinity).padding(28).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 25))
            Spacer()
        }.padding(18)
    }

    private var diagnostics: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                pageHeading("Диагностика", subtitle: "OBD-II · BLE ELM327")
                vehicleCard
                VStack(alignment: .leading, spacing: 12) {
                    Text("ПОДДЕРЖИВАЕМЫЕ ПАРАМЕТРЫ").font(.system(size: 10, weight: .bold)).tracking(1).foregroundStyle(.white.opacity(0.42))
                    diagnosticRow("Температура ОЖ", value: obd.coolant.map { "\(Int($0)) °C" } ?? "Нет данных", icon: "thermometer")
                    diagnosticRow("Обороты двигателя", value: obd.rpm.map { "\(Int($0)) об/мин" } ?? "Нет данных", icon: "gauge.with.needle")
                    diagnosticRow("Напряжение ЭБУ", value: obd.voltage.map { String(format: "%.2f V", $0) } ?? "Нет данных", icon: "bolt")
                    diagnosticRow("Напряжение адаптера", value: obd.adapterVoltage.map { String(format: "%.2f V", $0) } ?? "Нет данных", icon: "car.battery.2")
                }.padding(17).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
                Text("Важно: доступность PID зависит от ЭБУ и протокола. Приложение пока не считывает и не сбрасывает DTC-коды.").font(.system(size: 11)).foregroundStyle(.white.opacity(0.4))
            }.padding(18)
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 16) {
            pageHeading("Настройки", subtitle: "VAZ DRIVE")
            VStack(spacing: 0) {
                settingRow("Подключение OBD", detail: obd.statusText, icon: "antenna.radiowaves.left.and.right") { obd.startScan() }
                Divider().overlay(.white.opacity(0.08))
                settingRow("О приложении", detail: "VAZ DRIVE · версия 1.1", icon: "info.circle") { showSafety = true }
            }.padding(.horizontal, 15).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
            Text("Для работы с ЭБУ нужен совместимый BLE OBD-II адаптер. Обычные ELM327 Bluetooth Classic на iOS не поддерживаются.").font(.system(size: 11)).foregroundStyle(.white.opacity(0.42))
            Spacer()
        }.padding(18)
    }

    private var bottomBar: some View {
        HStack(spacing: 0) {
            tab("house.fill", "Главная", 0)
            tab("map.fill", "Карты", 1)
            tab("music.note", "Музыка", 2)
            tab("waveform.path.ecg", "Авто", 3)
            tab("slider.horizontal.3", "Ещё", 4)
        }
        .padding(.top, 10).padding(.bottom, 7).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 23).stroke(.white.opacity(0.08), lineWidth: 1))
        .padding(.horizontal, 14).padding(.bottom, 7)
    }

    private func tab(_ icon: String, _ title: String, _ index: Int) -> some View {
        Button { withAnimation(.easeInOut(duration: 0.22)) { selectedTab = index } } label: {
            VStack(spacing: 4) { Image(systemName: icon).font(.system(size: 17, weight: .semibold)); Text(title).font(.system(size: 9, weight: .medium)) }
                .foregroundStyle(selectedTab == index ? accent : .white.opacity(0.43)).frame(maxWidth: .infinity)
        }.buttonStyle(.plain)
    }

    private func shortcut(_ title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) { Image(systemName: icon).font(.system(size: 19, weight: .semibold)).foregroundStyle(color); Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white) }
                .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading).padding(13).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 19))
        }.buttonStyle(.plain)
    }

    private func metric(_ title: String, value: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(color)
            Text(value).font(.system(size: 20, weight: .semibold, design: .rounded)).monospacedDigit().minimumScaleFactor(0.65).lineLimit(1)
            Text(title).font(.system(size: 9, weight: .medium)).foregroundStyle(.white.opacity(0.43)).lineLimit(1)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func infoCard(_ title: String, value: String, detail: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) { Image(systemName: icon).foregroundStyle(accent); Text(title).font(.system(size: 10)).foregroundStyle(.white.opacity(0.45)); Text(value).font(.system(size: 15, weight: .semibold)); Text(detail).font(.system(size: 10)).foregroundStyle(.white.opacity(0.4)) }
            .frame(maxWidth: .infinity, alignment: .leading).padding(14).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 19))
    }

    private func pageHeading(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) { Text(title).font(.system(size: 29, weight: .bold, design: .rounded)); Text(subtitle).font(.system(size: 12)).foregroundStyle(.white.opacity(0.45)) }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func diagnosticRow(_ title: String, value: String, icon: String) -> some View {
        HStack { Image(systemName: icon).foregroundStyle(accent).frame(width: 22); Text(title).font(.system(size: 12)); Spacer(); Text(value).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.7)) }
    }

    private func settingRow(_ title: String, detail: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { HStack(spacing: 12) { Image(systemName: icon).foregroundStyle(accent).frame(width: 22); VStack(alignment: .leading, spacing: 3) { Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white); Text(detail).font(.system(size: 10)).foregroundStyle(.white.opacity(0.42)) }; Spacer(); Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.25)) }.padding(.vertical, 13) }.buttonStyle(.plain)
    }
}
