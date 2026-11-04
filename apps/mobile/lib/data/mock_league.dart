import '../l10n/buno_locale.dart';

/// «دوري الكليات» (/league): faculties ranked by the share of rentals
/// returned on time this month. Mock data.
class LeagueFaculty {
  const LeagueFaculty(this._name, this.onTimePercent, {this.mine = false});

  final Tr _name;
  String get name => _name.text;

  /// Rentals returned on time this month, 0..100.
  final int onTimePercent;

  /// The user's faculty (highlighted).
  final bool mine;
}

class MockLeague {
  MockLeague._();

  static String get month => tr('أكتوبر', 'October');
  static const daysLeft = 9;

  /// Already ranked, best first.
  static const faculties = [
    LeagueFaculty(Tr('الهندسة', 'Engineering'), 94),
    LeagueFaculty(Tr('الحاسبات', 'Computer Science'), 91, mine: true),
    LeagueFaculty(Tr('الصيدلة', 'Pharmacy'), 87),
    LeagueFaculty(Tr('الأعمال', 'Business'), 82),
    LeagueFaculty(Tr('الفنون التطبيقية', 'Applied Arts'), 76),
  ];

  static String get prize => tr('أسبوع خصم لكل طلابها', 'A discount week for all its students');
  static String get prizeExtra => tr('وكأس بونو على المحطة بتاعتها', 'and the Buno cup on its station');

  /// Last month's winner, shown on /league/win.
  static const winner = LeagueFaculty(Tr('الحاسبات', 'Computer Science'), 95, mine: true);

  static int get myIndex => faculties.indexWhere((f) => f.mine);

  /// The faculty one place above the user's, or null when the user's leads.
  static LeagueFaculty? get rival => myIndex > 0 ? faculties[myIndex - 1] : null;

  /// Points the user's faculty needs to pass [rival] (0 when leading).
  static int get gapToRival {
    final r = rival;
    return r == null ? 0 : r.onTimePercent - faculties[myIndex].onTimePercent;
  }
}
