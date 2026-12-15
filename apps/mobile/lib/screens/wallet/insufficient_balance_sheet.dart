import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/home_debug.dart';
import '../../data/mock_sos.dart';
import '../../data/mock_wallet.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../widgets/buno_icon.dart';
import '../sos/sos_screen.dart' show openSos;
import 'wallet_parts.dart';

/// Insufficient-balance sheet (Buno-Wallet W10) over the dimmed screen:
/// balance vs the minimum to rent, "اشحن دلوقتي" (opens /topup) and
/// "مش دلوقتي". With [askFriend], also "اطلب من صاحبك" («إلحقني») while
/// today's is unused.
Future<void> showLowBalanceSheet(BuildContext context, {bool askFriend = true}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: BunoDark.surface,
    barrierColor: WalletCalm.background.withValues(alpha: 0.7),
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(BunoRadius.xxl)),
    ),
    builder: (_) => LowBalanceSheet(askFriend: askFriend),
  );
}

/// Scan / take: shows the sheet and returns true when the balance is under
/// the minimum (and no rental is open, and no friend paid the first hour).
bool blockedByBalance(BuildContext context) {
  if (HomeDebug.isRenting || sosSession.firstHourPaidBy != null || !walletStore.belowMinimum) return false;
  showLowBalanceSheet(context);
  return true;
}

class LowBalanceSheet extends StatelessWidget {
  const LowBalanceSheet({super.key, this.askFriend = true});

  final bool askFriend;

  void _topUp(BuildContext context) {
    final nav = Navigator.of(context);
    nav.pop();
    nav.pushNamed(AppRoutes.topup);
  }

  void _askFriend(BuildContext context) {
    final nav = Navigator.of(context);
    nav.pop();
    openSos(nav.context);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(WalletCalm.gutter, BunoSpace.s3, WalletCalm.gutter, BunoSpace.s3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 5,
                decoration: BoxDecoration(color: BunoDark.border, borderRadius: BorderRadius.circular(BunoRadius.pill)),
              ),
            ),
            const SizedBox(height: BunoSpace.s6),
            WalletHero(
              icon: BunoIcons.wallet,
              color: BunoColors.warning,
              title: tr('رصيدك مش كفاية', "Your balance isn't enough"),
              subtitle: tr('اشحن محفظتك الأول عشان تقدر تاخد بونو', 'Top up your wallet first so you can grab a Buno'),
            ),
            const SizedBox(height: BunoSpace.s5),
            WalletRows([
              (tr('رصيدك', 'Your balance'), '${walletBalanceText(walletStore.balance)} EGP'),
              (tr('أقل رصيد للإيجار', 'Minimum to rent'), '${tr('[الحد الأدنى]', '[Minimum]')} EGP'),
            ]),
            const SizedBox(height: BunoSpace.s5),
            WalletButton(label: tr('اشحن دلوقتي', 'Top up now'), icon: BunoIcons.plus, onPressed: () => _topUp(context)),
            WalletTextButton(tr('مش دلوقتي', 'Not now'), onTap: () => Navigator.of(context).pop()),
            if (askFriend && (sosSession.canSendToday || sosSession.state != SosState.idle))
              WalletTextButton(tr('اطلب من صاحبك', 'Ask a friend'), color: BunoColors.primary, onTap: () => _askFriend(context)),
          ],
        ),
      ),
    );
  }
}
