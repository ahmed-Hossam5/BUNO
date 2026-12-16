import 'package:flutter/material.dart';

import '../../data/mock_rental.dart';
import '../../data/notification_service.dart';
import '../../data/notification_store.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_back_button.dart';
import '../../widgets/buno_icon.dart';
import '../../widgets/buno_lottie_icon.dart';
import '../../widgets/buno_pressable.dart';
import '../../widgets/buno_text.dart';
import '../home/home_card.dart' show HomeCalm;

/// Notifications (N4_Notifications_Center): everything Buno sent, from
/// [NotificationStore], plus one notice per late-return stage the current
/// rental has reached. Filter chips, "النهارده" / "قبل كده", swipe to
/// delete, "قراءة الكل". Tapping a row marks it read and opens its screen.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, this.store});

  /// Defaults to [NotificationStore.shared].
  final NotificationStore? store;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static const _gutter = 20.0;

  NotificationStore get _store => widget.store ?? NotificationStore.shared;

  /// null = الكل.
  NoticeCategory? _filter;

  /// Late-return notices read here (they aren't stored).
  final _lateRead = <LateStage>{};

  List<BunoNotice> _visible() {
    final late = [
      for (final stage in rentalSession.lateStagesReached.reversed)
        lateNotification(
          stage,
          rentalSession.startedAt!,
          read: _lateRead.contains(stage),
        ),
    ];
    final all = [...late, ..._store.items]
      ..sort((a, b) => b.at.compareTo(a.at));
    final f = _filter;
    return f == null
        ? all
        : [
            for (final n in all)
              if (n.kind.category == f) n,
          ];
  }

  void _readAll() {
    _store.markAllRead();
    setState(() => _lateRead.addAll(rentalSession.lateStagesReached));
  }

  void _open(BunoNotice n) {
    final stage = _lateStageOf(n);
    if (stage != null) {
      setState(() => _lateRead.add(stage));
      return;
    }
    NotificationService.shared.openNotice(n, Navigator.of(context));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HomeCalm.ground,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: _store,
          builder: (context, _) {
            final items = _visible();
            final now = _store.now;
            final midnight = DateTime(now.year, now.month, now.day);
            final today = [
              for (final n in items)
                if (!n.at.isBefore(midnight)) n,
            ];
            final before = [
              for (final n in items)
                if (n.at.isBefore(midnight)) n,
            ];
            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    _gutter - 4,
                    BunoSpace.s3,
                    _gutter,
                    0,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: _header(items.any((n) => !n.read)),
                  ),
                ),
                SliverToBoxAdapter(child: _chips()),
                if (items.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: _Empty(),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      _gutter,
                      0,
                      _gutter,
                      BunoSpace.s7,
                    ),
                    sliver: SliverList.list(
                      children: [
                        if (today.isNotEmpty) ...[
                          _SectionLabel(tr('النهارده', 'Today')),
                          for (final n in today) _row(n, now),
                        ],
                        if (before.isNotEmpty) ...[
                          _SectionLabel(tr('قبل كده', 'Earlier')),
                          for (final n in before) _row(n, now),
                        ],
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _header(bool unread) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const BunoBackButton(),
            const SizedBox(width: BunoSpace.s2),
            Expanded(child: Text(
              tr('الإشعارات', 'Notifications'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BunoType.h1,
            )),
          ],
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: BunoPressable(
          onTap: unread ? _readAll : null,
          semanticLabel: tr('قراءة الكل', 'Mark all read'),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: BunoSize.touchMin),
            child: Center(
              child: Text(
                tr('قراءة الكل', 'Mark all read'),
                style: BunoType.body.copyWith(
                  fontWeight: FontWeight.w600,
                  color: unread ? BunoColors.primary : BunoDark.text_disabled,
                ),
              ),
            ),
          ),
          ),
        ),
      ],
    );
  }

  Widget _chips() {
    final options = <(NoticeCategory?, String)>[
      (null, tr('الكل', 'All')),
      for (final c in NoticeCategory.values) (c, c.label),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(
        _gutter,
        BunoSpace.s4,
        _gutter,
        BunoSpace.s2,
      ),
      child: Row(
        children: [
          for (final (i, (cat, label)) in options.indexed) ...[
            if (i > 0) const SizedBox(width: BunoSpace.s2),
            _FilterChip(
              label: label,
              selected: _filter == cat,
              onTap: () => setState(() => _filter = cat),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(BunoNotice n, DateTime now) {
    final row = _NoticeRow(
      notice: n,
      time: noticeTimeLabel(n.at, now),
      onTap: () => _open(n),
    );
    if (_lateStageOf(n) != null) return row;
    return Dismissible(
      key: ValueKey('notice-${n.id}'),
      onDismissed: (_) => _store.remove(n.id),
      background: const _DeleteBackground(
        alignment: AlignmentDirectional.centerStart,
      ),
      secondaryBackground: const _DeleteBackground(
        alignment: AlignmentDirectional.centerEnd,
      ),
      child: row,
    );
  }
}

/// Ids below this belong to late-return notices ([lateNotification]).
const _lateIdBase = -100;

LateStage? _lateStageOf(BunoNotice n) =>
    n.id <= _lateIdBase && n.id > _lateIdBase - LateStage.values.length
    ? LateStage.values[_lateIdBase - n.id]
    : null;

/// Notice for a late-return [stage] (references 44–47), timed from the
/// rental's [startedAt].
BunoNotice lateNotification(
  LateStage stage,
  DateTime startedAt, {
  bool read = false,
}) {
  final (title, body) = switch (stage) {
    LateStage.reminder => (
      const Tr('البونو لسه معاك', 'You still have the Buno'),
      const Tr(
        'لو موبايلك اتشحن، رجّعه ووقّف العدّاد',
        'If your phone is charged, return it and stop the timer',
      ),
    ),
    LateStage.warning => (
      const Tr('فاضل نص ساعة', 'Half an hour left'),
      const Tr(
        'بعدها تتحسب رسوم عدم الإرجاع',
        'After that, the non-return fee applies',
      ),
    ),
    LateStage.lastChance => (
      const Tr('آخر فرصة للإرجاع', 'Last chance to return'),
      const Tr(
        'فاضل 6 دقايق قبل رسوم عدم الإرجاع',
        '6 minutes left before the non-return fee',
      ),
    ),
    LateStage.kept => (
      const Tr('الوحدة بقت بتاعتك', 'The unit is yours now'),
      const Tr(
        'اتخصم [المبلغ] من رصيد المحفظة',
        '[Amount] was taken from your wallet',
      ),
    ),
  };
  return BunoNotice(
    id: _lateIdBase - stage.index,
    kind: NoticeKind.rentalReminder,
    title: title,
    body: body,
    at: startedAt.add(stage.at),
    read: read,
  );
}

/// Icon colour and glyph per type: red battery, blue reminder, amber unit
/// low and wallet, green started / returned / favourite.
(Color, Widget Function(Color)) noticeLook(NoticeKind kind) => switch (kind) {
  NoticeKind.lowPhoneBattery => (
    BunoColors.error,
    (c) => BunoIcon(BunoIcons.batteryLow, color: c),
  ),
  NoticeKind.rentalReminder => (
    HomeCalm.returnBlue,
    (c) => BunoLottieIcon(name: 'clock', color: c),
  ),
  NoticeKind.powerBankLow => (
    BunoColors.warning,
    (c) => BunoIcon(BunoIcons.charging, color: c),
  ),
  NoticeKind.walletLow => (
    BunoColors.warning,
    (c) => BunoIcon(BunoIcons.wallet, color: c),
  ),
  NoticeKind.walletTopupDone => (
    BunoColors.primary,
    (c) => BunoIcon(BunoIcons.arrowUp, color: c),
  ),
  NoticeKind.walletTopupDeclined => (
    BunoColors.error,
    (c) => BunoIcon(BunoIcons.close, color: c),
  ),
  NoticeKind.rentalStarted => (
    BunoColors.primary,
    (c) => BunoIcon(BunoIcons.charging, color: c),
  ),
  NoticeKind.returnSuccess => (
    BunoColors.primary,
    (c) => BunoIcon(BunoIcons.check, color: c),
  ),
  NoticeKind.favoriteStationAvailable => (
    BunoColors.primary,
    (c) => BunoIcon(BunoIcons.location, color: c),
  ),
};

class _NoticeRow extends StatelessWidget {
  const _NoticeRow({
    required this.notice,
    required this.time,
    required this.onTap,
  });

  final BunoNotice notice;
  final String time;
  final VoidCallback onTap;

  static const _circle = 42.0;
  static const _dot = 8.0;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = noticeLook(notice.kind);
    final unread = !notice.read;
    return Semantics(
      button: true,
      label: unread ? tr('غير مقروء', 'Unread') : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: BunoSpace.s4),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: HomeCalm.cardLine)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: _circle,
                height: _circle,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: 0.14),
                ),
                child: icon(color),
              ),
              const SizedBox(width: BunoSpace.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BunoText(
                      notice.title.text,
                      maxLines: 1,
                      style: BunoType.title.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    BunoText(
                      notice.body.text,
                      maxLines: 3,
                      style: BunoType.bodySm.copyWith(
                        fontSize: 14,
                        height: 1.5,
                        color: BunoDark.text_secondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: BunoSpace.s2),
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: BunoText(
                  time,
                  style: BunoType.caption.copyWith(
                    color: BunoDark.text_secondary,
                  ),
                ),
              ),
              const SizedBox(width: BunoSpace.s2),
              Padding(
                padding: const EdgeInsets.only(top: 9),
                child: Container(
                  width: _dot,
                  height: _dot,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: unread
                        ? BunoColors.primary
                        : BunoCalmColors.transparent,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: BunoPressable(
        onTap: onTap,
        semanticLabel: label,
        child: Container(
          height: BunoSize.touchMin,
          padding: const EdgeInsets.symmetric(horizontal: BunoSpace.s5),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? BunoColors.primary : BunoDark.surface,
            borderRadius: BorderRadius.circular(BunoRadius.pill),
            border: Border.all(
              color: selected ? BunoColors.primary : HomeCalm.line,
            ),
          ),
          child: Text(
            label,
            style: BunoType.body.copyWith(
              fontWeight: FontWeight.w600,
              height: 1.2,
              color: selected ? BunoDark.on_primary : BunoDark.text_primary,
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(
      top: BunoSpace.s5,
      bottom: BunoSpace.s1,
    ),
    child: Text(
      text,
      style: BunoType.bodySm.copyWith(
        fontSize: 14,
        color: BunoDark.text_secondary,
      ),
    ),
  );
}

class _DeleteBackground extends StatelessWidget {
  const _DeleteBackground({required this.alignment});

  final AlignmentDirectional alignment;

  @override
  Widget build(BuildContext context) => Container(
    alignment: alignment,
    padding: const EdgeInsets.symmetric(horizontal: BunoSpace.s5),
    color: BunoColors.error.withValues(alpha: 0.14),
    child: const BunoLottieIcon(name: 'trash', color: BunoColors.error),
  );
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(BunoSpace.s6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: BunoDark.surface,
                border: Border.all(color: HomeCalm.line),
              ),
              child: const BunoLottieIcon(
                name: 'bell',
                size: BunoSize.iconLg,
                color: BunoDark.text_secondary,
              ),
            ),
            const SizedBox(height: BunoSpace.s4),
            Text(
              tr('مفيش إشعارات لسه', 'No notifications yet'),
              textAlign: TextAlign.center,
              style: BunoType.h3,
            ),
          ],
        ),
      ),
    );
  }
}
