import ActivityKit
import Foundation

extension Tracker {
    func sync() {
        let list = ActivityKit.Activity<RunAttributes>.activities
        if state == .idle {
            for a in list { Task { await a.end(nil, dismissalPolicy: .immediate) } }
            return
        }
        let content = ActivityContent(state: RunAttributes.ContentState(
            meters: distance, area: Cell.area(cells.count), steps: steps, elapsed: elapsed,
            start: Date().addingTimeInterval(-elapsed), paused: state == .paused), staleDate: nil)
        if list.isEmpty {
            _ = try? ActivityKit.Activity<RunAttributes>.request(attributes: RunAttributes(activity: activity.rawValue), content: content)
        } else { for a in list { Task { await a.update(content) } } }
    }
}
