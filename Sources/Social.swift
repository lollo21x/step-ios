import SwiftUI
import FirebaseAuth
import FirebaseFirestore

struct RankingView: View {
    let uid: String
    @State private var friendsOnly = false
    @State private var players: [Player] = []
    @State private var error = ""
    var body: some View {
        NavigationStack {
            List {
                Picker("Classifica", selection: $friendsOnly) { Text("Globale").tag(false); Text("Amici").tag(true) }.pickerStyle(.segmented)
                if !error.isEmpty { Text(error) }
                ForEach(Array(players.enumerated()), id: \.element.id) { i, p in
                    HStack {
                        Text("\(i + 1)").monospacedDigit().frame(width: 32)
                        Text(p.name).bold(p.id == uid)
                        Spacer()
                        Text("\(p.score) celle").foregroundStyle(Color.step)
                    }
                }
            }
            .navigationTitle("Classifica")
            .task(id: friendsOnly) { await load() }
            .refreshable { await load() }
        }
    }
    func load() async {
        do {
            let users = Store.db.collection("users")
            if friendsOnly {
                let ids = Player(try await Store.user(uid).getDocument()).friends + [uid]
                var all: [Player] = []
                for s in stride(from: 0, to: ids.count, by: 30) {
                    let part = Array(ids[s..<min(s + 30, ids.count)])
                    all += try await users.whereField(FieldPath.documentID(), in: part).getDocuments().documents.map { Player($0) }
                }
                players = all.sorted { $0.score > $1.score }
            } else {
                players = try await users.order(by: "score", descending: true).limit(to: 50).getDocuments().documents.map { Player($0) }
            }
            error = ""
        } catch { self.error = error.localizedDescription }
    }
}

struct SocialView: View {
    let uid: String
    @State private var code = ""
    @State private var status = ""
    @State private var feed: [(id: String, text: String)] = []
    var body: some View {
        NavigationStack {
            List {
                Section("Aggiungi un amico") {
                    TextField("Codice amico", text: $code).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Aggiungi") {
                        Task {
                            do { status = try await Store.addFriend(code: code, uid: uid) ? "Amico aggiunto." : "Codice non trovato."; await load() }
                            catch { status = error.localizedDescription }
                        }
                    }
                    if !status.isEmpty { Text(status) }
                }
                Section("Attività recenti") { ForEach(feed, id: \.id) { Text($0.text) } }
            }
            .navigationTitle("Amici")
            .task { await load() }
            .refreshable { await load() }
        }
    }
    func load() async {
        do {
            let ids = Set(Player(try await Store.user(uid).getDocument()).friends + [uid])
            let snap = try await Store.db.collection("events").order(by: "date", descending: true).limit(to: 100).getDocuments()
            feed = snap.documents.filter { ids.contains($0["uid"] as? String ?? "") }
                .map { ($0.documentID, "\($0["name"] as? String ?? "?") ha conquistato \($0["cells"] as? Int ?? 0) celle") }
        } catch { status = error.localizedDescription }
    }
}

struct ProfileView: View {
    let uid: String
    @State private var player: Player?
    @State private var km = 0.0
    var body: some View {
        NavigationStack {
            List {
                if let p = player {
                    LabeledContent("Nome", value: p.name)
                    LabeledContent("Territorio", value: "\(Cell.area(p.score)) m²")
                    LabeledContent("Codice amico", value: p.code).textSelection(.enabled)
                    LabeledContent("Ultime 100 conquiste", value: String(format: "%.1f km", km))
                } else {
                    Button("Completa il profilo") { Task { try? await Store.createProfile(uid: uid, name: "Giocatore"); await load() } }
                }
                Button("Esci", role: .destructive) { try? Auth.auth().signOut() }
            }
            .navigationTitle("Profilo")
            .task { await load() }
        }
    }
    func load() async {
        if let d = try? await Store.user(uid).getDocument(), d.exists { player = Player(d) }
        let runs = try? await Store.user(uid).collection("runs").order(by: "date", descending: true).limit(to: 100).getDocuments()
        km = (runs?.documents.reduce(0) { $0 + ($1["distance"] as? Double ?? 0) } ?? 0) / 1000
    }
}
