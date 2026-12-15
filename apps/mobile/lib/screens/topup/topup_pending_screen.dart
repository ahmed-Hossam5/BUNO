import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_wallet.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_icon.dart';
import '../../widgets/buno_text.dart';
import '../wallet/wallet_parts.dart';

/// /topup/pending (Buno-Wallet W4): the receipt is in review. Takes the
/// top-up's id as `arguments`. When staff add or decline it (🧪 Test →
/// Wallet), this screen replaces itself with /topup/done or
/// /topup/declined. "تمام" and X go back to the wallet.
class TopupPendingScreen extends StatefulWidget {
  const TopupPendingScreen({super.key, required this.topup});

  final WalletTopup topup;

  @override
  State<TopupPendingScreen> createState() => _TopupPendingScreenState();
}

class _TopupPendingScreenState extends State<TopupPendingScreen> {
  @override
  void initState() {
    super.initState();
    walletStore.addListener(_onChange);
  }

  @override
  void dispose() {
    walletStore.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    final now = walletStore.byId(widget.topup.id);
    if (now == null || now.status == TopupStatus.pending || !mounted) return;
    walletStore.removeListener(_onChange);
    Navigator.of(context).pushReplacementNamed(
      now.status == TopupStatus.done ? AppRoutes.topupDone : AppRoutes.topupDeclined,
      arguments: now.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.topup;
    return WalletScaffold(
      title: tr('حالة الشحن', 'Top-up status'),
      close: true,
      canPop: false,
      onClose: () => closeTopupFlow(context),
      bottom: [WalletButton(label: tr('تمام', 'OK'), primary: false, onPressed: () => closeTopupFlow(context))],
      children: [
        const SizedBox(height: BunoSpace.s5),
        WalletHero(
          icon: BunoIcons.history,
          color: BunoColors.warning,
          title: tr('بنراجع الإيصال', "We're checking the receipt"),
          subtitle: tr('هنبعتلك إشعار أول ما الرصيد يتضاف', "We'll notify you as soon as it's added"),
        ),
        const SizedBox(height: BunoSpace.s4),
        Center(child: WalletAmount('${t.amount}', size: 56)),
        const SizedBox(height: BunoSpace.s9),
        WalletCard(
          padding: const EdgeInsets.all(BunoSpace.s5),
          child: Column(
            children: [
              _Step(
                title: tr('اتبعت', 'Sent'),
                subtitle: walletDayTime(t.sentAt),
                dot: _Dot.done,
                line: BunoColors.primary,
              ),
              _Step(
                title: tr('بيتراجع', 'In review'),
                subtitle: tr('عادة بياخد دقايق', 'Usually takes minutes'),
                dot: _Dot.current,
                line: BunoDark.border,
              ),
              _Step(title: tr('اتضاف لرصيدك', 'Added to your balance'), dot: _Dot.todo),
            ],
          ),
        ),
      ],
    );
  }
}

enum _Dot { done, current, todo }

/// One timeline step: dot (with the line down to the next) and its text.
class _Step extends StatelessWidget {
  const _Step({required this.title, this.subtitle, required this.dot, this.line});

  final String title;
  final String? subtitle;
  final _Dot dot;

  /// Line to the next step; null on the last.
  final Color? line;

  static const _size = 26.0;

  @override
  Widget build(BuildContext context) {
    final color = switch (dot) {
      _Dot.done => BunoColors.primary,
      _Dot.current => BunoColors.warning,
      _Dot.todo => BunoDark.border,
    };
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: _size,
            child: Column(
              children: [
                Container(
                  width: _size,
                  height: _size,
                  decoration: BoxDecoration(
                    color: dot == _Dot.todo ? null : color,
                    shape: BoxShape.circle,
                    border: dot == _Dot.todo ? Border.all(color: color, width: 2) : null,
                  ),
                ),
                if (line != null) Expanded(child: Container(width: 2, color: line)),
              ],
            ),
          ),
          const SizedBox(width: BunoSpace.s4),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: line == null ? 0 : BunoSpace.s6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: BunoType.title.copyWith(
                      fontWeight: FontWeight.w700,
                      color: dot == _Dot.todo ? BunoDark.text_secondary : BunoDark.text_primary,
                      height: 1.2,
                    ),
                  ),
                  if (subtitle != null) BunoText(subtitle!, style: BunoType.bodySm.copyWith(color: BunoDark.text_secondary)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
