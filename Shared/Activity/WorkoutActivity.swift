import Foundation
#if canImport(ActivityKit)
import ActivityKit

struct WorkoutAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String
    }
    var dayName: String
}
#endif
