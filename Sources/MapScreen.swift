import SwiftUI
import MapKit
import FirebaseFirestore

struct MapScreen: View {
    let uid: String
    @ObservedObject var tracker: Tracker
    @State private var camera: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var owned: [Cell: String] = [:]
    @State private var listener: ListenerRegistration?
    @State private var message = "Chiudi un anello per conquistare l'area."
    @State private var saving = false

    var body: some View {
        Map(position: $camera) {
            UserAnnotation()
            ForEach(Array(owned.keys), id: \.self) { c in
                MapPolygon(coordinates: c.corners).foregroundStyle((owned[c] == uid ? Color.step : .indigo).opacity(0.4))
            }
            if tracker.path.count > 1 { MapPolyline(coordinates: tracker.path).stroke(Color.step, lineWidth: 5) }
        }
        .mapControls { MapUserLocationButton() }
        .onMapCameraChange(frequency: .onEnd) { load($0.region) }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Text("\(Int(tracker.distance)) m").font(.title.bold().monospacedDigit())
                Text(tracker.denied ? "Consenti la posizione nelle Impostazioni." : message).font(.footnote)
                Button(tracker.recording ? "Termina" : "Inizia") { toggle() }
                    .buttonStyle(.borderedProminent).controlSize(.large).disabled(saving || tracker.denied)
            }.frame(maxWidth: .infinity).padding().background(.regularMaterial)
        }
    }

    func load(_ r: MKCoordinateRegion) {
        listener?.remove()
        guard r.span.latitudeDelta < 0.02 else { owned = [:]; return }
        let low = Int((r.center.latitude - r.span.latitudeDelta / 2) / Cell.dLat) - 1
        let high = Int((r.center.latitude + r.span.latitudeDelta / 2) / Cell.dLat) + 1
        let minX = Int((r.center.longitude - r.span.longitudeDelta / 2) / Cell.dLng) - 1
        let maxX = Int((r.center.longitude + r.span.longitudeDelta / 2) / Cell.dLng) + 1
        listener = Store.db.collection("cells")
            .whereField("y", isGreaterThanOrEqualTo: low).whereField("y", isLessThanOrEqualTo: high)
            .limit(to: 2000)
            .addSnapshotListener { snap, error in
                if let error { message = error.localizedDescription; return }
                var next: [Cell: String] = [:]
                for d in snap?.documents ?? [] {
                    if let y = d["y"] as? Int, let x = d["x"] as? Int, (minX...maxX).contains(x) { next[Cell(y: y, x: x)] = d["owner"] as? String }
                }
                owned = next
            }
    }

    func toggle() {
        if !tracker.recording { tracker.start(); message = "Registrazione attiva."; return }
        tracker.stop()
        let result = tracker.result()
        if let error = result.error { message = error; return }
        saving = true
        message = "Salvataggio in corso..."
        let distance = tracker.distance, seconds = Date().timeIntervalSince(tracker.started)
        Task {
            do {
                let n = try await Store.conquer(result.cells, uid: uid)
                Store.saveRun(uid: uid, distance: distance, seconds: seconds, cells: n)
                if n > 0 { try await Store.publish(uid: uid, cells: n) }
                message = "Conquistate \(n) celle (circa \(Cell.area(n)) m²)."
            } catch { message = "Salvataggio non riuscito: \(error.localizedDescription)" }
            saving = false
        }
    }
}
