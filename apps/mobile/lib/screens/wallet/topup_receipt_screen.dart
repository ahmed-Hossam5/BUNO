import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_wallet.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_pressable.dart';
import 'wallet_parts.dart';

/// /wallet/topup (Buno-Wallet W11): an added top-up. Takes its id as
/// `arguments`. "عرض" opens the receipt photo full screen.
class TopupReceiptScreen extends StatelessWidget {
  const TopupReceiptScreen({super.key, required this.topup});

  final WalletTopup topup;

  void _view(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => ReceiptViewer(topup: topup), fullscreenDialog: true),
      );

  @override
  Widget build(BuildContext context) {
    final reviewed = topup.reviewedAt;
    return WalletScaffold(
      title: tr('تفاصيل الشحن', 'Top-up details'),
      bottom: [
        WalletButton(
          label: tr('عندي مشكلة في الشحن', 'I have a problem with this top-up'),
          primary: false,
          onPressed: () => Navigator.of(context).pushNamed(AppRoutes.help),
        ),
      ],
      children: [
        const SizedBox(height: BunoSpace.s4),
        Text(tr('مبلغ الشحن', 'Top-up amount'), textAlign: TextAlign.center, style: BunoType.body.copyWith(color: BunoDark.text_secondary)),
        Center(child: WalletAmount('+${topup.amount}', size: 60, color: BunoColors.primary)),
        const SizedBox(height: BunoSpace.s2),
        WalletPill(tr('اتضاف لرصيدك', 'Added to your balance')),
        const SizedBox(height: BunoSpace.s5),
        WalletRows([
          (tr('الطريقة', 'Method'), topup.method.title),
          (tr('حوّلت على', 'Sent to'), topup.method.account),
          (tr('اتبعت', 'Sent'), walletDayTime(topup.sentAt)),
          if (reviewed != null) (tr('اتضاف', 'Added'), walletDayTime(reviewed)),
          (tr('رقم العملية', 'Transaction no.'), topup.id),
        ]),
        const SizedBox(height: BunoSpace.s3),
        BunoPressable(
          onTap: () => _view(context),
          semanticLabel: tr('عرض صورة الإيصال', 'View the receipt photo'),
          child: WalletCard(
            padding: const EdgeInsets.symmetric(horizontal: BunoSpace.s5, vertical: BunoSpace.s4),
            child: Row(
              children: [
                Expanded(child: Text(tr('صورة الإيصال', 'Receipt photo'), style: BunoType.body.copyWith(fontWeight: FontWeight.w600))),
                Text(tr('عرض', 'View'), style: BunoType.body.copyWith(color: BunoColors.primary)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The receipt photo, full screen and zoomable (a drawn receipt for the
/// seeded top-ups, which have no photo).
class ReceiptViewer extends StatelessWidget {
  const ReceiptViewer({super.key, required this.topup});

  final WalletTopup topup;

  @override
  Widget build(BuildContext context) {
    final image = topup.receipt;
    return Scaffold(
      backgroundColor: WalletCalm.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(WalletCalm.gutter, BunoSpace.s3, WalletCalm.gutter, BunoSpace.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WalletHeader(tr('صورة الإيصال', 'Receipt photo'), close: true),
              const SizedBox(height: BunoSpace.s4),
              Expanded(
                child: InteractiveViewer(
                  maxScale: 4,
                  child: Center(
                    child: image == null
                        ? LayoutBuilder(
                            builder: (context, c) {
                              final h = c.maxHeight * 0.85;
                              return ReceiptSketch(width: h * 0.6, height: h);
                            },
                          )
                        : Image.memory(image, fit: BoxFit.contain),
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
