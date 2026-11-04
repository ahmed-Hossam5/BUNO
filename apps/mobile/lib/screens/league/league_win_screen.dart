import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_league.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_buttons.dart';
import '../../widgets/buno_logo.dart';
import '../../widgets/buno_lottie_icon.dart';
import '../../widgets/buno_text.dart';
import '../../widgets/buno_text_link.dart';
import '../auth/auth_scaffold.dart' show showBunoToast;
import '../../l10n/buno_locale.dart';

/// /league/win (reference 54): last month's winning faculty with the
/// trophy. Share shows a snackbar; the link goes back to /league.
class LeagueWinScreen extends StatelessWidget {
  const LeagueWinScreen({super.key});

  static const _trophy = 120.0;

  /// Back to /league if it is under this screen, else opens it.
  void _openLeague(BuildContext context) {
    final nav = Navigator.of(context);
    var found = false;
    nav.popUntil((r) {
      found = r.settings.name == AppRoutes.league;
      return found || r.isFirst;
    });
    if (!found) nav.pushNamed(AppRoutes.league);
  }

  @override
  Widget build(BuildContext context) {
    const winner = MockLeague.winner;
    return Scaffold(
      backgroundColor: BunoDark.background,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.35),
            radius: 0.9,
            colors: [BunoColors.primary_soft, BunoDark.background],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(alignment: AlignmentDirectional.centerEnd, child: BunoLogo(height: 24)),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, c) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: c.maxHeight),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: Container(
                                width: _trophy,
                                height: _trophy,
                                alignment: Alignment.center,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: BunoColors.primary,
                                  boxShadow: [BoxShadow(color: BunoColors.primary_deep, blurRadius: 40)],
                                ),
                                child: const BunoLottieIcon(
                                  name: 'trophy',
                                  size: 56,
                                  playKey: true,
                                  color: BunoDark.on_primary,
                                ),
                              ),
                            ),
                            const SizedBox(height: BunoSpace.s5),
                            BunoText(
                              tr('بطل دوري ${MockLeague.month}', '${MockLeague.month} league champion'),
                              textAlign: TextAlign.center,
                              style: BunoType.bodySm.copyWith(fontWeight: FontWeight.w700, color: BunoColors.primary),
                            ),
                            const SizedBox(height: BunoSpace.s2),
                            BunoText(winner.name, textAlign: TextAlign.center, style: BunoType.display),
                            const SizedBox(height: BunoSpace.s3),
                            BunoText(
                              tr('${winner.onTimePercent}% رجّعوا في الوقت. أسبوع خصم لكل طلاب الكلية بيبدأ من بكرة.', '${winner.onTimePercent}% returned on time. A discount week for every student in the faculty starts tomorrow.'),
                              textAlign: TextAlign.center,
                              style: BunoType.bodySm.copyWith(
                                fontWeight: FontWeight.w600,
                                color: BunoDark.text_secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                BunoPrimaryButton(
                  label: tr('شير على الستوري', 'Share to your story'),
                  leading: const BunoLottieIcon(name: 'share', color: BunoDark.on_primary),
                  onPressed: () => showBunoToast(context, tr('الصورة جاهزة للستوري', 'The image is ready for your story')),
                ),
                BunoTextLink(tr('شوف الترتيب كامل', 'See the full ranking'), onTap: () => _openLeague(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
