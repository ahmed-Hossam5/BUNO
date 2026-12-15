import ActivityKit
import SwiftUI
import WidgetKit

/// The rental on the lock screen and in the Dynamic Island
/// (N2_Lock_LiveActivity). Started and ended by the app
/// (BunoLiveActivityChannel); the timer counts by itself.
struct BunoLiveActivityWidget: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: BunoRentalAttributes.self) { context in
      LockRentalView(state: context.state)
        .activityBackgroundTint(BunoColor.card)
        .activitySystemActionForegroundColor(BunoColor.text)
        .widgetURL(BunoLink.home)
    } dynamicIsland: { context in
      let state = context.state
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          HStack(spacing: 8) {
            BunoMark(size: 30)
            Text(state.title).font(BunoFont.text(15, .bold)).foregroundStyle(BunoColor.text).lineLimit(1)
          }
          .environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
        }
        DynamicIslandExpandedRegion(.trailing) {
          RentalTimer(start: state.startedAt, size: 26, color: BunoColor.blue)
            .frame(maxWidth: 110)
        }
        DynamicIslandExpandedRegion(.bottom) {
          VStack(alignment: .leading, spacing: 4) {
            Text(state.subtitle).font(BunoFont.text(13)).foregroundStyle(BunoColor.muted).lineLimit(1)
            ReturnLine(state: state)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
        }
      } compactLeading: {
        BunoMark(size: 22)
      } compactTrailing: {
        RentalTimer(start: state.startedAt, size: 15, color: BunoColor.blue)
          .frame(maxWidth: 56)
      } minimal: {
        BunoMark(size: 22)
      }
      .widgetURL(BunoLink.home)
      .keylineTint(BunoColor.blue)
    }
  }
}

/// Lock-screen card: mark, "معاك بونو", where from; the big timer; the
/// nearest return spot and the cost placeholder.
struct LockRentalView: View {
  let state: BunoRentalAttributes.ContentState

  var body: some View {
    VStack(spacing: 14) {
      HStack(alignment: .center, spacing: 12) {
        BunoMark(size: 40)
        VStack(alignment: .leading, spacing: 2) {
          Text(state.title).font(BunoFont.text(17, .bold)).foregroundStyle(BunoColor.text)
          Text(state.subtitle)
            .font(BunoFont.text(13))
            .foregroundStyle(BunoColor.muted)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        Spacer(minLength: 8)
        RentalTimer(start: state.startedAt, size: 38)
          .frame(maxWidth: 140, alignment: .trailing)
      }
      HStack {
        ReturnLine(state: state)
        Spacer(minLength: 8)
        Text(state.cost).font(BunoFont.text(13)).foregroundStyle(BunoColor.muted)
      }
    }
    .padding(18)
    .environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
  }
}

/// "أقرب مكان للإرجاع: التحرير · 3 د" with the place in white.
struct ReturnLine: View {
  let state: BunoRentalAttributes.ContentState

  var body: some View {
    (Text(state.returnLabel + " ").foregroundColor(BunoColor.muted)
      + Text(state.returnPlace).foregroundColor(BunoColor.text))
      .font(BunoFont.text(13, .semibold))
      .lineLimit(1)
      .minimumScaleFactor(0.8)
  }
}
