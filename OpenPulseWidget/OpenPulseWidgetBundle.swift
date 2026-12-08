import SwiftUI
import WidgetKit

@main
struct OpenPulseWidgetBundle: WidgetBundle {
    var body: some Widget {
        SessionLiveActivityWidget()
        StartSessionControlWidget()
    }
}
