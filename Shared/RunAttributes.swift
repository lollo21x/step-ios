import ActivityKit
import Foundation

struct RunAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var meters: Double, area: Int, steps: Int, elapsed: Double, start: Date, paused: Bool
    }
    var activity: String
}
