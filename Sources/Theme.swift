import SwiftUI

extension Font {
    static func run(_ size: CGFloat) -> Font { .system(size: size, weight: .black).width(.expanded).italic() }
}
extension View {
    @ViewBuilder func glass() -> some View {
        if #available(iOS 26, *) { glassEffect(.regular, in: .rect(cornerRadius: 30)) }
        else { background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30)) }
    }
}
enum Territory {
    static let colors: [Color] = [.step, .pink, .purple, .green, .red]
    static func color(_ i: Int) -> Color { colors.indices.contains(i) ? colors[i] : .step }
}
