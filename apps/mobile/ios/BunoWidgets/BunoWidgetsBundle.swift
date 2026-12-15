import SwiftUI
import WidgetKit

/// Everything Buno shows outside the app on iOS.
@main
struct BunoWidgetsBundle: WidgetBundle {
  var body: some Widget {
    BunoBatteryWidget()
    BunoRentalWidget()
    BunoNearestWidget()
    BunoLiveActivityWidget()
  }
}
