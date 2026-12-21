import SwiftUI

@main
struct VAZ_DRIVEApp: App {
    @StateObject private var bluetooth = BluetoothOBDManager()
    @StateObject private var mediaPlayer = MediaPlayerManager()

    var body: some Scene {
        WindowGroup {
            DashboardView()
                .environmentObject(bluetooth)
                .environmentObject(mediaPlayer)
                .preferredColorScheme(.dark)
        }
    }
}
