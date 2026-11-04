import 'mock_rental.dart';

/// Where a station is and when it is open (/station/info, /favorites).
/// Hours are whole hours, 0–24; [fridayOpens] null = closed on Friday.
class StationInfo {
  const StationInfo({
    required this.area,
    required this.landmark,
    required this.opens,
    required this.closes,
    this.fridayOpens,
    this.fridayCloses,
  });

  final String area;

  /// How to spot it once there.
  final String landmark;
  final int opens;
  final int closes;
  final int? fridayOpens;
  final int? fridayCloses;

  bool get allDay => opens == 0 && closes == 24;

  bool isOpenAt(DateTime t) {
    final friday = t.weekday == DateTime.friday;
    final from = friday ? fridayOpens : opens;
    final to = friday ? fridayCloses : closes;
    return from != null && to != null && t.hour >= from && t.hour < to;
  }

  /// e.g. "8 ص – 10 م", or "24 ساعة".
  String get hoursLabel => allDay ? '24 ساعة' : _range(opens, closes);

  /// Friday's hours, or "مقفولة".
  String get fridayLabel =>
      fridayOpens == null ? 'مقفولة' : fridayOpens == 0 && fridayCloses == 24 ? '24 ساعة' : _range(fridayOpens!, fridayCloses!);

  static String _range(int from, int to) => '${_hour(from)} – ${_hour(to)}';

  static String _hour(int h) {
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12 ${h < 12 || h == 24 ? 'ص' : 'م'}';
  }
}

const _info = {
  'st-01': StationInfo(
    area: 'وسط البلد',
    landmark: 'جنب البوابة الرئيسية، قدام الكافتيريا',
    opens: 0,
    closes: 24,
    fridayOpens: 0,
    fridayCloses: 24,
  ),
  'st-02': StationInfo(area: 'الزمالك', landmark: 'في بهو المكتبة، الدور الأرضي', opens: 8, closes: 22, fridayOpens: 12, fridayCloses: 22),
  'st-03': StationInfo(area: 'مدينة نصر', landmark: 'عند مدخل مبنى المحاضرات', opens: 8, closes: 18),
  'st-04': StationInfo(area: 'المعادي', landmark: 'جوه المبنى الإداري، جنب الأمن', opens: 7, closes: 23, fridayOpens: 10, fridayCloses: 23),
};

/// Mock details for [station].
StationInfo stationInfo(Station station) => _info[station.id] ?? _info['st-01']!;
