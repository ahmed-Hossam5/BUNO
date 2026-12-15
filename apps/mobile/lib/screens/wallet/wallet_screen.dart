import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_wallet.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_buttons.dart';
import '../../widgets/buno_icon.dart';
import '../../widgets/buno_logo.dart';
import '../../widgets/buno_pressable.dart';
import '../../widgets/buno_text.dart';
import 'wallet_parts.dart';

/// Wallet tab (Buno-Wallet W1, empty W9): balance card with "اشحن", the
/// amber banner while the newest top-up is in review, and the last three
/// rentals / top-ups. "السجل" opens /wallet/history.
class WalletScreen extends StatelessWidget {
  const WalletScreen({super.key});

  /// Rows under "آخر العمليات".
  static const recentCount = 3;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: WalletCalm.background,
      child: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: walletStore,
          builder: (context, _) {
            final empty = walletStore.isEmpty;
            final pending = walletStore.pending;
            final items = walletStore.items;
            return ListView(
              padding: const EdgeInsets.fromLTRB(WalletCalm.gutter - 4, 21, WalletCalm.gutter - 4, 24),
              children: [
                _Header(showHistory: !empty),
                const SizedBox(height: BunoSpace.s5),
                _BalanceCard(balance: walletBalanceText(walletStore.balance)),
                if (pending != null) ...[
                  const SizedBox(height: BunoSpace.s3),
                  _PendingBanner(pending),
                ],
                const SizedBox(height: BunoSpace.s3),
                if (items.isEmpty)
                  const _EmptyActivity()
                else
                  WalletItemList(items.take(recentCount).toList(), title: tr('آخر العمليات', 'Recent activity')),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.showHistory});

  final bool showHistory;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: BunoSize.touchMin + 4,
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 4, end: BunoSpace.s3),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(tr('المحفظة', 'Wallet'), style: BunoType.h1.copyWith(fontSize: 32)),
              ),
            ),
          ),
          if (showHistory)
            BunoPressable(
              onTap: () => Navigator.of(context).pushNamed(AppRoutes.walletHistory),
              semanticLabel: tr('السجل', 'History'),
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: BunoSpace.s4),
                decoration: BoxDecoration(
                  color: BunoDark.surface,
                  borderRadius: BorderRadius.circular(BunoRadius.pill),
                  border: Border.all(color: WalletCalm.line),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BunoIcon(BunoIcons.history, color: BunoDark.text_primary, size: BunoSize.iconSm),
                    const SizedBox(width: BunoSpace.s2),
                    Text(tr('السجل', 'History'), style: BunoType.bodySm.copyWith(fontWeight: FontWeight.w500)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "رصيدك", the logo, "[الرصيد] EGP" and the green "اشحن", over a dark
/// green ring cut off by the end corner.
class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.balance});

  final String balance;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: BunoDark.surface,
        borderRadius: BorderRadius.circular(BunoRadius.xxl),
        border: Border.all(color: WalletCalm.line),
      ),
      child: CustomPaint(
        painter: _CornerRing(rtl: rtl),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(BunoSpace.s5, BunoSpace.s5, BunoSpace.s5, BunoSpace.s5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(tr('رصيدك', 'Your balance'), style: BunoType.body.copyWith(color: BunoDark.text_secondary)),
                  const Spacer(),
                  const BunoLogo(height: 40, glow: false),
                ],
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: WalletAmount(balance, size: 52),
              ),
              const SizedBox(height: BunoSpace.s4),
              BunoPrimaryButton(
                label: tr('اشحن', 'Top up'),
                icon: BunoIcons.plus,
                radius: BunoRadius.pill,
                onPressed: () => Navigator.of(context).pushNamed(AppRoutes.topup),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CornerRing extends CustomPainter {
  const _CornerRing({required this.rtl});

  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width * 0.29;
    final x = size.width * 0.13;
    final c = Offset(rtl ? x : size.width - x, size.height * 0.3);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = WalletCalm.ring
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.3,
    );
  }

  @override
  bool shouldRepaint(_CornerRing old) => old.rtl != rtl;
}

/// "شحن 100 جنيه بيتراجع"; opens /topup/pending.
class _PendingBanner extends StatelessWidget {
  const _PendingBanner(this.topup);

  final WalletTopup topup;

  @override
  Widget build(BuildContext context) {
    final title = tr('شحن ${topup.amount} جنيه بيتراجع', '${topup.amount} EGP top-up in review');
    return BunoPressable(
      onTap: () => Navigator.of(context).pushNamed(AppRoutes.topupPending, arguments: topup.id),
      semanticLabel: title,
      child: WalletCard(
        color: WalletCalm.soft(BunoColors.warning).withValues(alpha: 0.07),
        borderColor: BunoColors.warning.withValues(alpha: 0.3),
        radius: BunoRadius.xl,
        padding: const EdgeInsets.symmetric(horizontal: BunoSpace.s5, vertical: BunoSpace.s4),
        child: Row(
          children: [
            const BunoIcon(BunoIcons.history, color: BunoColors.warning),
            const SizedBox(width: BunoSpace.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BunoText(title, style: BunoType.body.copyWith(fontWeight: FontWeight.w700)),
                  Text(
                    '${topup.method.title} · ${tr('هيتضاف خلال دقايق', 'added within minutes')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: BunoType.bodySm.copyWith(color: BunoDark.text_secondary),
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

/// W9: "لسه مفيش عمليات".
class _EmptyActivity extends StatelessWidget {
  const _EmptyActivity();

  @override
  Widget build(BuildContext context) {
    return WalletCard(
      padding: const EdgeInsets.fromLTRB(BunoSpace.s5, BunoSpace.s8, BunoSpace.s5, BunoSpace.s8),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: BunoDark.elevated, shape: BoxShape.circle),
            child: const BunoIcon(BunoIcons.wallet, color: BunoDark.text_secondary, size: BunoSize.iconLg),
          ),
          const SizedBox(height: BunoSpace.s5),
          Text(tr('لسه مفيش عمليات', 'No activity yet'), textAlign: TextAlign.center, style: BunoType.title.copyWith(fontWeight: FontWeight.w700)),
          Text(
            tr('اشحن محفظتك وخد أول بونو', 'Top up your wallet and grab your first Buno'),
            textAlign: TextAlign.center,
            style: BunoType.body.copyWith(color: BunoDark.text_secondary),
          ),
        ],
      ),
    );
  }
}
