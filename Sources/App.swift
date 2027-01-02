import SwiftUI
import FirebaseCore
import FirebaseAuth

extension Color { static let step = Color(red: 0.82, green: 0.50, blue: 0.29) }

let firebaseReady = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil

@main struct StepApp: App {
    init() { if firebaseReady { FirebaseApp.configure() } }
    var body: some Scene {
        WindowGroup {
            if firebaseReady { RootView().tint(Color.step).preferredColorScheme(.dark) }
            else { ContentUnavailableView("Firebase da collegare", systemImage: "key",
                description: Text("Aggiungi GoogleService-Info.plist in Sources e rigenera il progetto.")) }
        }
    }
}

struct RootView: View {
    @State private var uid = Auth.auth().currentUser?.uid
    @StateObject private var tracker = Tracker()
    var body: some View {
        Group {
            if let uid {
                TabView {
                    MapScreen(uid: uid, tracker: tracker).tabItem { Label("Mappa", systemImage: "map") }
                    RankingView(uid: uid).tabItem { Label("Classifica", systemImage: "trophy") }
                    SocialView(uid: uid).tabItem { Label("Amici", systemImage: "person.2") }
                    ProfileView(uid: uid).tabItem { Label("Profilo", systemImage: "person") }
                }.id(uid)
            } else { LoginView() }
        }
        .onAppear { _ = Auth.auth().addStateDidChangeListener { _, u in uid = u?.uid } }
    }
}

struct LoginView: View {
    @State private var email = ""
    @State private var password = ""
    @State private var name = ""
    @State private var isNew = false
    @State private var error = ""
    var body: some View {
        Form {
            VStack(spacing: 8) {
                Image(systemName: "figure.run.circle.fill").font(.system(size: 88)).foregroundStyle(Color.step.gradient)
                Text("STEP").font(.run(52))
                Text("Muoviti. Chiudi il giro. È tuo.").foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity).listRowBackground(Color.clear)
            Section {
                if isNew { TextField("Nome giocatore", text: $name) }
                TextField("Email", text: $email).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                SecureField("Password", text: $password)
            }
            Button(isNew ? "Crea account" : "Accedi") {
                Task {
                    do {
                        if isNew {
                            let user = try await Auth.auth().createUser(withEmail: email, password: password).user
                            try await Store.createProfile(uid: user.uid, name: name.isEmpty ? "Giocatore" : name)
                        } else { try await Auth.auth().signIn(withEmail: email, password: password) }
                    } catch { self.error = error.localizedDescription }
                }
            }
            Button(isNew ? "Ho già un account" : "Nuovo account") { isNew.toggle() }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
        }
        .stepScreen()
    }
}
