import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_wallet.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_text.dart';
import 'wallet_parts.dart';

/// /wallet/trip (Buno-Wallet W8): a rental paid from the wallet. Takes a
/// [WalletRental] as `arguments`.
class TripReceiptScreen extends StatelessWidget {
  const TripReceiptScreen({super.key, required this.rental});

  final WalletRental rental;

  /// Mock unit id until trips record which power bank was taken.
  static const mockPowerBank = 'PB-0417';

  @override
  Widget build(BuildContext context) {
    final trip = rental.trip;
    return WalletScaffold(
      title: tr('تفاصيل الرحلة', 'Trip details'),
      bottom: [
        WalletButton(
          label: tr('عندي مشكلة في الرحلة', 'I have a problem with this trip'),
          primary: false,
          onPressed: () => Navigator.of(context).pushNamed(AppRoutes.help),
        ),
      ],
      children: [
        const SizedBox(height: BunoSpace.s4),
        Text(tr('إجمالي الرحلة', 'Trip total'), textAlign: TextAlign.center, style: BunoType.body.copyWith(color: BunoDark.text_secondary)),
        BunoText(tr('[السعر]', '[Price]'), textAlign: TextAlign.center, style: BunoType.display.copyWith(fontSize: 52, height: 1.3)),
        const SizedBox(height: BunoSpace.s2),
        WalletPill(tr('اتخصم من المحفظة', 'Paid from the wallet')),
        const SizedBox(height: BunoSpace.s5),
        WalletRows([
          (tr('خدته من', 'Taken from'), trip.station.names.text),
          (tr('رجّعته في', 'Returned to'), trip.returnStation?.names.text ?? tr('اتحفظ معاك', 'Kept')),
          (tr('المدة', 'Duration'), walletDuration(trip.duration)),
          (tr('البداية', 'Start'), walletTime(trip.startedAt)),
          (tr('النهاية', 'End'), walletTime(trip.endedAt)),
          (tr('الباور بانك', 'Power bank'), mockPowerBank),
          (tr('رقم العملية', 'Transaction no.'), rental.id),
        ]),
      ],
    );
  }
}
