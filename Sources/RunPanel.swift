import SwiftUI

extension Activity {
    var icon: String {
        switch self {
        case .walk: "figure.walk"
        case .run: "figure.run"
        case .hike: "figure.hiking"
        case .trail: "mountain.2.fill"
        }
    }
}

// Gli elementi vicini nello stesso contenitore si fondono e si separano come gocce
struct Liquid<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        if #available(iOS 26, *) { GlassEffectContainer(spacing: 6) { content } } else { content }
    }
}
extension View {
    @ViewBuilder func liquid(_ tint: Color, id: String, in ns: Namespace.ID, shape: some Shape = Capsule()) -> some View {
        if #available(iOS 26, *) { glassEffect(.regular.tint(tint).interactive(), in: shape).glassEffectID(id, in: ns) }
        else { background(tint, in: shape).background(.ultraThinMaterial, in: shape) }
    }
}

struct RunPanel: View {
    let uid: String
    @ObservedObject var tracker: Tracker
    let color: Color
    @AppStorage("activity") private var activity = Activity.walk
    @Environment(\.accessibilityReduceMotion) private var still
    @Namespace private var glassSpace
    @State private var message = ""
    @State private var confirming = false
    @State private var saving = false
    @State private var compact = false
    @State private var countdown: Int?
    @State private var gained: Int?
    @State private var lastCells = 0

    var body: some View {
        VStack(spacing: 14) {
            if let gained { banner(gained).transition(.scale.combined(with: .opacity)) }
            if !note.isEmpty {
                Text(note).font(.footnote.bold()).multilineTextAlignment(.center)
                    .padding(.horizontal, 16).padding(.vertical, 8).glass()
            }
            Liquid {
                VStack(spacing: 14) {
                    if tracker.state == .idle { chips } else { hud }
                    controls
                }
            }
        }
        .padding(.horizontal).padding(.bottom, 10)
        .animation(.spring(duration: 0.5, bounce: 0.3), value: tracker.state)
        .animation(.spring(duration: 0.4, bounce: 0.25), value: activity)
        .animation(.spring, value: compact)
        .animation(.spring, value: gained)
        .sensoryFeedback(.impact(weight: .heavy), trigger: tracker.state)
        .sensoryFeedback(.impact, trigger: countdown)
        .sensoryFeedback(.success, trigger: gained) { _, new in new != nil }
        .onChange(of: tracker.cells.count) { _, n in
            if n > lastCells && tracker.state == .active { celebrate(n - lastCells) }
            lastCells = n
        }
        .task { tracker.restore(uid: uid); lastCells = tracker.cells.count }
        .confirmationDialog("Terminare l'attività?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Termina e salva") { save() }
            Button("Scarta", role: .destructive) { tracker.discard() }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("\(tracker.activity.rawValue): \(time), \(km) km, \(tracker.steps) passi, \(Cell.area(tracker.finalCells().count)) m²")
        }
    }

    private var note: String { tracker.denied ? "Consenti la posizione nelle Impostazioni." : tracker.warning ?? message }
    private var time: String { Duration.seconds(tracker.elapsed).formatted(.time(pattern: .hourMinuteSecond)) }
    private var km: String { String(format: "%.2f", tracker.distance / 1000) }
    // Metri in linea d'aria dall'inizio del tratto corrente
    private var gap: Int? {
        guard let s = tracker.segments.last, let a = s.first, let b = s.last, s.count > 1 else { return nil }
        return Int(a.meters(to: b))
    }

    private var chips: some View {
        HStack(spacing: 10) {
            ForEach(Activity.allCases) { a in
                Button { activity = a } label: {
                    HStack(spacing: 6) {
                        Image(systemName: a.icon).font(.title3).symbolEffect(.bounce, value: activity == a)
                        if activity == a { Text(a.rawValue).font(.subheadline.bold()).lineLimit(1).fixedSize() }
                    }
                    .frame(minWidth: 30, minHeight: 30).padding(12)
                    .foregroundStyle(activity == a ? Color.ink : .primary)
                    .liquid(activity == a ? color : .surface.opacity(0.7), id: a.rawValue, in: glassSpace)
                }
            }
        }
    }

    private var hud: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Image(systemName: tracker.activity.icon).symbolEffect(.pulse, isActive: tracker.state == .active && !still)
                    Text(km).font(.run(compact ? 30 : 64)).contentTransition(.numericText())
                    Text("km").font(.run(16)).foregroundStyle(Color.sand)
                    Spacer()
                    Image(systemName: compact ? "chevron.up" : "chevron.down").font(.headline)
                }
                if !compact {
                    HStack {
                        tile("timer", time, "tempo")
                        tile("shoeprints.fill", "\(tracker.steps)", "passi")
                        tile("flag.fill", "\(Cell.area(tracker.cells.count))", "m²")
                    }
                    if let gap {
                        Label("Inizio del giro a \(gap) m", systemImage: "arrow.triangle.capsulepath")
                            .font(.caption.bold()).foregroundStyle(Color.sand)
                    }
                }
            }
        }
        .padding(18).foregroundStyle(.primary)
        .liquid(.surface.opacity(0.75), id: "hud", in: glassSpace, shape: Card(radius: 30))
        .onTapGesture { compact.toggle() }
    }

    private var controls: some View {
        HStack(spacing: 26) {
            switch tracker.state {
            case .idle:
                orb(countdown.map(String.init) ?? "VIA", size: 112, tint: color, id: "main") { begin() }
                    .background { if !still { pulse } }
            case .active:
                orb("pause.fill", size: 82, tint: color, id: "main", symbol: true) { tracker.pause() }
                orb("stop.fill", size: 66, tint: .red, id: "stop", symbol: true) { tracker.pause(); confirming = true }
            case .paused:
                orb("play.fill", size: 82, tint: color, id: "main", symbol: true) { message = ""; tracker.resume() }
                orb("stop.fill", size: 66, tint: .red, id: "stop", symbol: true) { confirming = true }
            }
        }
        .disabled(saving || tracker.denied || countdown != nil)
    }

    private var pulse: some View {
        Circle().stroke(color, lineWidth: 3)
            .phaseAnimator([false, true]) { ring, out in
                ring.scaleEffect(out ? 1.45 : 1).opacity(out ? 0 : 0.9)
            } animation: { out in out ? .easeOut(duration: 1.6) : .linear(duration: 0.01) }
    }

    private func orb(_ label: String, size: CGFloat, tint: Color, id: String, symbol: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if symbol { Image(systemName: label).font(.system(size: size * 0.36, weight: .black)) }
                else { Text(label).font(.run(size * 0.28)).contentTransition(.numericText()) }
            }
            .foregroundStyle(Color.ink).frame(width: size, height: size)
            .liquid(tint, id: id, in: glassSpace, shape: Circle())
        }
    }
    private func tile(_ icon: String, _ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon).foregroundStyle(color)
            Text(value).font(.run(18)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
            Text(label).font(.caption2)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 10)
        .background(Color.primary.opacity(0.07), in: Card(radius: 12))
    }
    private func banner(_ cells: Int) -> some View {
        Label("Territorio preso: +\(Cell.area(cells)) m²", systemImage: "flag.checkered")
            .font(.run(18)).foregroundStyle(Color.ink).padding(18)
            .background(color.gradient, in: Card())
            .shadow(color: color, radius: 20)
    }

    private func celebrate(_ n: Int) {
        gained = n
        Task { try? await Task.sleep(for: .seconds(4)); gained = nil }
    }
    private func begin() {
        message = ""; compact = false
        Task {
            for n in [3, 2, 1] {
                countdown = n
                try? await Task.sleep(for: .seconds(1))
            }
            countdown = nil
            tracker.start(activity, uid: uid)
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
                tracker.discard()
                message = "Attività salvata. Conquistati \(Cell.area(n)) m²."
            } catch { message = "Salvataggio non riuscito, i dati restano sul telefono: \(error.localizedDescription)" }
            saving = false
        }
    }
}
