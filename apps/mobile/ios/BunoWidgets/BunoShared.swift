import SwiftUI
import WidgetKit

/// Colours of the calm Home (lib/theme + HomeCalm).
enum BunoColor {
  static let card = Color(red: 0x11 / 255, green: 0x14 / 255, blue: 0x12 / 255)
  static let ground = Color(red: 0x0A / 255, green: 0x0A / 255, blue: 0x0B / 255)
  static let line = Color(red: 0x1C / 255, green: 0x21 / 255, blue: 0x1E / 255)
  static let green = Color(red: 0x39 / 255, green: 0xFF / 255, blue: 0x88 / 255)
  static let blue = Color(red: 0x7F / 255, green: 0xB9 / 255, blue: 0xFF / 255)
  static let amber = Color(red: 0xFF / 255, green: 0xB0 / 255, blue: 0x20 / 255)
  static let red = Color(red: 0xFF / 255, green: 0x57 / 255, blue: 0x47 / 255)
  static let muted = Color(red: 0x8B / 255, green: 0x91 / 255, blue: 0x8C / 255)
  static let text = Color(red: 0xF2 / 255, green: 0xF4 / 255, blue: 0xF1 / 255)
  static let track = Color.white.opacity(0.10)

  /// Phone battery: green from 50%, amber from 20%, red below.
  static func battery(_ p: Int?) -> Color {
    guard let p else { return muted }
    return p >= 50 ? green : p >= 20 ? amber : red
  }
}

/// Readex Pro for Arabic text, Sora for numbers (bundled in Fonts/).
enum BunoFont {
  static func text(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    let name = switch weight {
    case .bold, .heavy, .black: "ReadexPro-Bold"
    case .semibold, .medium: "ReadexPro-SemiBold"
    default: "ReadexPro-Regular"
    }
    return .custom(name, size: size)
  }

  static func number(_ size: CGFloat, bold: Bool = true) -> Font {
    .custom(bold ? "Sora-Bold" : "Sora-SemiBold", size: size)
  }
}

/// What the app last wrote through home_widget (lib/data/widget_bridge.dart).
/// Without data (first run, or a real iPhone on a free Apple account, where
/// the App Group isn't signed) the N3 reference values show.
struct BunoData {
  static let appGroup = "group.com.buno.buno.buno"

  var rtl = true
  var battery: Int? = 55
  var batteryLabel = "موبايلك"
  var nearestLabel = "أقرب محطة"
  var nearestName = "التحرير"
  var nearestFull = "محطة التحرير"
  var nearestWalk = "3 د"
  var nearestWalkLine = "3 د مشي"
  var nearestReady = "4 جاهزين"
  var returnName = "التحرير"
  var returnWalk = "3 د"
  var returnFree = "3 أماكن فاضية"
  var returnFreeShort = "3 فاضيين"
  var renting = false
  var rentalStart: Date?
  var rentalTitle = "معاك بونو"
  var returnIn = "رجّعه في"
  var scanLabel = "امسح وخد بونو"

  static func load() -> BunoData {
    var d = BunoData()
    guard let s = UserDefaults(suiteName: appGroup), s.object(forKey: "nearestName") != nil else { return d }
    func str(_ k: String, _ fallback: String) -> String { s.string(forKey: k) ?? fallback }
    d.rtl = s.object(forKey: "rtl") as? Bool ?? true
    d.battery = Int(str("battery", ""))
    d.batteryLabel = str("batteryLabel", d.batteryLabel)
    d.nearestLabel = str("nearestLabel", d.nearestLabel)
    d.nearestName = str("nearestName", d.nearestName)
    d.nearestFull = str("nearestFull", d.nearestFull)
    d.nearestWalk = str("nearestWalk", d.nearestWalk)
    d.nearestWalkLine = str("nearestWalkLine", d.nearestWalkLine)
    d.nearestReady = str("nearestReady", d.nearestReady)
    d.returnName = str("returnName", d.returnName)
    d.returnWalk = str("returnWalk", d.returnWalk)
    d.returnFree = str("returnFree", d.returnFree)
    d.returnFreeShort = str("returnFreeShort", d.returnFreeShort)
    d.renting = s.bool(forKey: "renting")
    if let ms = Double(str("rentalStart", "")) { d.rentalStart = Date(timeIntervalSince1970: ms / 1000) }
    d.rentalTitle = str("rentalTitle", d.rentalTitle)
    d.returnIn = str("returnIn", d.returnIn)
    d.scanLabel = str("scanLabel", d.scanLabel)
    return d
  }

  var direction: LayoutDirection { rtl ? .rightToLeft : .leftToRight }
}

/// Widget taps go through home_widget, which only picks up URLs that carry
/// a `homeWidget` query item.
enum BunoLink {
  static let home = URL(string: "buno://home?homeWidget")!
  static let scan = URL(string: "buno://scan?homeWidget")!
}

/// The Buno mark: green ring (three quarters, from the top) and bolt on a
/// dark rounded square, drawn on the logo's 120×120 grid.
struct BunoMark: View {
  var size: CGFloat = 26
  var plate = true

  var body: some View {
    let inner = plate ? size * 0.8 : size
    let s = inner / 120
    let center = CGPoint(x: 60 * s, y: 60 * s)
    ZStack {
      if plate {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(BunoColor.ground)
      }
      ZStack {
        Path { p in
          p.addArc(center: center, radius: 44 * s, startAngle: .degrees(0), endAngle: .degrees(360), clockwise: false)
        }
        .stroke(BunoColor.green.opacity(0.18), lineWidth: 19 * s)
        Path { p in
          p.addArc(center: center, radius: 44 * s, startAngle: .degrees(-90), endAngle: .degrees(180), clockwise: false)
        }
        .stroke(BunoColor.green, style: StrokeStyle(lineWidth: 19 * s, lineCap: .round))
        Path { p in
          let pts: [(CGFloat, CGFloat)] = [(65.6, 32.4), (44.8, 63.6), (58.7, 63.6), (55.2, 87.9), (74.9, 56.7), (61, 56.7)]
          p.move(to: CGPoint(x: pts[0].0 * s, y: pts[0].1 * s))
          for pt in pts.dropFirst() { p.addLine(to: CGPoint(x: pt.0 * s, y: pt.1 * s)) }
          p.closeSubpath()
        }
        .fill(BunoColor.green)
      }
      .frame(width: inner, height: inner)
    }
    .frame(width: size, height: size)
    .environment(\.layoutDirection, .leftToRight)
  }
}

/// Battery ring with the percentage in Sora.
struct BatteryRing: View {
  let percent: Int?
  var size: CGFloat = 84
  var line: CGFloat = 8

  var body: some View {
    let color = BunoColor.battery(percent)
    ZStack {
      Circle().stroke(BunoColor.track, lineWidth: line)
      Circle()
        .trim(from: 0, to: CGFloat(percent ?? 0) / 100)
        .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
        .rotationEffect(.degrees(-90))
      Text(percent.map { "\($0)%" } ?? "--%")
        .font(BunoFont.number(size * 0.24))
        .foregroundStyle(BunoColor.text)
        .minimumScaleFactor(0.6)
        .lineLimit(1)
    }
    .frame(width: size, height: size)
    .environment(\.layoutDirection, .leftToRight)
  }
}

/// The rental timer, counting up from [start] by itself (no app updates).
struct RentalTimer: View {
  let start: Date
  var size: CGFloat
  var color: Color = BunoColor.text

  var body: some View {
    Text(timerInterval: start...Date.distantFuture, countsDown: false)
      .font(BunoFont.number(size))
      .monospacedDigit()
      .foregroundStyle(color)
      .multilineTextAlignment(.trailing)
      .lineLimit(1)
      .minimumScaleFactor(0.5)
      .environment(\.layoutDirection, .leftToRight)
  }
}

extension View {
  /// iOS 17 wants the widget background as a container background.
  @ViewBuilder
  func bunoBackground() -> some View {
    if #available(iOSApplicationExtension 17.0, *) {
      containerBackground(for: .widget) { BunoColor.card }
    } else {
      background(BunoColor.card)
    }
  }
}
