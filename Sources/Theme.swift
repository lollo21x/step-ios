import SwiftUI

// Colori che seguono il tema chiaro o scuro del telefono
private func adaptive(_ light: (CGFloat, CGFloat, CGFloat), _ dark: (CGFloat, CGFloat, CGFloat)) -> Color {
    Color(uiColor: UIColor { t in
        let c = t.userInterfaceStyle == .dark ? dark : light
        return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
    })
}
extension Color {
    static let ink = Color(red: 0.07, green: 0.10, blue: 0.10) // testo sui riempimenti colorati
    static let canvas = adaptive((0.96, 0.97, 0.96), (0.06, 0.09, 0.09))
    static let surface = adaptive((1, 1, 1), (0.10, 0.14, 0.14))
    static let sand = adaptive((0.52, 0.30, 0.12), (0.93, 0.86, 0.72))
}
extension Font {
    static func run(_ size: CGFloat) -> Font { .system(size: size, weight: .black).width(.expanded).italic() }
}
struct Card: Shape {
    var radius: CGFloat = 28
    func path(in r: CGRect) -> Path { RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: r) }
}
// Curve di livello disegnate sullo sfondo
struct Contours: View {
    var body: some View {
        Canvas { g, size in
            for ring in 1...14 {
                var p = Path()
                for step in 0...72 {
                    let a = Double(step) / 72 * 2 * .pi
                    let radius = Double(ring) * 34 * (1 + 0.13 * sin(a * 3 + Double(ring) * 0.35) + 0.07 * cos(a * 5))
                    let point = CGPoint(x: size.width * 0.85 + cos(a) * radius, y: size.height * 0.12 + sin(a) * radius)
                    if step == 0 { p.move(to: point) } else { p.addLine(to: point) }
                }
                g.stroke(p, with: .color(.step.opacity(0.16)), lineWidth: 1)
            }
        }
        .background(Color.canvas).ignoresSafeArea()
    }
}
extension View {
    @ViewBuilder func glass() -> some View {
        if #available(iOS 26, *) { glassEffect(.regular.tint(Color.surface.opacity(0.65)), in: Card()) }
        else { background(Color.surface.opacity(0.94), in: Card()) }
    }
    func stepScreen() -> some View { scrollContentBackground(.hidden).background(Contours()) }
}
enum Territory {
    static let colors: [Color] = [.step, .pink, .purple, .green, .red]
    static func color(_ i: Int) -> Color { colors.indices.contains(i) ? colors[i] : .step }
}

// Grado in base alle celle possedute
struct Rank {
    let name: String, progress: Double, next: Int?
    init(score: Int) {
        let levels = [(0, "Esploratore"), (50, "Pioniere"), (250, "Colono"), (1000, "Governatore"), (5000, "Sovrano")]
        let i = levels.lastIndex { score >= $0.0 } ?? 0
        name = levels[i].1
        next = i + 1 < levels.count ? levels[i + 1].0 : nil
        progress = next.map { Double(score - levels[i].0) / Double($0 - levels[i].0) } ?? 1
    }
}
struct Hero: View {
    let player: Player
    let color: Color
    var body: some View {
        let rank = Rank(score: player.score)
        VStack(alignment: .leading, spacing: 8) {
            Text(player.name).font(.run(22))
            Text("\(Cell.area(player.score)) m²").font(.run(46)).minimumScaleFactor(0.5).lineLimit(1)
            Text(rank.name).font(.headline)
            ProgressView(value: rank.progress).tint(Color.ink)
            if let next = rank.next { Text("Ancora \(next - player.score) celle per salire di grado").font(.caption) }
        }
        .foregroundStyle(Color.ink).padding(22).frame(maxWidth: .infinity, alignment: .leading)
        .background(color.gradient, in: Card(radius: 34))
    }
}
struct Podium: View {
    let players: [Player]
    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach([1, 0, 2], id: \.self) { i in
                VStack(spacing: 6) {
                    Avatar(player: players[i])
                    Text(players[i].name).font(.caption.bold()).lineLimit(1)
                    VStack {
                        Text("\(i + 1)").font(.run(34))
                        Text("\(players[i].score) celle").font(.caption2.bold())
                    }
                    .frame(maxWidth: .infinity).frame(height: [130, 100, 80][i])
                    .foregroundStyle(Color.ink)
                    .background(Territory.color(players[i].color).gradient, in: Card(radius: 16))
                }
            }
        }
    }
}
