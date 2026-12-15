import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_topup.dart';
import '../../data/mock_wallet.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_icon.dart';
import '../../widgets/buno_text.dart';
import '../wallet/wallet_parts.dart';

/// /topup/declined (Buno-Wallet W6): staff declined the top-up. Takes its
/// id as `arguments` (also opened from the walletTopupDeclined
/// notification). Shows the reason, or "الإيصال مش واضح" when staff gave
/// none. "ارفع إيصال تاني" opens /topup/transfer with the same amount and
/// method.
class TopupDeclinedScreen extends StatelessWidget {
  const TopupDeclinedScreen({super.key, required this.topup});

  final WalletTopup topup;

  @override
  Widget build(BuildContext context) {
    final reason = topup.reason?.text ?? tr('الإيصال مش واضح', "The receipt isn't clear");
    return WalletScaffold(
      title: tr('حالة الشحن', 'Top-up status'),
      close: true,
      canPop: false,
      onClose: () => closeTopupFlow(context),
      bottom: [
        WalletButton(
          label: tr('ارفع إيصال تاني', 'Upload another receipt'),
          onPressed: () => Navigator.of(context).pushReplacementNamed(
            AppRoutes.topupTransfer,
            arguments: TopupRequest(amount: topup.amount, method: topup.method),
          ),
        ),
        WalletTextButton(tr('كلّم الدعم', 'Contact support'), onTap: () => Navigator.of(context).pushNamed(AppRoutes.help)),
      ],
      children: [
        const SizedBox(height: BunoSpace.s8),
        WalletHero(
          icon: BunoIcons.close,
          color: BunoColors.error,
          title: tr('الشحن متقبلش', 'Top-up declined'),
          subtitle: tr('ماتخصمش حاجة من رصيدك', 'Nothing was taken from your balance'),
        ),
        const SizedBox(height: BunoSpace.s9),
        WalletCard(
          color: WalletCalm.soft(BunoColors.error).withValues(alpha: 0.06),
          borderColor: BunoColors.error.withValues(alpha: 0.3),
          padding: const EdgeInsets.all(BunoSpace.s5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('السبب', 'Reason'), style: BunoType.bodySm.copyWith(color: BunoDark.text_secondary)),
              BunoText(reason, style: BunoType.title.copyWith(fontWeight: FontWeight.w500)),
            ],
          ),
        ),
        const SizedBox(height: BunoSpace.s3),
        WalletRows([
          (tr('المبلغ', 'Amount'), walletPounds(topup.amount)),
          (tr('الطريقة', 'Method'), topup.method.title),
        ]),
      ],
    );
  }
}
