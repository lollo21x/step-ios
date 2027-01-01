import CoreLocation
import Combine

final class Tracker: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var path: [CLLocationCoordinate2D] = []
    @Published var distance = 0.0
    @Published var recording = false
    @Published var denied = false
    private let manager = CLLocationManager()
    private var last: CLLocation?
    private(set) var started = Date()
    private var tooFast = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 5
        manager.activityType = .fitness
        manager.pausesLocationUpdatesAutomatically = false
        manager.requestWhenInUseAuthorization()
    }
    func start() {
        path = []; distance = 0; last = nil; tooFast = false; started = Date(); recording = true
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
    }
    func stop() {
        recording = false
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
    }
    func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard recording else { return }
        for l in locations where l.horizontalAccuracy >= 0 && l.horizontalAccuracy <= 30 && l.timestamp >= started {
            if let p = last {
                let d = l.distance(from: p), t = l.timestamp.timeIntervalSince(p.timestamp)
                // Oltre circa 29 km/h si presume un veicolo: il tratto non è valido
                if t <= 0 || d / t > 8 { tooFast = true }
                distance += d
            }
            last = l
            path.append(l.coordinate)
        }
    }
    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        denied = [.denied, .restricted].contains(m.authorizationStatus)
    }
    // Restituisce le celle dell'anello oppure il motivo del rifiuto
    func result() -> (cells: [Cell], error: String?) {
        if tooFast { return ([], "Velocità da veicolo rilevata: percorso non valido.") }
        guard distance >= 200, let a = path.first, let b = path.last else { return ([], "Percorso non valido o inferiore a 200 m.") }
        let gap = CLLocation(latitude: a.latitude, longitude: a.longitude).distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
        guard gap <= 35 else { return ([], "Anello aperto: mancavano \(Int(gap)) m al punto di partenza.") }
        let cells = Cell.inside(path)
        return (cells, cells.isEmpty ? "Area troppo piccola o troppo grande." : nil)
    }
}
