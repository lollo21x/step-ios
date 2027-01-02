import SwiftUI
import MapKit
import FirebaseFirestore

struct MapScreen: View {
    let uid: String
    @ObservedObject var tracker: Tracker
    @State private var camera: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var region: MKCoordinateRegion?
    @State private var owned: [Cell: String] = [:]
    @State private var friends: [String: Player] = [:]
    @State private var listener: ListenerRegistration?
    @State private var me: ListenerRegistration?
    @State private var editing = false
    @State private var mode = 0
    @AppStorage("territoryColor") private var colorIndex = 0
    @AppStorage("territoryPattern") private var pattern = ""
    @AppStorage("territoryOpacity") private var opacity = 0.55
    @AppStorage("showFriends") private var showFriends = true
    @AppStorage("territoryOthers") private var showOthers = true

    private var mine: Color { Territory.color(colorIndex) }
    private var visible: [Cell] {
        owned.keys.filter { let o = owned[$0]!; return o == uid || (friends[o] != nil ? showFriends : showOthers) }
    }
    private func color(_ o: String) -> Color {
        o == uid ? mine : friends[o].map { Territory.color($0.color) } ?? .gray
    }
    private func icon(_ o: String) -> String { o == uid ? pattern : friends[o]?.pattern ?? "" }

    @MapContentBuilder private var territories: some MapContent {
        ForEach(visible, id: \.self) { c in
            MapPolygon(coordinates: c.corners).foregroundStyle(color(owned[c]!).opacity(opacity))
        }
        // Motivo a icone: una cella sì e una no, al massimo 150
        ForEach(Array(visible.filter { ($0.x + $0.y) % 2 == 0 && !icon(owned[$0]!).isEmpty }.prefix(150)), id: \.self) { c in
            Annotation("", coordinate: CLLocationCoordinate2D(latitude: (Double(c.y) + 0.5) * Cell.dLat, longitude: (Double(c.x) + 0.5) * Cell.dLng)) {
                Image(systemName: icon(owned[c]!)).font(.caption2).foregroundStyle(.white)
            }.annotationTitles(.hidden)
        }
    }
    @MapContentBuilder private var route: some MapContent {
        ForEach(Array(tracker.cells), id: \.self) { MapPolygon(coordinates: $0.corners).foregroundStyle(mine.opacity(0.35)) }
        ForEach(tracker.segments.indices, id: \.self) { MapPolyline(coordinates: tracker.segments[$0].map(\.coordinate)).stroke(mine.opacity(0.3), style: StrokeStyle(lineWidth: 18, lineCap: .round, lineJoin: .round)) }
        ForEach(tracker.segments.indices, id: \.self) { MapPolyline(coordinates: tracker.segments[$0].map(\.coordinate)).stroke(mine, style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round)) }
    }

    var body: some View {
        Map(position: $camera) {
            UserAnnotation()
            territories
            route
        }
        .mapStyle(mode == 2 ? .hybrid(elevation: .realistic) : .standard(elevation: .realistic))
        .mapControls { MapUserLocationButton(); MapCompass() }
        .onMapCameraChange(frequency: .onEnd) { region = $0.region; load($0.region) }
        .task {
            me?.remove()
            me = Store.user(uid).addSnapshotListener { d, _ in
                guard let d else { return }
                let ids = Player(d).friends
                Task {
                    var next: [String: Player] = [:]
                    for id in ids { if let f = try? await Store.user(id).getDocument() { next[id] = Player(f) } }
                    friends = next
                }
            }
            Store.saveStyle(uid: uid, color: colorIndex, pattern: pattern)
        }
        .overlay(alignment: .topLeading) {
            VStack(spacing: 12) {
                mapButton("paintpalette.fill", "Stile della mappa") { editing = true }
                mapButton(["square.stack.3d.up", "view.3d", "globe.europe.africa.fill"][mode], "Cambia vista") { nextView() }
            }.padding()
        }
        .safeAreaInset(edge: .bottom) { RunPanel(uid: uid, tracker: tracker, color: mine) }
        .sheet(isPresented: $editing) { editor.presentationDetents([.medium, .large]) }
        .onChange(of: showOthers) { _, on in if on { showFriends = true } }
        .onChange(of: showFriends) { _, on in if !on { showOthers = false } }
        .onChange(of: colorIndex) { Store.saveStyle(uid: uid, color: colorIndex, pattern: pattern) }
        .onChange(of: pattern) { Store.saveStyle(uid: uid, color: colorIndex, pattern: pattern) }
    }

    private func mapButton(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.title3.bold()).foregroundStyle(Color.sand)
                .contentTransition(.symbolEffect(.replace)).frame(width: 50, height: 50).glass()
        }.accessibilityLabel(label)
    }

    private func nextView() {
        mode = (mode + 1) % 3
        guard let center = region?.center else { return }
        withAnimation(.easeInOut(duration: 1)) {
            camera = .camera(MapCamera(centerCoordinate: center, distance: 900, pitch: mode == 0 ? 0 : 60))
        }
    }

    private var editor: some View {
        Form {
            Section("Il tuo colore") {
                HStack {
                    ForEach(Territory.colors.indices, id: \.self) { i in
                        Circle().fill(Territory.colors[i].gradient).frame(width: 40, height: 40)
                            .overlay { if i == colorIndex { Image(systemName: "checkmark").bold().foregroundStyle(.white) } }
                            .frame(maxWidth: .infinity).onTapGesture { colorIndex = i }
                    }
                }
            }
            Picker("Motivo", selection: $pattern) {
                Text("Tinta unita").tag("")
                ForEach(["star.fill", "heart.fill", "flame.fill", "bolt.fill", "leaf.fill", "pawprint.fill", "crown.fill"], id: \.self) { Image(systemName: $0).tag($0) }
            }.pickerStyle(.navigationLink)
            Section("Mappa") {
                Slider(value: $opacity, in: 0.2...0.85)
                Toggle("Mostra amici", isOn: $showFriends)
                Toggle("Mostra anche gli altri", isOn: $showOthers)
            }
        }.wrappedInStack()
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
            .addSnapshotListener { snap, _ in
                var next: [Cell: String] = [:]
                for d in snap?.documents ?? [] {
                    if let y = d["y"] as? Int, let x = d["x"] as? Int, (minX...maxX).contains(x) { next[Cell(y: y, x: x)] = d["owner"] as? String }
                }
                owned = next
            }
    }
}

extension View { func wrappedInStack() -> some View { NavigationStack { self } } }

// Tutto il mio territorio in 3D, con rotazione
struct TerritoryView: View {
    let uid: String
    let color: Color
    @State private var cells: [Cell] = []
    @State private var heading = 0.0
    @State private var camera: MapCameraPosition = .automatic
    var body: some View {
        Map(position: $camera) {
            ForEach(cells, id: \.self) { MapPolygon(coordinates: $0.corners).foregroundStyle(color.opacity(0.7)) }
        }
        .mapStyle(.hybrid(elevation: .realistic))
        .safeAreaInset(edge: .bottom) { Slider(value: $heading, in: 0...360).padding(20).glass().padding() }
        .overlay { if cells.isEmpty { Text("Nessun territorio ancora").padding().glass() } }
        .onChange(of: heading) { look() }
        .task {
            let snap = try? await Store.db.collection("cells").whereField("owner", isEqualTo: uid).limit(to: 1500).getDocuments()
            cells = snap?.documents.compactMap { d in
                guard let y = d["y"] as? Int, let x = d["x"] as? Int else { return nil }
                return Cell(y: y, x: x)
            } ?? []
            look()
        }
    }
    // Centra sulla cella mediana, così zone lontane non svuotano la vista
    private func look() {
        guard !cells.isEmpty else { return }
        let c = cells.sorted { ($0.y, $0.x) < ($1.y, $1.x) }[cells.count / 2]
        camera = .camera(MapCamera(centerCoordinate: c.corners[0], distance: 1200, heading: heading, pitch: 60))
    }
}
