import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_league.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_buttons.dart';
import '../../widgets/buno_charge_bar.dart';
import '../../widgets/buno_lottie_icon.dart';
import '../../widgets/buno_status_pill.dart';
import '../../widgets/buno_text.dart';
import '../../widgets/buno_text_link.dart';
import '../../widgets/buno_title_bar.dart';
import '../auth/auth_scaffold.dart' show showBunoToast;
import '../../l10n/buno_locale.dart';

/// «دوري الكليات» (reference 53), from /profile: faculties ranked by
/// on-time returns, the user's highlighted, the prize and the gap to the
/// next place. Share shows a snackbar; the link opens /league/win.
class LeagueScreen extends StatelessWidget {
  const LeagueScreen({super.key});

  static const _gutter = 22.0;

  @override
  Widget build(BuildContext context) {
    final secondary = BunoType.bodySm.copyWith(fontWeight: FontWeight.w600, color: BunoDark.text_secondary);
    final rival = MockLeague.rival;
    return Scaffold(
      backgroundColor: BunoDark.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(_gutter, 18, _gutter, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BunoTitleBar(tr('دوري الكليات', 'Faculty league')),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: BunoSpace.s4),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: BunoText(
                            tr('نسبة اللي رجّعوا في الوقت · فاضل ${MockLeague.daysLeft} أيام', 'Share returned on time · ${MockLeague.daysLeft} days left'),
                            style: secondary,
                          ),
                        ),
                        const SizedBox(width: BunoSpace.s2),
                        BunoStatusPill(MockLeague.month),
                      ],
                    ),
                    const SizedBox(height: BunoSpace.s4),
                    for (final (i, f) in MockLeague.faculties.indexed) _FacultyRow(rank: i + 1, faculty: f),
                    const SizedBox(height: BunoSpace.s4),
                    const _PrizeCard(),
                    const SizedBox(height: BunoSpace.s4),
                    BunoText(
                      rival == null
                          ? tr('كليتك في الأول. خلّي كل رجوع في الوقت.', 'Your faculty is first. Keep every return on time.')
                          : tr('كليتك محتاجة ${MockLeague.gapToRival}% عشان تعدّي ${rival.name}. كل رجوع في الوقت بيفرق.', 'Your faculty needs ${MockLeague.gapToRival}% to pass ${rival.name}. Every on-time return counts.'),
                      style: secondary,
                      numberStyle: const TextStyle(color: BunoColors.primary),
                    ),
                    BunoTextLink(
                      tr('بطل الشهر اللي فات', "Last month's champion"),
                      onTap: () => Navigator.of(context).pushNamed(AppRoutes.leagueWin),
                    ),
                  ],
                ),
              ),
              BunoPrimaryButton(
                label: tr('شير الترتيب لدفعتك', 'Share the ranking with your class'),
                onPressed: () => showBunoToast(context, tr('اتنسخ لينك الترتيب، ابعته لدفعتك', 'Ranking link copied, send it to your class')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rank, name, on-time % and a bar; the user's faculty sits in a green card.
class _FacultyRow extends StatelessWidget {
  const _FacultyRow({required this.rank, required this.faculty});

  final int rank;
  final LeagueFaculty faculty;

  @override
  Widget build(BuildContext context) {
    final mine = faculty.mine;
    final lit = mine || rank == 1;
    final name = mine ? tr('${faculty.name} · كليتك', '${faculty.name} · your faculty') : faculty.name;
    return Semantics(
      label: tr('المركز $rank، $name، ${faculty.onTimePercent}%', 'Rank $rank, $name, ${faculty.onTimePercent}%'),
      excludeSemantics: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: BunoSpace.s2),
        padding: const EdgeInsets.symmetric(horizontal: BunoSpace.s3, vertical: BunoSpace.s3),
        decoration: mine
            ? BoxDecoration(
                color: BunoColors.primary_soft,
                borderRadius: BorderRadius.circular(BunoRadius.md),
                border: Border.all(color: BunoColors.primary_deep),
              )
            : null,
        child: Row(
          children: [
            SizedBox(
              width: BunoSpace.s6,
              child: BunoText(
                '$rank',
                style: BunoType.title.copyWith(
                  fontWeight: FontWeight.w700,
                  color: rank == 1 ? BunoColors.primary : BunoDark.text_secondary,
                ),
              ),
            ),
            const SizedBox(width: BunoSpace.s2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: BunoText(
                          name,
                          maxLines: 1,
                          style: BunoType.body.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      BunoText(
                        '${faculty.onTimePercent}%',
                        style: BunoType.bodySm.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: BunoSpace.s2),
                  LayoutBuilder(
                    builder: (context, c) => BunoChargeBar(
                      value: faculty.onTimePercent / 100,
                      width: c.maxWidth,
                      color: lit ? BunoColors.primary : BunoDark.text_disabled,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The month's prize, with the trophy animation.
class _PrizeCard extends StatelessWidget {
  const _PrizeCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(BunoSpace.s4),
      decoration: BoxDecoration(
        color: BunoDark.card,
        borderRadius: BorderRadius.circular(BunoRadius.lg),
        border: Border.all(color: BunoDark.border),
      ),
      child: Row(
        children: [
          Container(
            width: BunoSize.touchMin,
            height: BunoSize.touchMin,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: BunoColors.primary_soft,
              borderRadius: BorderRadius.circular(BunoRadius.sm),
            ),
            child: const BunoLottieIcon(name: 'trophy', loop: true, color: BunoColors.primary),
          ),
          const SizedBox(width: BunoSpace.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BunoText(
                  tr('الكلية الأولى: ${MockLeague.prize}', 'Top faculty: ${MockLeague.prize}'),
                  style: BunoType.body.copyWith(fontWeight: FontWeight.w700),
                ),
                BunoText(
                  MockLeague.prizeExtra,
                  style: BunoType.caption.copyWith(color: BunoDark.text_secondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
