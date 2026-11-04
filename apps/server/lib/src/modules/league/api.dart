import 'package:buno_shared/buno_shared.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../core/http.dart';
import '../../core/module.dart';

/// «دوري الكليات»: faculties ranked by rentals this month. Static mock
/// until rentals feed it.
class LeagueModule implements BunoModule {
  static const _standings = [
    ('هندسة', 412),
    ('حاسبات ومعلومات', 388),
    ('تجارة', 301),
    ('علوم', 254),
    ('آداب', 197),
  ];

  @override
  void mount(Router router, ModuleContext context) {
    router.get(
      ApiPaths.league,
      (Request _) => jsonOk([
        for (final (i, (faculty, rentals)) in _standings.indexed)
          {'rank': i + 1, 'faculty': faculty, 'rentals': rentals},
      ]),
    );
  }
}
