import SwiftUI
import WidgetKit

// Home-screen widgets (N3_Home_Widgets) and lock-screen widgets (N2, under
// the clock). Data: BunoData (home_widget, App Group).

struct BunoEntry: TimelineEntry {
  let date: Date
  let data: BunoData
}

struct BunoProvider: TimelineProvider {
  func placeholder(in context: Context) -> BunoEntry { BunoEntry(date: Date(), data: BunoData()) }

  func getSnapshot(in context: Context, completion: @escaping (BunoEntry) -> Void) {
    completion(BunoEntry(date: Date(), data: context.isPreview ? BunoData() : BunoData.load()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<BunoEntry>) -> Void) {
    // The app reloads the widgets whenever its data changes; this is a
    // fallback refresh. The rental timer counts by itself.
    let entry = BunoEntry(date: Date(), data: BunoData.load())
    completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(15 * 60))))
  }
}

// MARK: Battery — small home widget + circular lock-screen widget

struct BunoBatteryWidget: Widget {
  let kind = "BunoBatteryWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: BunoProvider()) { entry in
      BatteryWidgetView(data: entry.data)
    }
    .configurationDisplayName("Battery")
    .description("Your phone's charge and the nearest station.")
    .supportedFamilies([.systemSmall, .accessoryCircular])
  }
}

struct BatteryWidgetView: View {
  let data: BunoData
  @Environment(\.widgetFamily) var family

  var body: some View {
    switch family {
    case .accessoryCircular:
      Gauge(value: Double(data.battery ?? 0), in: 0...100) {
        Text("")
      } currentValueLabel: {
        Text(data.battery.map { "\($0)%" } ?? "--")
          .font(BunoFont.number(14))
      }
      .gaugeStyle(.accessoryCircularCapacity)
      .tint(BunoColor.battery(data.battery))
      .widgetURL(BunoLink.home)
      .bunoBackground()
    default:
      VStack(spacing: 6) {
        HStack {
          Text(data.batteryLabel).font(BunoFont.text(14, .semibold)).foregroundStyle(BunoColor.muted)
          Spacer()
          BunoMark(size: 22)
        }
        Spacer(minLength: 0)
        BatteryRing(percent: data.battery, size: 76, line: 8)
        Spacer(minLength: 0)
        Text("\(data.nearestName) · \(data.nearestWalk)")
          .font(BunoFont.text(13))
          .foregroundStyle(BunoColor.muted)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }
      .environment(\.layoutDirection, data.direction)
      .widgetURL(BunoLink.home)
      .bunoBackground()
    }
  }
}

// MARK: Rental — small home widget (timer while renting, else nearest)

struct BunoRentalWidget: Widget {
  let kind = "BunoRentalWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: BunoProvider()) { entry in
      RentalWidgetView(data: entry.data)
    }
    .configurationDisplayName("Rental")
    .description("The Buno you have, with its timer.")
    .supportedFamilies([.systemSmall])
  }
}

struct RentalWidgetView: View {
  let data: BunoData

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text(data.renting ? data.rentalTitle : data.nearestLabel)
          .font(BunoFont.text(14, .semibold))
          .foregroundStyle(data.renting ? BunoColor.blue : BunoColor.muted)
        Spacer()
        BunoMark(size: 22)
      }
      Spacer(minLength: 0)
      if data.renting, let start = data.rentalStart {
        RentalTimer(start: start, size: 38)
          .frame(maxWidth: .infinity, alignment: .trailing)
        Spacer(minLength: 0)
        Text(data.returnIn).font(BunoFont.text(13)).foregroundStyle(BunoColor.muted)
        (Text(data.returnName + " · ").foregroundColor(BunoColor.text)
          + Text(data.returnFreeShort).foregroundColor(BunoColor.blue))
          .font(BunoFont.text(14, .semibold))
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      } else {
        Text(data.nearestName)
          .font(BunoFont.text(24, .bold))
          .foregroundStyle(BunoColor.text)
          .lineLimit(1)
          .minimumScaleFactor(0.6)
        Spacer(minLength: 0)
        Text(data.nearestReady).font(BunoFont.text(14, .semibold)).foregroundStyle(BunoColor.green)
        Text(data.nearestWalkLine).font(BunoFont.text(13)).foregroundStyle(BunoColor.muted)
      }
    }
    .environment(\.layoutDirection, data.direction)
    .widgetURL(BunoLink.home)
    .bunoBackground()
  }
}

// MARK: Nearest station — medium home widget + rectangular lock-screen widget

struct BunoNearestWidget: Widget {
  let kind = "BunoNearestWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: BunoProvider()) { entry in
      NearestWidgetView(data: entry.data)
    }
    .configurationDisplayName("Nearest station")
    .description("The nearest station with a Buno ready, and scan.")
    .supportedFamilies([.systemMedium, .accessoryRectangular])
  }
}

struct NearestWidgetView: View {
  let data: BunoData
  @Environment(\.widgetFamily) var family

  var body: some View {
    switch family {
    case .accessoryRectangular:
      VStack(alignment: .leading, spacing: 0) {
        Text(data.nearestLabel).font(BunoFont.text(12)).foregroundStyle(.secondary)
        Text("\(data.renting ? data.returnName : data.nearestName) · \(data.renting ? data.returnWalk : data.nearestWalk)")
          .font(BunoFont.text(15, .bold))
          .lineLimit(1)
        Text(data.renting ? data.returnFree : data.nearestReady)
          .font(BunoFont.text(13, .semibold))
          .foregroundStyle(data.renting ? BunoColor.blue : BunoColor.green)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .environment(\.layoutDirection, data.direction)
      .widgetURL(BunoLink.home)
      .bunoBackground()
    default:
      VStack(spacing: 12) {
        HStack(alignment: .center) {
          VStack(alignment: .leading, spacing: 2) {
            Text(data.nearestLabel).font(BunoFont.text(13)).foregroundStyle(BunoColor.muted)
            Text(data.nearestFull)
              .font(BunoFont.text(22, .bold))
              .foregroundStyle(BunoColor.text)
              .lineLimit(1)
              .minimumScaleFactor(0.7)
            (Text(data.nearestWalkLine + " · ").foregroundColor(BunoColor.muted)
              + Text(data.nearestReady).foregroundColor(BunoColor.green))
              .font(BunoFont.text(14))
              .lineLimit(1)
          }
          Spacer(minLength: 8)
          BatteryRing(percent: data.battery, size: 58, line: 6)
        }
        Link(destination: BunoLink.scan) {
          Text(data.scanLabel)
            .font(BunoFont.text(16, .bold))
            .foregroundStyle(BunoColor.ground)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(Capsule().fill(BunoColor.green))
        }
      }
      .environment(\.layoutDirection, data.direction)
      .widgetURL(BunoLink.home)
      .bunoBackground()
    }
  }
}
