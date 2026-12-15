import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_topup.dart';
import '../../data/mock_wallet.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_buttons.dart';
import '../../widgets/buno_icon.dart';
import '../../widgets/buno_pressable.dart';
import '../../widgets/buno_text.dart';
import '../home/home_card.dart' show HomeCalm;

/// The wallet's calm palette (Buno-Wallet references). Only shades no
/// token covers; the rest come from [BunoColors], [BunoDark], [HomeCalm].
abstract final class WalletCalm {
  /// Screen background.
  static const background = BunoCalmColors.black;

  /// Card and row outlines.
  static const line = HomeCalm.cardLine;

  /// InstaPay's fallback tile.
  static const instaPurple = BunoCalmColors.instaPurple;

  /// The balance card's corner ring.
  static const ring = BunoCalmColors.walletRing;

  /// Inside of the dashed upload area.
  static const dashedFill = BunoCalmColors.dashedFill;

  /// The drawn receipt (when there's no photo) and its lines.
  static const paper = BunoCalmColors.receiptPaper;
  static const paperInk = BunoCalmColors.receiptInk;
  static const paperInkDark = BunoCalmColors.receiptInkDark;

  /// Side gutter of the wallet screens.
  static const gutter = 20.0;

  /// Card radius.
  static const radius = 26.0;

  /// Tinted circle behind an icon (status badges, rows).
  static Color soft(Color c) => c.withValues(alpha: 0.12);
}

// ── Formatting ─────────────────────────────────────────────────────────

const _monthsAr = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];
const _monthsEn = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const _daysAr = [
  'الاتنين',
  'التلات',
  'الأربع',
  'الخميس',
  'الجمعة',
  'السبت',
  'الحد',
];
const _daysEn = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

String walletMonth(DateTime d) =>
    tr(_monthsAr[d.month - 1], _monthsEn[d.month - 1]);

/// "7:31 م".
String walletTime(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour < 12 ? tr('ص', 'AM') : tr('م', 'PM')}';
}

/// "1:12 س".
String walletDuration(Duration d) =>
    '${d.inHours}:${(d.inMinutes % 60).toString().padLeft(2, '0')} ${tr('س', 'h')}';

/// النهارده / امبارح / weekday this week / "28 أكتوبر".
String walletDay(DateTime d, {DateTime? now}) {
  final today = _day(now ?? DateTime.now());
  final days = today.difference(_day(d)).inDays;
  if (days == 0) return tr('النهارده', 'Today');
  if (days == 1) return tr('امبارح', 'Yesterday');
  if (days > 1 && days < 7) {
    return tr(_daysAr[d.weekday - 1], _daysEn[d.weekday - 1]);
  }
  return '${d.day} ${walletMonth(d)}';
}

/// "السبت 7:31 م".
String walletDayTime(DateTime d) => '${walletDay(d)} ${walletTime(d)}';

/// History group: النهارده, الأسبوع ده, or the month (with the year when
/// it isn't this year's).
String walletGroup(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final days = _day(n).difference(_day(d)).inDays;
  if (days == 0) return tr('النهارده', 'Today');
  if (days < 7) return tr('الأسبوع ده', 'This week');
  return d.year == n.year ? walletMonth(d) : '${walletMonth(d)} ${d.year}';
}

/// The balance as shown: 0 when empty, otherwise the price placeholder.
String walletBalanceText(double balance) =>
    balance <= 0 ? '0' : tr('[الرصيد]', '[Balance]');

String walletPounds(int amount) => tr('$amount جنيه', '$amount EGP');

// ── Layout ─────────────────────────────────────────────────────────────

/// A wallet sub-screen: black, the header, scrolling [children] and the
/// [bottom] action(s).
class WalletScaffold extends StatelessWidget {
  const WalletScaffold({
    super.key,
    required this.title,
    required this.children,
    this.bottom = const [],
    this.close = false,
    this.onClose,
    this.canPop = true,
  });

  final String title;
  final List<Widget> children;
  final List<Widget> bottom;

  /// X instead of the back chevron.
  final bool close;
  final VoidCallback? onClose;
  final bool canPop;

  @override
  Widget build(BuildContext context) {
    final scaffold = Scaffold(
      backgroundColor: WalletCalm.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            WalletCalm.gutter,
            BunoSpace.s3,
            WalletCalm.gutter,
            BunoSpace.s4,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WalletHeader(title, close: close, onPressed: onClose),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: BunoSpace.s5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
              ...bottom,
            ],
          ),
        ),
      ),
    );
    if (canPop) return scaffold;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) (onClose ?? () => closeTopupFlow(context))();
      },
      child: scaffold,
    );
  }
}

/// Title centred, a filled circle at the start: back chevron or X.
class WalletHeader extends StatelessWidget {
  const WalletHeader(
    this.title, {
    super.key,
    this.close = false,
    this.onPressed,
  });

  final String title;
  final bool close;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return SizedBox(
      height: BunoSize.touchMin,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: BunoSize.touchMin + BunoSpace.s2,
            ),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BunoType.title.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: BunoPressable(
              semanticLabel: close ? tr('إغلاق', 'Close') : tr('رجوع', 'Back'),
              onTap: onPressed ?? () => Navigator.of(context).maybePop(),
              child: Container(
                width: BunoSize.touchMin,
                height: BunoSize.touchMin,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: BunoDark.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: WalletCalm.line),
                ),
                child: close
                    ? const BunoIcon(
                        BunoIcons.close,
                        color: BunoDark.text_primary,
                        size: BunoSize.iconSm,
                      )
                    : Transform.flip(
                        flipX: !rtl,
                        child: const BunoIcon(
                          BunoIcons.chevron,
                          color: BunoDark.text_primary,
                          size: BunoSize.iconSm,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// #111412 card with the calm outline.
class WalletCard extends StatelessWidget {
  const WalletCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: BunoSpace.s5),
    this.color = BunoDark.surface,
    this.borderColor = WalletCalm.line,
    this.radius = WalletCalm.radius,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color borderColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor),
      ),
      child: child,
    );
  }
}

/// Label / value rows in a card (summaries and receipts).
class WalletRows extends StatelessWidget {
  const WalletRows(this.rows, {super.key});

  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    return WalletCard(
      child: Column(
        children: [
          for (final (i, (label, value)) in rows.indexed)
            Container(
              constraints: const BoxConstraints(minHeight: 43),
              padding: const EdgeInsets.symmetric(vertical: BunoSpace.s2),
              decoration: i == rows.length - 1
                  ? null
                  : const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: WalletCalm.line),
                      ),
                    ),
              child: Row(
                children: [
                  BunoText(
                    label,
                    style: BunoType.body.copyWith(
                      color: BunoDark.text_secondary,
                    ),
                  ),
                  const SizedBox(width: BunoSpace.s3),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: BunoText(
                        value,
                        maxLines: 2,
                        textAlign: TextAlign.end,
                        style: BunoType.body.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// "EGP 100" left-to-right: a big Sora number and a muted EGP.
class WalletAmount extends StatelessWidget {
  const WalletAmount(
    this.text, {
    super.key,
    this.size = 64,
    this.color = BunoDark.text_primary,
    this.semanticLabel,
  });

  /// "100", "+100" or a placeholder like "[الرصيد]".
  final String text;
  final double size;
  final Color color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final big = BunoType.display.copyWith(
      fontSize: size,
      height: 1.15,
      color: color,
    );
    return Semantics(
      label: semanticLabel ?? '$text EGP',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          textDirection: TextDirection.ltr,
          children: [
            Text(
              'EGP',
              style: BunoType.number(BunoType.h3).copyWith(
                fontSize: math.max(18, size * 0.38),
                color: BunoDark.text_secondary,
              ),
            ),
            const SizedBox(width: BunoSpace.s3),
            BunoText(text, style: big),
          ],
        ),
      ),
    );
  }
}

/// Round tinted badge with an icon (status heroes, the sheet).
class WalletBadge extends StatelessWidget {
  const WalletBadge(
    this.icon,
    this.color, {
    super.key,
    this.size = 96,
    this.fill,
  });

  final BunoIcons icon;
  final Color color;
  final double size;
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fill ?? WalletCalm.soft(color),
          shape: BoxShape.circle,
        ),
        child: BunoIcon(icon, color: color, size: BunoSize.iconLg),
      ),
    );
  }
}

/// Small tinted pill under a total ("اتخصم من المحفظة").
class WalletPill extends StatelessWidget {
  const WalletPill(this.label, {super.key, this.color = BunoColors.primary});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: BunoSpace.s4,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: WalletCalm.soft(color),
          borderRadius: BorderRadius.circular(BunoRadius.pill),
        ),
        child: Text(
          label,
          style: BunoType.bodySm.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// Status hero: badge, title, optional subtitle.
class WalletHero extends StatelessWidget {
  const WalletHero({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    this.subtitle,
  });

  final BunoIcons icon;
  final Color color;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        WalletBadge(icon, color),
        const SizedBox(height: BunoSpace.s5),
        Text(title, textAlign: TextAlign.center, style: BunoType.h2),
        if (subtitle != null)
          BunoText(
            subtitle!,
            textAlign: TextAlign.center,
            style: BunoType.body.copyWith(color: BunoDark.text_secondary),
          ),
      ],
    );
  }
}

/// The screen's one button: green, or grey ([primary] false, or disabled).
class WalletButton extends StatelessWidget {
  const WalletButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = true,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final BunoIcons? icon;

  @override
  Widget build(BuildContext context) {
    if (primary && onPressed != null) {
      return BunoPrimaryButton(
        label: label,
        icon: icon,
        onPressed: onPressed,
        radius: BunoRadius.pill,
      );
    }
    final enabled = onPressed != null;
    return BunoPressable(
      onTap: onPressed,
      semanticLabel: label,
      child: Container(
        height: BunoSize.buttonLg,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: BunoDark.elevated,
          borderRadius: BorderRadius.circular(BunoRadius.pill),
        ),
        child: Text(
          label,
          style: BunoType.button.copyWith(
            color: enabled ? BunoDark.text_primary : BunoDark.text_disabled,
          ),
        ),
      ),
    );
  }
}

/// Muted text button under the main one ("كلّم الدعم", "مش دلوقتي").
class WalletTextButton extends StatelessWidget {
  const WalletTextButton(
    this.label, {
    super.key,
    required this.onTap,
    this.color = BunoDark.text_secondary,
  });

  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return BunoPressable(
      onTap: onTap,
      semanticLabel: label,
      child: SizedBox(
        height: BunoSize.buttonMd,
        child: Center(
          child: Text(
            label,
            style: BunoType.body.copyWith(
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

/// 44pt rounded tile with the method's logo, or the generic icon (phone
/// red / bank purple) while the logo file is missing.
class MethodTile extends StatelessWidget {
  const MethodTile(this.method, {super.key});

  final TopupMethod method;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (method) {
      TopupMethod.vodafoneCash => (BunoIcons.phone, BunoColors.error),
      TopupMethod.instaPay => (BunoIcons.bank, WalletCalm.instaPurple),
    };
    final fallback = Container(
      width: BunoSize.avatarMd,
      height: BunoSize.avatarMd,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: WalletCalm.soft(color),
        borderRadius: BorderRadius.circular(BunoRadius.md),
      ),
      child: BunoIcon(icon, color: color),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(BunoRadius.md),
      child: Image.asset(
        method.logo,
        width: BunoSize.avatarMd,
        height: BunoSize.avatarMd,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}

// ── Activity rows ──────────────────────────────────────────────────────

/// One rental or top-up row. [history] uses /wallet/history's subtitles.
class WalletItemRow extends StatelessWidget {
  const WalletItemRow(
    this.item, {
    super.key,
    this.history = false,
    this.divider = false,
  });

  final WalletItem item;
  final bool history;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final (icon, color, title, subtitle, amount, amountColor) = switch (item) {
      WalletRental(:final trip) => (
        BunoIcons.bolt,
        BunoColors.primary,
        tr(
          'إيجار · ${trip.station.names.ar}',
          'Rental · ${trip.station.names.en}',
        ),
        history
            ? '${walletDuration(trip.duration)} · ${_dayOrTime(trip.endedAt)}'
            : '${walletDay(trip.endedAt)} · ${walletDuration(trip.duration)}',
        tr('[السعر]', '[Price]'),
        BunoDark.text_primary,
      ),
      WalletTopupItem(:final topup) => switch (topup.status) {
        TopupStatus.done => (
          BunoIcons.arrowUp,
          BunoColors.primary,
          tr('شحن المحفظة', 'Wallet top-up'),
          '${topup.method.title} · ${history ? _dayOrTime(topup.sentAt) : walletDay(topup.sentAt)}',
          '+${topup.amount}',
          BunoColors.primary,
        ),
        TopupStatus.pending => (
          BunoIcons.history,
          BunoColors.warning,
          tr('شحن المحفظة', 'Wallet top-up'),
          '${topup.method.title} · ${tr('بيتراجع', 'In review')}',
          '${topup.amount}',
          BunoColors.warning,
        ),
        TopupStatus.declined => (
          BunoIcons.close,
          BunoColors.error,
          tr('شحن المحفظة', 'Wallet top-up'),
          '${topup.method.title} · ${tr('متقبلش', 'Declined')}',
          '${topup.amount}',
          BunoDark.text_secondary,
        ),
      },
    };
    return BunoPressable(
      onTap: () => openWalletItem(context, item),
      semanticLabel: '$title, $subtitle, $amount',
      child: Container(
        constraints: const BoxConstraints(minHeight: 66),
        padding: const EdgeInsets.symmetric(vertical: BunoSpace.s3),
        decoration: divider
            ? const BoxDecoration(
                border: Border(bottom: BorderSide(color: WalletCalm.line)),
              )
            : null,
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: WalletCalm.soft(color),
                shape: BoxShape.circle,
              ),
              child: BunoIcon(icon, color: color, size: BunoSize.iconSm),
            ),
            const SizedBox(width: BunoSpace.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BunoType.body.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  BunoText(
                    subtitle,
                    maxLines: 1,
                    style: BunoType.bodySm.copyWith(
                      color: BunoDark.text_secondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: BunoSpace.s3),
            BunoText(
              amount,
              style: BunoType.body.copyWith(
                fontWeight: FontWeight.w700,
                color: amountColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _dayOrTime(DateTime d) {
    final n = DateTime.now();
    return d.year == n.year && d.month == n.month && d.day == n.day
        ? walletTime(d)
        : walletDay(d);
  }
}

/// A card of [WalletItemRow]s.
class WalletItemList extends StatelessWidget {
  const WalletItemList(
    this.items, {
    super.key,
    this.history = false,
    this.title,
  });

  final List<WalletItem> items;
  final bool history;
  final String? title;

  @override
  Widget build(BuildContext context) {
    return WalletCard(
      padding: EdgeInsets.fromLTRB(
        BunoSpace.s5,
        title == null ? BunoSpace.s1 : BunoSpace.s5,
        BunoSpace.s5,
        BunoSpace.s1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Text(
              title!,
              style: BunoType.title.copyWith(fontWeight: FontWeight.w700),
            ),
          for (final (i, item) in items.indexed)
            WalletItemRow(
              item,
              history: history,
              divider: i < items.length - 1,
            ),
        ],
      ),
    );
  }
}

/// Rental → its receipt; top-up → receipt / status by where it is.
void openWalletItem(BuildContext context, WalletItem item) {
  final nav = Navigator.of(context);
  switch (item) {
    case WalletRental():
      nav.pushNamed(AppRoutes.walletTrip, arguments: item);
    case WalletTopupItem(:final topup):
      nav.pushNamed(switch (topup.status) {
        TopupStatus.done => AppRoutes.walletTopup,
        TopupStatus.pending => AppRoutes.topupPending,
        TopupStatus.declined => AppRoutes.topupDeclined,
      }, arguments: topup.id);
  }
}

/// Leaves the /topup screens for whatever opened them (the wallet when
/// nothing else is below).
void closeTopupFlow(BuildContext context) {
  bool flow(String? name) => name != null && name.startsWith(AppRoutes.topup);
  final nav = Navigator.of(context);
  String? landed;
  nav.popUntil((r) {
    if (r.isFirst || !flow(r.settings.name)) {
      landed = r.settings.name;
      return true;
    }
    return false;
  });
  if (flow(landed)) nav.pushReplacementNamed(AppRoutes.wallet);
}

/// The top-up from a route's `arguments` (its id), or [fallback].
WalletTopup topupFrom(Object? id, WalletTopup Function() fallback) =>
    walletStore.byId(id as String?) ?? fallback();

/// A drawn receipt: stands in for a photo the mocks don't have.
class ReceiptSketch extends StatelessWidget {
  const ReceiptSketch({super.key, this.width = 120, this.height = 196});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    Widget bar(double w, {double h = 8, Color color = WalletCalm.paperInk}) =>
        Container(
          width: width * w,
          height: h,
          margin: EdgeInsets.only(top: height * 0.035),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(BunoRadius.pill),
          ),
        );
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: WalletCalm.paper,
        borderRadius: BorderRadius.circular(BunoRadius.lg),
      ),
      child: Column(
        children: [
          SizedBox(height: height * 0.09),
          Container(
            width: width * 0.33,
            height: width * 0.33,
            decoration: const BoxDecoration(
              color: WalletCalm.paperInk,
              shape: BoxShape.circle,
            ),
          ),
          SizedBox(height: height * 0.04),
          bar(0.8),
          bar(0.55),
          SizedBox(height: height * 0.03),
          bar(0.48, h: height * 0.07, color: WalletCalm.paperInkDark),
          SizedBox(height: height * 0.03),
          bar(0.8, h: 5),
          bar(0.8, h: 5),
          bar(0.65, h: 5),
        ],
      ),
    );
  }
}
