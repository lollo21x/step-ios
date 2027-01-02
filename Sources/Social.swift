import SwiftUI
import FirebaseAuth
import FirebaseFirestore

struct RankingView: View {
    let uid: String
    @State private var scope = 0
    @State private var players: [Player] = []
    @State private var error = ""
    var body: some View {
        NavigationStack {
            List {
                Picker("Classifica", selection: $scope) { Text("Globale").tag(0); Text("Italia").tag(1); Text("Amici").tag(2) }.pickerStyle(.segmented)
                if !error.isEmpty { Text(error) }
                if players.count >= 3 { Podium(players: Array(players.prefix(3))).listRowBackground(Color.clear).listRowInsets(EdgeInsets()) }
                ForEach(Array(players.enumerated().dropFirst(players.count >= 3 ? 3 : 0)), id: \.element.id) { i, p in
                    HStack {
                        Text("\(i + 1)").monospacedDigit().frame(width: 32)
                        Avatar(player: p)
                        Text(p.name).bold(p.id == uid)
                        Spacer()
                        Text("\(p.score) celle").foregroundStyle(Color.step)
                    }
                }
            }
            .stepScreen()
            .navigationTitle("Classifica")
            .task(id: scope) { await load() }
            .refreshable { await load() }
        }
    }
    func load() async {
        do {
            let users = Store.db.collection("users")
            try? await Store.user(uid).updateData(["country": Locale.current.region?.identifier ?? ""])
            if scope == 2 {
                let ids = Player(try await Store.user(uid).getDocument()).friends + [uid]
                var all: [Player] = []
                for s in stride(from: 0, to: ids.count, by: 30) {
                    let part = Array(ids[s..<min(s + 30, ids.count)])
                    all += try await users.whereField(FieldPath.documentID(), in: part).getDocuments().documents.map { Player($0) }
                }
                players = all.sorted { $0.score > $1.score }
            } else if scope == 1 {
                let italy = try await users.whereField("country", isEqualTo: "IT").limit(to: 500).getDocuments()
                players = italy.documents.map { Player($0) }.sorted { $0.score > $1.score }
            } else {
                players = try await users.order(by: "score", descending: true).limit(to: 50).getDocuments().documents.map { Player($0) }
            }
            error = ""
        } catch { self.error = error.localizedDescription }
    }
}

struct Avatar: View {
    let player: Player
    var body: some View {
        Text(player.name.prefix(1).uppercased()).font(.run(18)).foregroundStyle(.white)
            .frame(width: 42, height: 42).background(Territory.color(player.color).gradient, in: Circle())
    }
}

struct SocialView: View {
    let uid: String
    @State private var code = ""
    @State private var status = ""
    @State private var requests: [(id: String, name: String)] = []
    @State private var friends: [Player] = []
    @State private var feed: [(id: String, text: String)] = []
    var body: some View {
        NavigationStack {
            List {
                Section("Aggiungi un amico") {
                    TextField("Codice amico", text: $code).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Invia richiesta") { run { status = try await Store.request(code: code, uid: uid) } }
                    if !status.isEmpty { Text(status) }
                }
                if !requests.isEmpty {
                    Section("Richieste ricevute") {
                        ForEach(requests, id: \.id) { r in
                            HStack {
                                Text(r.name).bold()
                                Spacer()
                                Button("Rifiuta", role: .destructive) { run { try await Store.answer(from: r.id, uid: uid, accept: false) } }
                                Button("Accetta") { run { try await Store.answer(from: r.id, uid: uid, accept: true) } }.buttonStyle(.borderedProminent)
                            }.buttonStyle(.bordered)
                        }
                    }
                }
                Section("I tuoi amici") {
                    ForEach(friends) { f in
                        NavigationLink { ProfileView(uid: f.id, isMe: false) } label: { HStack { Avatar(player: f); Text(f.name).bold() } }
                    }
                }
                Section("Attività recenti") { ForEach(feed, id: \.id) { Text($0.text) } }
            }
            .stepScreen()
            .navigationTitle("Amici")
            .task { await load() }
            .refreshable { await load() }
        }
    }
    private func run(_ work: @escaping () async throws -> Void) {
        Task {
            do { try await work(); await load() } catch { status = error.localizedDescription }
        }
    }
    func load() async {
        do {
            let me = Player(try await Store.user(uid).getDocument())
            let pending = try await Store.db.collection("requests").whereField("to", isEqualTo: uid).getDocuments()
            requests = pending.documents.map { ($0["from"] as? String ?? "", $0["name"] as? String ?? "Giocatore") }
            var all: [Player] = []
            for id in me.friends { all.append(Player(try await Store.user(id).getDocument())) }
            friends = all
            let ids = Set(me.friends + [uid])
            let snap = try await Store.db.collection("events").order(by: "date", descending: true).limit(to: 100).getDocuments()
            feed = snap.documents.filter { ids.contains($0["uid"] as? String ?? "") }
                .map { ($0.documentID, "\($0["name"] as? String ?? "?") ha conquistato \($0["cells"] as? Int ?? 0) celle") }
        } catch { status = error.localizedDescription }
    }
}
