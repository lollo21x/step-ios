import ActivityKit
import SwiftUI
import WidgetKit

private let orange = Color(red: 0.90, green: 0.55, blue: 0.30)
private let sand = Color(red: 0.93, green: 0.86, blue: 0.72)
private typealias Run = RunAttributes.ContentState

// Larghezze fisse: il timer altrimenti allarga l'isola a tutto schermo
private func clock(_ s: Run, size: CGFloat, width: CGFloat) -> some View {
    Group {
        if s.paused { Text(Duration.seconds(s.elapsed).formatted(.time(pattern: .hourMinuteSecond))) }
        else { Text(timerInterval: s.start...s.start.addingTimeInterval(86_400), countsDown: false) }
    }
    .font(.system(size: size, weight: .bold, design: .rounded)).monospacedDigit()
    .lineLimit(1).minimumScaleFactor(0.6).multilineTextAlignment(.trailing).frame(width: width, alignment: .trailing)
}
private func km(_ s: Run) -> String { String(format: "%.2f", s.meters / 1000) }
private func badge(_ s: Run) -> some View {
    Image(systemName: s.paused ? "pause.fill" : s.area > 0 ? "flag.fill" : "figure.run")
        .font(.caption.bold()).foregroundStyle(.black).frame(width: 22, height: 22).background(orange, in: Circle())
}
private func distance(_ s: Run, size: CGFloat) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 3) {
        Text(km(s)).font(.system(size: size, weight: .black).width(.expanded).italic())
        Text("km").font(.caption.bold()).foregroundStyle(sand)
    }.lineLimit(1).minimumScaleFactor(0.6)
}
private func territory(_ s: Run) -> some View {
    HStack {
        badge(s)
        Text(s.area > 0 ? "\(s.area) m² sono tuoi" : "Chiudi un giro per conquistare").font(.footnote.bold())
        Spacer()
        Text("\(s.steps) passi").font(.footnote).foregroundStyle(sand)
    }
    .padding(8).background(orange.opacity(0.2), in: Capsule())
}

@main struct StepWidgets: WidgetBundle { var body: some Widget { RunWidget() } }

struct RunWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RunAttributes.self) { c in
            VStack(spacing: 10) {
                HStack { distance(c.state, size: 34); Spacer(); clock(c.state, size: 30, width: 130) }
                territory(c.state)
            }
            .padding(16).foregroundStyle(.white)
            .activityBackgroundTint(Color(red: 0.07, green: 0.12, blue: 0.11))
        } dynamicIsland: { c in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { distance(c.state, size: 26).padding(.leading, 6) }
                DynamicIslandExpandedRegion(.trailing) { clock(c.state, size: 24, width: 100).padding(.trailing, 6) }
                DynamicIslandExpandedRegion(.bottom) { territory(c.state) }
            } compactLeading: {
                HStack(spacing: 4) { badge(c.state); Text(km(c.state)).font(.caption.bold()).monospacedDigit() }
            } compactTrailing: {
                clock(c.state, size: 13, width: 52).foregroundStyle(orange)
            } minimal: {
                badge(c.state)
            }
            .keylineTint(orange)
        }
    }
}
