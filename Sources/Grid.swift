import CoreLocation

// Il territorio è una griglia di celle di circa 22 x 22 m (alle latitudini italiane)
struct Cell: Hashable {
    static let dLat = 0.0002, dLng = 0.00027
    let y: Int, x: Int
    var id: String { "\(y)_\(x)" }
    var corners: [CLLocationCoordinate2D] {
        [(0, 0), (0, 1), (1, 1), (1, 0)].map {
            CLLocationCoordinate2D(latitude: Double(y + $0.0) * Cell.dLat, longitude: Double(x + $0.1) * Cell.dLng)
        }
    }
    static func area(_ count: Int, latitude: Double = 43) -> Int {
        Int(Double(count) * dLat * 111_320 * dLng * 111_320 * cos(latitude * .pi / 180))
    }
    // Celle il cui centro ricade nell'anello (ray casting)
    static func inside(_ ring: [CLLocationCoordinate2D]) -> [Cell] {
        let lats = ring.map(\.latitude), lngs = ring.map(\.longitude)
        guard ring.count > 3, let a = lats.min(), let b = lats.max(), let c = lngs.min(), let d = lngs.max(),
              (b - a) / dLat * (d - c) / dLng < 20_000 else { return [] }
        var result: [Cell] = []
        for y in Int(floor(a / dLat))...Int(floor(b / dLat)) {
            for x in Int(floor(c / dLng))...Int(floor(d / dLng)) {
                let lat = (Double(y) + 0.5) * dLat, lng = (Double(x) + 0.5) * dLng
                var isInside = false
                var j = ring.count - 1
                for i in ring.indices {
                    let p = ring[i], q = ring[j]
                    if (p.latitude > lat) != (q.latitude > lat),
                       lng < (q.longitude - p.longitude) * (lat - p.latitude) / (q.latitude - p.latitude) + p.longitude { isInside.toggle() }
                    j = i
                }
                if isInside { result.append(Cell(y: y, x: x)) }
            }
        }
        return result
    }
}
