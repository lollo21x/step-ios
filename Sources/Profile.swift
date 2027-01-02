import SwiftUI
import FirebaseAuth
import FirebaseFirestore

struct ProfileView: View {
    let uid: String
    var isMe = true
    @State private var player: Player?
    @State private var runs: [(m: Double, s: Double)] = []
    @AppStorage("territoryColor") private var myColor = 0
    private var colorIndex: Int { isMe ? myColor : player?.color ?? 0 }

    var body: some View {
        let km = runs.reduce(0) { $0 + $1.m } / 1000
        let hours = runs.reduce(0) { $0 + $1.s } / 3600
        let best = (runs.map(\.m).max() ?? 0) / 1000
        let score = Double(player?.score ?? 0)
        let awards: [(String, String, Double, Double)] = [
            ("figure.run", "Prima corsa", Double(runs.count), 1),
            ("flame.fill", "10 corse", Double(runs.count), 10),
            ("medal.fill", "5 km in una corsa", best, 5),
            ("road.lanes", "50 km totali", km, 50),
            ("flag.fill", "100 celle", score, 100),
            ("trophy.fill", "1000 celle", score, 1000)
        ]
        let content = List {
                if let p = player {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(p.name).font(.run(30))
                            Text("\(Cell.area(p.score)) m²").font(.run(44)).minimumScaleFactor(0.5).lineLimit(1)
                                .foregroundStyle(Territory.color(colorIndex).gradient)
                            Text("di territorio conquistato").foregroundStyle(.secondary)
                        }
                    }
                    NavigationLink { TerritoryView(uid: uid, color: Territory.color(colorIndex)) } label: { Label("Territorio in 3D", systemImage: "globe.europe.africa.fill") }
                    Section("Statistiche (ultime 100 corse)") {
                        LabeledContent("Corse", value: "\(runs.count)")
                        LabeledContent("Distanza", value: String(format: "%.1f km", km))
                        LabeledContent("Tempo", value: String(format: "%.1f h", hours))
                        LabeledContent("Corsa più lunga", value: String(format: "%.1f km", best))
                    }
                    Section("Medaglie e trofei") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 18) {
                            ForEach(awards, id: \.1) { icon, title, value, goal in
                                VStack(spacing: 6) {
                                    Image(systemName: icon).font(.title)
                                        .foregroundStyle(value >= goal ? .white : .secondary)
                                        .frame(width: 66, height: 66)
                                        .background(value >= goal ? AnyShapeStyle(Territory.color(colorIndex).gradient) : AnyShapeStyle(.quaternary), in: Circle())
                                    Text(title).font(.caption2.bold()).multilineTextAlignment(.center)
                                    ProgressView(value: min(value / goal, 1))
                                }
                            }
                        }.padding(.vertical, 8)
                    }
                    if isMe { LabeledContent("Codice amico", value: p.code).textSelection(.enabled) }
                } else if isMe {
                    Button("Completa il profilo") { Task { try? await Store.createProfile(uid: uid, name: "Giocatore"); await load() } }
                }
                if isMe { Button("Esci", role: .destructive) { try? Auth.auth().signOut() } }
            }
            .navigationTitle(isMe ? "Profilo" : player?.name ?? "Amico")
            .task { await load() }
            .refreshable { await load() }
        return Group { if isMe { NavigationStack { content } } else { content } }
    }
    func load() async {
        if let d = try? await Store.user(uid).getDocument(), d.exists { player = Player(d) }
        let snap = try? await Store.user(uid).collection("runs").order(by: "date", descending: true).limit(to: 100).getDocuments()
        runs = snap?.documents.map { ($0["distance"] as? Double ?? 0, $0["seconds"] as? Double ?? 0) } ?? []
    }
}
