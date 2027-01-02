import ActivityKit
import SwiftUI
import WidgetKit

private let tint = Color(red: 0.82, green: 0.50, blue: 0.29)
private typealias State_ = RunAttributes.ContentState

private func clock(_ s: State_) -> Text {
    s.paused ? Text(Duration.seconds(s.elapsed).formatted(.time(pattern: .hourMinuteSecond)))
             : Text(timerInterval: s.start...Date.distantFuture, countsDown: false)
}
private func km(_ s: State_) -> String { String(format: "%.2f km", s.meters / 1000) }
private func territory(_ s: State_) -> some View {
    Label(s.area > 0 ? "\(s.area) m² conquistati" : "Chiudi un giro per conquistare", systemImage: s.area > 0 ? "flag.fill" : "arrow.triangle.capsulepath")
        .font(.footnote.bold()).foregroundStyle(tint)
}

@main struct StepWidgets: WidgetBundle { var body: some Widget { RunWidget() } }

struct RunWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RunAttributes.self) { c in
            VStack(alignment: .leading, spacing: 10) {
                Label(c.state.paused ? "\(c.attributes.activity) in pausa" : c.attributes.activity, systemImage: "figure.walk").font(.caption.bold())
                HStack {
                    clock(c.state).monospacedDigit()
                    Spacer()
                    Text(km(c.state))
                }.font(.system(size: 30, weight: .black).italic())
                HStack { territory(c.state); Spacer(); Text("\(c.state.steps) passi").font(.footnote) }
            }
            .padding().foregroundStyle(.white).activityBackgroundTint(.black.opacity(0.85))
        } dynamicIsland: { c in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Text(km(c.state)).font(.title2.bold()) }
                DynamicIslandExpandedRegion(.trailing) { clock(c.state).font(.title2.bold()).monospacedDigit().multilineTextAlignment(.trailing) }
                DynamicIslandExpandedRegion(.bottom) { territory(c.state) }
            } compactLeading: {
                Image(systemName: c.state.paused ? "pause.fill" : "figure.walk").foregroundStyle(tint)
            } compactTrailing: {
                Text(km(c.state)).font(.caption.bold())
            } minimal: {
                Image(systemName: c.state.area > 0 ? "flag.fill" : "figure.walk").foregroundStyle(tint)
            }
            .keylineTint(tint)
        }
    }
}
