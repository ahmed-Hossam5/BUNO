import ActivityKit
import Foundation

/// The running rental as a Live Activity. Compiled into both the Runner
/// app (which starts it, see BunoLiveActivityChannel) and the BunoWidgets
/// extension (which draws it). All text arrives ready to show, in the app
/// language, so the extension needs no App Group.
@available(iOS 16.1, *)
struct BunoRentalAttributes: ActivityAttributes {
  public struct ContentState: Codable, Hashable {
    /// When the unit was taken; the timer counts from here by itself.
    var startedAt: Date
    var title: String
    var subtitle: String
    var returnLabel: String
    var returnPlace: String
    var cost: String
    var rtl: Bool
  }

  var unitId: String
}
