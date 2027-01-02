import SwiftUI

struct RunPanel: View {
    let uid: String
    @ObservedObject var tracker: Tracker
    let color: Color
    @AppStorage("activity") private var activity = Activity.walk
    @State private var message = "Gira attorno a un'area per conquistarla."
    @State private var confirming = false
    @State private var saving = false

    var body: some View {
        VStack(spacing: 14) {
            if tracker.state == .idle {
                Picker("Attività", selection: $activity) {
                    ForEach(Activity.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.menu)
            }
            Text(String(format: "%.2f km", tracker.distance / 1000)).font(.run(48)).contentTransition(.numericText())
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                HStack {
                    stat(time, "tempo")
                    stat("\(tracker.steps)", "passi")
                    stat("\(area(tracker.cells.count))", "m²")
                }
            }
            Text(tracker.denied ? "Consenti la posizione nelle Impostazioni." : tracker.warning ?? message)
                .font(.footnote).multilineTextAlignment(.center)
            HStack(spacing: 10) {
                switch tracker.state {
                case .idle:
                    button("AVVIA", color) { tracker.start(activity, uid: uid); message = "Registrazione di: \(activity.rawValue.lowercased())." }
                case .active:
                    button("PAUSA", .orange) { tracker.pause() }
                    button("TERMINA", .red) { tracker.pause(); confirming = true }
                case .paused:
                    button("RIPRENDI", color) { tracker.resume() }
                    button(saving ? "SALVO…" : "TERMINA", .red) { confirming = true }
                }
            }
            .disabled(saving || tracker.denied)
        }
        .padding(20).glass().padding()
        .sensoryFeedback(.impact(weight: .heavy), trigger: tracker.state)
        .sensoryFeedback(.success, trigger: tracker.cells.count)
        .task { tracker.restore(uid: uid) }
        .confirmationDialog("Terminare l'attività?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Termina e salva") { save() }
            Button("Scarta", role: .destructive) { tracker.discard() }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("\(tracker.activity.rawValue): \(time), \(String(format: "%.2f", tracker.distance / 1000)) km, \(tracker.steps) passi, \(area(tracker.finalCells().count)) m²")
        }
    }

    private var time: String { Duration.seconds(tracker.elapsed).formatted(.time(pattern: .hourMinuteSecond)) }
    private func area(_ n: Int) -> Int { Cell.area(n) }
    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.run(20)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity)
    }
    private func button(_ title: String, _ tint: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.run(20)).frame(maxWidth: .infinity).padding(.vertical, 18)
                .foregroundStyle(.white).background(tint.gradient, in: Capsule())
        }
    }

    private func save() {
        let cells = tracker.finalCells(), distance = tracker.distance, seconds = tracker.elapsed
        saving = true
        message = "Salvataggio in corso..."
        Task {
            do {
                let n = try await Store.conquer(cells, uid: uid)
                Store.saveRun(uid: uid, distance: distance, seconds: seconds, cells: n)
                if n > 0 { try await Store.publish(uid: uid, cells: n) }
                message = "Attività salvata. Conquistati \(Cell.area(n)) m²."
                tracker.discard()
            } catch { message = "Salvataggio non riuscito, i dati restano sul telefono: \(error.localizedDescription)" }
            saving = false
        }
    }
}
