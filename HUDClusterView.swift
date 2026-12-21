import SwiftUI

/// Информативная цифровая приборка в стиле Apple / спорт-кластер (вдохновлено референсом пользователя):
/// - Слева: спидометр с дуговой шкалой и запасом/топливом
/// - По центру: вид авто сверху + 4 живых датчика вокруг
/// - Справа: тахометр с красной/оранжевой шкалой, передачей/режимом и температурой ОЖ
struct HUDClusterView: View {
    @EnvironmentObject private var obd: BluetoothOBDManager
    @Environment(\.dismiss) private var dismiss
    @State private var mirrored = false

    private let accentOrange = Color(red: 1.0, green: 0.42, blue: 0.14)
    private let accentBlue = Color(red: 0.30, green: 0.72, blue: 1.0)

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.black, Color(red: 0.04, green: 0.05, blue: 0.08), Color.black],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 18) {
                topStatusBar

                GeometryReader { geo in
                    let isLandscape = geo.size.width > geo.size.height
                    if isLandscape {
                        HStack(spacing: 18) {
                            speedGauge
                                .frame(maxWidth: .infinity)
                            centerCarTelemetry
                                .frame(width: min(220, geo.size.width * 0.28))
                            tachGauge
                                .frame(maxWidth: .infinity)
                        }
                        .padding(.horizontal, 14)
                    } else {
                        VStack(spacing: 18) {
                            HStack(spacing: 14) {
                                speedGauge
                                tachGauge
                            }
                            centerCarTelemetry
                        }
                        .padding(.horizontal, 16)
                    }
                }

                bottomInfoStrip
            }
            .padding(.vertical, 14)
            .scaleEffect(x: mirrored ? -1 : 1, y: 1)
        }
        .preferredColorScheme(.dark)
    }

    private var topStatusBar: some View {
        HStack {
            HStack(spacing: 8) {
                Circle()
                    .fill(obd.isConnected ? .green : (obd.isDemoMode ? .cyan : .orange))
                    .frame(width: 8, height: 8)
                Text(obd.isConnected ? "OBD LIVE" : (obd.isDemoMode ? "DEMO M73" : "OFFLINE"))
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.75))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .liquidGlassCapsule()

            Spacer()

            Text(obd.intakeTempC.map { "\(Int($0))°C  " } ?? "—°C  ")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.85))
                + Text(obd.activeProfile.rawValue.uppercased())
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(accentOrange)

            Spacer()

            HStack(spacing: 8) {
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        mirrored.toggle()
                    }
                } label: {
                    Image(systemName: "rectangle.portrait.and.arrow.right.and.arrow.left")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(9)
                        .liquidGlassCapsule(interactive: true)
                }
                .buttonStyle(.plain)

                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .padding(9)
                        .liquidGlassCapsule(interactive: true)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
    }

    private var speedGauge: some View {
        let speed = min(max(obd.speedKmh ?? 0, 0), 200)
        let progress = speed / 200.0
        return ZStack {
            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 16)
            Circle()
                .trim(from: 0.14, to: 0.14 + 0.72 * progress)
                .stroke(
                    LinearGradient(colors: [accentOrange, .white], startPoint: .bottomLeading, endPoint: .topTrailing),
                    style: StrokeStyle(lineWidth: 16, lineCap: .round)
                )
                .rotationEffect(.degrees(90))
                .animation(.easeOut(duration: 0.25), value: speed)

            VStack(spacing: 2) {
                Text("\(Int(speed))")
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Text("км/ч")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                if let fuel = obd.fuelLevelPct {
                    Label("\(Int(fuel))%", systemImage: "fuelpump.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.72))
                        .padding(.top, 8)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .padding(10)
    }

    private var tachGauge: some View {
        let rpmVal = min(max(obd.rpm ?? 0, 0), 7000)
        let progress = rpmVal / 7000.0
        return ZStack {
            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 16)
            Circle()
                .trim(from: 0.14, to: 0.14 + 0.72 * progress)
                .stroke(
                    LinearGradient(colors: [accentOrange, .red], startPoint: .bottomLeading, endPoint: .topTrailing),
                    style: StrokeStyle(lineWidth: 16, lineCap: .round)
                )
                .rotationEffect(.degrees(90))
                .animation(.easeOut(duration: 0.22), value: rpmVal)

            VStack(spacing: 2) {
                Text(obd.estimatedGear)
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(obd.activeProfile.rawValue)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(accentOrange)
                Label(obd.coolant.map { "\(Int($0))°C" } ?? "—", systemImage: "thermometer.medium")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(obd.isOverheating ? .red : .white.opacity(0.75))
                    .padding(.top, 8)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .padding(10)
    }

    private var centerCarTelemetry: some View {
        HStack(spacing: 10) {
            VStack(spacing: 28) {
                cornerReadout(
                    value: obd.coolant.map { "\(Int($0))°" } ?? "—",
                    unit: "ОЖ"
                )
                cornerReadout(
                    value: obd.throttlePct.map { "\(Int($0))%" } ?? "—",
                    unit: "ДРОС."
                )
            }

            ZStack {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.22), Color.white.opacity(0.05)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 62, height: 122)
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .stroke(Color.white.opacity(0.25), lineWidth: 1)
                    )
                Image(systemName: "car.top.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(
                        LinearGradient(colors: [.white, accentBlue], startPoint: .top, endPoint: .bottom)
                    )
                    .shadow(color: accentBlue.opacity(0.35), radius: 14)
            }

            VStack(spacing: 28) {
                cornerReadout(
                    value: (obd.voltage ?? obd.adapterVoltage).map { String(format: "%.1f", $0) } ?? "—",
                    unit: "ВОЛЬТ"
                )
                cornerReadout(
                    value: obd.engineLoadPct.map { "\(Int($0))%" } ?? "—",
                    unit: "НАГР."
                )
            }
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 12)
        .liquidGlass(cornerRadius: 26)
    }

    private func cornerReadout(value: String, unit: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
            Text(unit)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.5))
        }
        .frame(minWidth: 48)
    }

    private var bottomInfoStrip: some View {
        HStack(spacing: 14) {
            miniChip("RPM", obd.rpm.map { "\(Int($0))" } ?? "—")
            miniChip("MAP", obd.mapKpa.map { "\(Int($0)) kPa" } ?? "—")
            miniChip("УОЗ", obd.timingAdvanceDeg.map { String(format: "%.1f°", $0) } ?? "—")
            miniChip("MAF", obd.mafGs.map { String(format: "%.1f г/с", $0) } ?? "—")
        }
        .padding(.horizontal, 16)
    }

    private func miniChip(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.48))
            Text(value).font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .liquidGlass(cornerRadius: 16)
    }
}
