/// «دوري الكليات» (/league): faculties ranked by the share of rentals
/// returned on time this month. Mock data.
class LeagueFaculty {
  const LeagueFaculty(this.name, this.onTimePercent, {this.mine = false});

  final String name;

  /// Rentals returned on time this month, 0..100.
  final int onTimePercent;

  /// The user's faculty (highlighted).
  final bool mine;
}

class MockLeague {
  MockLeague._();

  static const month = 'أكتوبر';
  static const daysLeft = 9;

  /// Already ranked, best first.
  static const faculties = [
    LeagueFaculty('الهندسة', 94),
    LeagueFaculty('الحاسبات', 91, mine: true),
    LeagueFaculty('الصيدلة', 87),
    LeagueFaculty('الأعمال', 82),
    LeagueFaculty('الفنون التطبيقية', 76),
  ];

  static const prize = 'أسبوع خصم لكل طلابها';
  static const prizeExtra = 'وكأس بونو على المحطة بتاعتها';

  /// Last month's winner, shown on /league/win.
  static const winner = LeagueFaculty('الحاسبات', 95, mine: true);

  static int get myIndex => faculties.indexWhere((f) => f.mine);

  /// The faculty one place above the user's, or null when the user's leads.
  static LeagueFaculty? get rival => myIndex > 0 ? faculties[myIndex - 1] : null;

  /// Points the user's faculty needs to pass [rival] (0 when leading).
  static int get gapToRival {
    final r = rival;
    return r == null ? 0 : r.onTimePercent - faculties[myIndex].onTimePercent;
  }
}
