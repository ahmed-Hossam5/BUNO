import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_rental.dart';
import '../../data/mock_sos.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_buttons.dart';
import '../../widgets/buno_info_row.dart';
import '../../widgets/buno_logo.dart';
import '../../widgets/buno_status_pill.dart';
import '../../widgets/buno_text.dart';
import '../../widgets/buno_text_link.dart';
import '../station/confirm_screen.dart' show showLowBalanceSheet;
import 'sos_avatar.dart';

/// /sos/help (reference 51): the friend's side of «إلحقني». "ادفعله بونو"
/// takes the first hour ([mockMinBalance], shown as `[سعر أول ساعة]`) from
/// the wallet, or shows the low-balance sheet when it isn't enough.
class SosHelpScreen extends StatelessWidget {
  const SosHelpScreen({super.key});

  static void _leave(BuildContext context) {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      nav.pushReplacementNamed(AppRoutes.home);
    }
  }

  void _pay(BuildContext context) {
    if (rentalSession.balance < mockMinBalance) {
      showLowBalanceSheet(context, askFriend: false);
      return;
    }
    rentalSession.balance -= mockMinBalance;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
        content: Text('دفعت لـ$mockSosAsker أول ساعة. هيوصله إشعار.'),
        behavior: SnackBarBehavior.floating,
      ));
    _leave(context);
  }

  @override
  Widget build(BuildContext context) {
    final secondary = BunoType.bodySm.copyWith(fontWeight: FontWeight.w600, color: BunoDark.text_secondary);
    return Scaffold(
      backgroundColor: BunoDark.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  BunoLogo(height: 32, glow: false),
                  BunoStatusPill('إلحقني', color: BunoColors.error),
                ],
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: BunoSpace.s6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: SizedBox(
                          width: 120,
                          height: 132,
                          child: Stack(
                            alignment: Alignment.topCenter,
                            children: [
                              SosAvatar(String.fromCharCode(mockSosAsker.runes.first), size: 120),
                              Positioned(
                                bottom: 0,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: BunoSpace.s3),
                                  decoration: BoxDecoration(
                                    color: BunoColors.error,
                                    borderRadius: BorderRadius.circular(BunoRadius.pill),
                                  ),
                                  child: BunoText(
                                    '$mockSosAskerCharge%',
                                    style: BunoType.bodySm.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: BunoDark.on_primary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: BunoSpace.s4),
                      BunoText(
                        '$mockSosAsker بيقولك\n«إلحقني»',
                        textAlign: TextAlign.center,
                        style: BunoType.h1,
                      ),
                      const SizedBox(height: BunoSpace.s3),
                      BunoText(
                        'موبايله على $mockSosAskerCharge% وواقف عند [اسم المكان]. '
                        'ادفعله أول ساعة وهو ياخد الباور بانك.',
                        textAlign: TextAlign.center,
                        style: secondary,
                      ),
                      const SizedBox(height: BunoSpace.s5),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: BunoSpace.s4),
                        decoration: BoxDecoration(
                          color: BunoDark.card,
                          borderRadius: BorderRadius.circular(BunoRadius.lg),
                          border: Border.all(color: BunoDark.border),
                        ),
                        child: const Column(
                          children: [
                            BunoInfoRow('هتدفع', '[سعر أول ساعة]', divider: true),
                            BunoInfoRow('بعد الساعة', 'على حسابه هو'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              BunoPrimaryButton(label: 'ادفعله بونو', onPressed: () => _pay(context)),
              const SizedBox(height: BunoSpace.s2),
              BunoTextLink('مش دلوقتي', onTap: () => _leave(context)),
            ],
          ),
        ),
      ),
    );
  }
}
