import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_wallet.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../widgets/buno_icon.dart';
import '../wallet/wallet_parts.dart';

/// /topup/done (Buno-Wallet W5): the top-up was added. Takes its id as
/// `arguments` (also opened from the walletTopupDone notification).
/// "خد بونو دلوقتي" opens the map tab; X goes back.
class TopupDoneScreen extends StatelessWidget {
  const TopupDoneScreen({super.key, required this.topup});

  final WalletTopup topup;

  @override
  Widget build(BuildContext context) {
    return WalletScaffold(
      title: tr('حالة الشحن', 'Top-up status'),
      close: true,
      canPop: false,
      onClose: () => closeTopupFlow(context),
      bottom: [
        WalletButton(
          label: tr('خد بونو دلوقتي', 'Grab a Buno now'),
          onPressed: () => Navigator.of(context).pushNamedAndRemoveUntil(AppRoutes.map, (_) => false),
        ),
      ],
      children: [
        const SizedBox(height: BunoSpace.s8),
        WalletHero(icon: BunoIcons.check, color: BunoColors.primary, title: tr('اتضاف لرصيدك', 'Added to your balance')),
        Center(child: WalletAmount('+${topup.amount}', size: 64, color: BunoColors.primary)),
        const SizedBox(height: BunoSpace.s9),
        ListenableBuilder(
          listenable: walletStore,
          builder: (context, _) => WalletRows([
            (tr('رصيدك دلوقتي', 'Balance now'), '${walletBalanceText(walletStore.balance)} EGP'),
            (tr('الطريقة', 'Method'), topup.method.title),
            (tr('رقم العملية', 'Transaction no.'), topup.id),
          ]),
        ),
      ],
    );
  }
}
