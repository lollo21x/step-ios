import SwiftUI

// Identità "rilievo del terreno": verde notte, arancio, sabbia, angoli tagliati come lotti
extension Color {
    static let ink = Color(red: 0.07, green: 0.12, blue: 0.11)
    static let sand = Color(red: 0.93, green: 0.86, blue: 0.72)
}
extension Font {
    static func run(_ size: CGFloat) -> Font { .system(size: size, weight: .black).width(.expanded).italic() }
}
struct Plot: Shape {
    var cut: CGFloat = 22
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.addLines([
            CGPoint(x: r.minX + cut, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
            CGPoint(x: r.maxX, y: r.maxY - cut), CGPoint(x: r.maxX - cut, y: r.maxY),
            CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX, y: r.minY + cut)
        ])
        p.closeSubpath()
        return p
    }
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
                g.stroke(p, with: .color(.sand.opacity(0.09)), lineWidth: 1)
            }
        }
        .background(Color.ink).ignoresSafeArea()
    }
}
extension View {
    @ViewBuilder func glass() -> some View {
        if #available(iOS 26, *) { glassEffect(.regular.tint(Color.ink.opacity(0.7)), in: Plot()) }
        else { background(Color.ink.opacity(0.92), in: Plot()) }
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
        .background(color.gradient, in: Plot(cut: 34))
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
                    .background(Territory.color(players[i].color).gradient, in: Plot(cut: 16))
                }
            }
        }
    }
}
