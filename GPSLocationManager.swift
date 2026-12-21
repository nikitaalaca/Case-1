import Foundation
import CoreLocation
import Combine

/// GPS-телеметрия для сверки реальной скорости со спидометром / OBD (010D).
final class GPSLocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var speedKmh: Double = 0.0
    @Published var altitudeM: Double = 0.0
    @Published var isAuthorized = false
    @Published var statusText = "GPS ожидание"

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.distanceFilter = 2.0
    }

    func requestAndStart() {
        let status = manager.authorizationStatus
        switch status {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            isAuthorized = true
            statusText = "GPS активен"
            manager.startUpdatingLocation()
        case .denied, .restricted:
            isAuthorized = false
            statusText = "GPS запрещён"
        @unknown default:
            break
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
            isAuthorized = true
            statusText = "GPS активен"
            manager.startUpdatingLocation()
        } else {
            isAuthorized = false
            statusText = "GPS отключён"
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        if loc.speed >= 0 {
            speedKmh = loc.speed * 3.6
        }
        altitudeM = loc.altitude
    }
}
