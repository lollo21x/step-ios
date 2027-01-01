import SwiftUI
import MapKit
import FirebaseFirestore

struct MapScreen: View {
    let uid: String
    @ObservedObject var tracker: Tracker
    @State private var camera: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var owned: [Cell: String] = [:]
    @State private var friends: Set<String> = []
    @State private var listener: ListenerRegistration?
    @State private var message = "Chiudi un anello per conquistare l'area."
    @State private var saving = false
    @State private var zoomedOut = false
    @State private var editing = false
    @AppStorage("territoryColor") private var colorIndex = 0
    @AppStorage("territoryOpacity") private var opacity = 0.55
    @AppStorage("territoryBorder") private var border = true
    @AppStorage("territoryOthers") private var showOthers = true

    private var mine: Color { Territory.color(colorIndex) }

    // Solo i lati esterni del mio territorio
    private var edges: [[CLLocationCoordinate2D]] {
        var result: [[CLLocationCoordinate2D]] = []
        for (c, owner) in owned where owner == uid {
            let p = c.corners
            let near = [Cell(y: c.y - 1, x: c.x), Cell(y: c.y, x: c.x + 1), Cell(y: c.y + 1, x: c.x), Cell(y: c.y, x: c.x - 1)]
            for i in 0..<4 where owned[near[i]] != uid { result.append([p[i], p[(i + 1) % 4]]) }
        }
        return result
    }
    private func style(_ owner: String?) -> Color {
        if owner == uid { return mine.opacity(opacity) }
        if let owner, friends.contains(owner) { return Color.cyan.opacity(0.4) }
        return Color.gray.opacity(0.4)
    }

    var body: some View {
        Map(position: $camera) {
            UserAnnotation()
            ForEach(owned.keys.filter { showOthers || owned[$0] == uid }, id: \.self) { c in
                MapPolygon(coordinates: c.corners).foregroundStyle(style(owned[c]))
            }
            if border {
                let lines = edges
                ForEach(lines.indices, id: \.self) { MapPolyline(coordinates: lines[$0]).stroke(mine, lineWidth: 3) }
            }
            if tracker.path.count > 1 { MapPolyline(coordinates: tracker.path).stroke(mine, style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round)) }
        }
        .mapControls { MapUserLocationButton() }
        .onMapCameraChange(frequency: .onEnd) { load($0.region) }
        .task {
            if let d = try? await Store.user(uid).getDocument() { friends = Set(Player(d).friends) }
        }
        .safeAreaInset(edge: .top) { legend }
        .safeAreaInset(edge: .bottom) { panel }
        .sheet(isPresented: $editing) { editor.presentationDetents([.medium]) }
    }

    private var legend: some View {
        let me = owned.values.filter { $0 == uid }.count
        let pals = owned.values.filter { friends.contains($0) }.count
        return HStack(spacing: 14) {
            if zoomedOut { Text("Ingrandisci per vedere i territori") }
            else {
                item(mine, "Tu", me)
                item(.cyan, "Amici", pals)
                item(.gray, "Altri", owned.count - me - pals)
            }
            Button { editing = true } label: { Image(systemName: "paintpalette.fill").font(.title3) }
        }
        .font(.footnote.weight(.semibold)).padding(14).glass().padding(.horizontal)
    }
    // Quota delle celle occupate nella zona visibile
    private func item(_ color: Color, _ name: String, _ n: Int) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 12, height: 12)
            Text("\(name) \(owned.isEmpty ? 0 : n * 100 / owned.count)%")
        }
    }

    private var panel: some View {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(Int(tracker.distance))").font(.run(58)).contentTransition(.numericText())
                Text("m").font(.run(22))
            }
            Text(tracker.denied ? "Consenti la posizione nelle Impostazioni." : message)
                .font(.footnote).multilineTextAlignment(.center)
            Button { toggle() } label: {
                Text(saving ? "SALVO…" : tracker.recording ? "STOP" : "CORRI").font(.run(28))
                    .frame(maxWidth: .infinity).padding(.vertical, 20)
                    .foregroundStyle(.white)
                    .background((tracker.recording ? Color.red : mine).gradient, in: Capsule())
                    .shadow(color: mine.opacity(0.5), radius: 14, y: 6)
            }
            .disabled(saving || tracker.denied)
        }
        .padding(20).glass().padding()
        .sensoryFeedback(.impact(weight: .heavy), trigger: tracker.recording)
    }

    private var editor: some View {
        Form {
            Section("Il tuo colore") {
                HStack {
                    ForEach(Territory.colors.indices, id: \.self) { i in
                        Circle().fill(Territory.colors[i]).frame(width: 40, height: 40)
                            .overlay { if i == colorIndex { Image(systemName: "checkmark").bold().foregroundStyle(.white) } }
                            .frame(maxWidth: .infinity)
                            .onTapGesture { colorIndex = i }
                    }
                }
            }
            Section("Aspetto") {
                Slider(value: $opacity, in: 0.2...0.85) { Text("Intensità") }
                Toggle("Bordo del mio territorio", isOn: $border)
                Toggle("Mostra amici e altri", isOn: $showOthers)
            }
        }
    }

    func load(_ r: MKCoordinateRegion) {
        listener?.remove()
        zoomedOut = r.span.latitudeDelta >= 0.02
        guard !zoomedOut else { owned = [:]; return }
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
