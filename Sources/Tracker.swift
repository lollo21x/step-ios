import CoreLocation
import CoreMotion
import Combine

enum Activity: String, CaseIterable, Codable, Identifiable {
    case walk = "Camminata", run = "Corsa", hike = "Escursione", trail = "Trail running"
    var id: String { rawValue }
    // m/s sostenuti oltre i quali il tratto non è credibile
    var maxSpeed: Double { self == .walk || self == .hike ? 4 : 7.5 }
}

struct Point: Codable {
    let lat, lng: Double
    var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lng) }
    func meters(to p: Point) -> Double {
        CLLocation(latitude: lat, longitude: lng).distance(from: CLLocation(latitude: p.lat, longitude: p.lng))
    }
}

private struct Backup: Codable {
    let segments: [[Point]], distance: Double, elapsed: Double, steps: Int, activity: Activity, cells: [[Int]]
}

final class Tracker: NSObject, ObservableObject, CLLocationManagerDelegate {
    enum State { case idle, active, paused }
    @Published var state = State.idle
    @Published var segments: [[Point]] = []
    @Published var cells: Set<Cell> = []
    @Published var distance = 0.0
    @Published var steps = 0
    @Published var warning: String?
    @Published var denied = false
    private(set) var activity = Activity.walk
    private let manager = CLLocationManager()
    private let pedometer = CMPedometer()
    private let motion = CMMotionActivityManager()
    private var uid = ""
    private var last: CLLocation?
    private var resumed = Date()
    private var banked = 0.0, bankedSteps = 0
    private var fastSince: Date?
    private var inVehicle = false
    private var sinceLoop = 0.0
    private var mark: (segment: Int, count: Int, distance: Double, steps: Int, cells: Set<Cell>)?

    var elapsed: Double { banked + (state == .active ? Date().timeIntervalSince(resumed) : 0) }
    private var file: URL {
        URL.applicationSupportDirectory.appending(path: "run-\(uid).json")
    }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 5
        manager.activityType = .fitness
        manager.pausesLocationUpdatesAutomatically = false
        manager.requestWhenInUseAuthorization()
    }

    // Recupera un'attività interrotta, in pausa
    func restore(uid: String) {
        guard state == .idle else { return }
        self.uid = uid
        guard let data = try? Data(contentsOf: file), let b = try? JSONDecoder().decode(Backup.self, from: data) else { return }
        segments = b.segments; distance = b.distance; banked = b.elapsed
        steps = b.steps; activity = b.activity
        cells = Set(b.cells.map { Cell(y: $0[0], x: $0[1]) })
        state = .paused
        sync()
    }
    private func backup() {
        let b = Backup(segments: segments, distance: distance, elapsed: elapsed, steps: steps, activity: activity, cells: cells.map { [$0.y, $0.x] })
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(b).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func start(_ activity: Activity, uid: String) {
        discard()
        self.uid = uid; self.activity = activity
        segments = [[]]
        resume()
    }
    func resume() {
        resumed = Date(); bankedSteps = steps
        last = nil; fastSince = nil; mark = nil; inVehicle = false; warning = nil
        state = .active
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
        sync()
        if CMPedometer.isStepCountingAvailable() {
            pedometer.startUpdates(from: resumed) { [weak self] data, _ in
                guard let n = data?.numberOfSteps.intValue else { return }
                DispatchQueue.main.async { if let self, self.state == .active { self.steps = self.bankedSteps + n } }
            }
        }
        if CMMotionActivityManager.isActivityAvailable() {
            motion.startActivityUpdates(to: .main) { [weak self] a in
                guard let a, a.confidence == .high else { return }
                self?.inVehicle = (a.automotive || a.cycling) && !a.walking && !a.running
            }
        }
    }
    func pause() {
        guard state == .active else { return }
        banked = elapsed
        state = .paused
        halt()
        backup()
        sync()
    }
    private func halt() {
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        pedometer.stopUpdates()
        motion.stopActivityUpdates()
    }
    // Da chiamare solo dopo un salvataggio riuscito o su richiesta dell'utente
    func discard() {
        halt()
        try? FileManager.default.removeItem(at: file)
        state = .idle; segments = []; cells = []; distance = 0; steps = 0; banked = 0; sinceLoop = 0
        sync()
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard state == .active else { return }
        for l in locations where l.horizontalAccuracy >= 0 && l.horizontalAccuracy <= 30 && l.timestamp >= resumed { add(l) }
    }

    private func add(_ l: CLLocation) {
        let p = Point(lat: l.coordinate.latitude, lng: l.coordinate.longitude)
        if inVehicle {
            warning = "Veicolo o bici rilevati: tratto non conteggiato."
            if segments.last?.isEmpty == false { segments.append([]) }
            last = nil
            return
        }
        var d = 0.0
        if let q = last {
            d = l.distance(from: q)
            let t = l.timestamp.timeIntervalSince(q.timestamp)
            guard t > 0 else { return }
            let v = l.speed >= 0 && l.speedAccuracy >= 0 && l.speedAccuracy < 2 ? l.speed : d / t
            if v > activity.maxSpeed {
                if fastSince == nil { fastSince = l.timestamp }
                if l.timestamp.timeIntervalSince(fastSince!) > 15 { reject("Velocità non compatibile con \(activity.rawValue.lowercased())."); return }
                if v > 12 { return } // salto del GPS
            } else { fastSince = nil; warning = nil }
            // Buco di segnale: non si unisce con una linea retta
            if t > 30 && d > 100 { segments.append([]); d = 0 }
        } else if let end = segments.last?.last, end.meters(to: p) > 50 {
            segments.append([]) // spostamento durante la pausa
        }
        last = l
        if segments.isEmpty { segments = [[]] }
        let s = segments.count - 1
        if mark?.segment != s { mark = (s, segments[s].count, distance, steps, cells) }
        segments[s].append(p)
        distance += d; sinceLoop += d
        checkSteps()
        findLoop()
        sync()
        if segments.reduce(0, { $0 + $1.count }) % 5 == 0 { backup() }
    }

    // In 300 m a piedi servono ben più di 80 passi
    private func checkSteps() {
        guard let m = mark, distance - m.distance >= 300 else { return }
        if CMPedometer.authorizationStatus() == .authorized && steps - m.steps < 80 {
            reject("Troppi pochi passi per la distanza percorsa.")
        } else { mark = (m.segment, segments[m.segment].count, distance, steps, cells) }
    }
    private func reject(_ reason: String) {
        warning = reason
        if let m = mark, m.segment == segments.count - 1 {
            segments[m.segment] = Array(segments[m.segment].prefix(m.count))
            distance = m.distance; cells = m.cells
        }
        segments.append([])
        last = nil; fastSince = nil; mark = nil; sinceLoop = 0
    }

    // Un anello si chiude quando si ripassa vicino a un punto qualsiasi del percorso
    private func findLoop() {
        guard sinceLoop >= 200, let s = segments.last, let end = s.last else { return }
        var back = 0.0, next = 200.0
        for j in stride(from: s.count - 2, through: 0, by: -1) {
            back += s[j].meters(to: s[j + 1])
            if back >= next && s[j].meters(to: end) <= 30 {
                let found = Self.area(Array(s[j...]))
                if !found.isEmpty { cells.formUnion(found); sinceLoop = 0; return }
                next = back + 100
            }
        }
    }
    // Scarta i tracciati quasi senza larghezza (andata e ritorno sulla stessa strada)
    private static func area(_ ring: [Point]) -> [Cell] {
        guard let a = ring.first, let b = ring.last else { return [] }
        let length = zip(ring, ring.dropFirst()).reduce(a.meters(to: b)) { $0 + $1.0.meters(to: $1.1) }
        let found = Cell.inside(ring.map(\.coordinate))
        return Double(Cell.area(found.count, latitude: a.lat)) >= length * 12 ? found : []
    }

    // Anelli già chiusi, più quelli lasciati con un piccolo varco (fino al 20% del tracciato, max 150 m)
    func finalCells() -> [Cell] {
        var all = cells
        for s in segments {
            guard let a = s.first, let b = s.last else { continue }
            let length = zip(s, s.dropFirst()).reduce(0) { $0 + $1.0.meters(to: $1.1) }
            if length >= 200 && a.meters(to: b) <= min(150, length * 0.2) { all.formUnion(Self.area(s)) }
        }
        return Array(all)
    }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        denied = [.denied, .restricted].contains(m.authorizationStatus)
    }
}
