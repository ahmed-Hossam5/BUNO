import ActivityKit
import Flutter
import Foundation

/// `buno/live_activity` channel (lib/data/live_rental.dart): start / end the
/// rental Live Activity.
enum BunoLiveActivityChannel {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "buno/live_activity", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard #available(iOS 16.1, *) else {
        result(false)
        return
      }
      let args = call.arguments as? [String: Any] ?? [:]
      switch call.method {
      case "start":
        BunoLiveActivity.start(args, result: result)
      case "end":
        BunoLiveActivity.endAll { result(true) }
      case "enabled":
        result(ActivityAuthorizationInfo().areActivitiesEnabled)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

@available(iOS 16.1, *)
enum BunoLiveActivity {
  static func start(_ args: [String: Any], result: @escaping FlutterResult) {
    let state = BunoRentalAttributes.ContentState(
      startedAt: Date(timeIntervalSince1970: args["startedAt"] as? Double ?? Date().timeIntervalSince1970),
      title: args["title"] as? String ?? "",
      subtitle: args["subtitle"] as? String ?? "",
      returnLabel: args["returnLabel"] as? String ?? "",
      returnPlace: args["returnPlace"] as? String ?? "",
      cost: args["cost"] as? String ?? "",
      rtl: args["rtl"] as? Bool ?? true
    )
    let attributes = BunoRentalAttributes(unitId: args["unitId"] as? String ?? "")
    // One rental at a time: replace whatever is showing.
    endAll {
      do {
        if #available(iOS 16.2, *) {
          _ = try Activity.request(attributes: attributes, content: ActivityContent(state: state, staleDate: nil))
        } else {
          _ = try Activity.request(attributes: attributes, contentState: state)
        }
        result(true)
      } catch {
        result(FlutterError(code: "live_activity", message: error.localizedDescription, details: nil))
      }
    }
  }

  static func endAll(_ done: @escaping () -> Void) {
    Task {
      for activity in Activity<BunoRentalAttributes>.activities {
        if #available(iOS 16.2, *) {
          await activity.end(nil, dismissalPolicy: .immediate)
        } else {
          await activity.end(dismissalPolicy: .immediate)
        }
      }
      await MainActor.run { done() }
    }
  }
}
