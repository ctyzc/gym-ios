import SwiftUI
import WidgetKit
import ActivityKit

@main
struct GymWidgetsBundle: WidgetBundle {
    var body: some Widget { WorkoutLiveActivity() }
}

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutAttributes.self) { ctx in
            Text(ctx.state.title)
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) { Text(ctx.state.title) }
            } compactLeading: { Text("G") } compactTrailing: { Text("") } minimal: { Text("G") }
        }
    }
}
