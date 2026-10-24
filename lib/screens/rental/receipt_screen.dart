import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_rental.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_buttons.dart';
import '../../widgets/buno_info_row.dart';
import '../../widgets/buno_lottie_icon.dart';
import '../../widgets/buno_pressable.dart';
import '../../widgets/buno_title_bar.dart';
import 'active_rental_screen.dart' show spokenDuration;

/// /receipt (reference 12_receipt): what was paid, where from and to, how
/// long, a 1–5 star rating, and a PDF button (not built yet). "تمام" ends
/// the session and goes home.
class ReceiptScreen extends StatefulWidget {
  const ReceiptScreen({super.key});

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  static const _pdfWidth = 112.0;

  int _rating = 0;

  void _done() {
    if (rentalSession.state != RentalState.active) rentalSession.reset();
    AppRoutes.enterApp(context);
  }

  void _pdf() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
        content: Text('ملف الـ PDF هيكون جاهز قريب'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final duration = rentalSession.duration;
    final secondary = BunoType.bodySm.copyWith(color: BunoDark.text_secondary, fontWeight: FontWeight.w600);
    return Scaffold(
      backgroundColor: BunoDark.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const BunoTitleBar('الإيصال'),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: BunoSpace.s5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('اتدفع', textAlign: TextAlign.center, style: secondary),
                      Text('[السعر]', textAlign: TextAlign.center, style: BunoType.display),
                      Text('من المحفظة', textAlign: TextAlign.center, style: secondary),
                      const SizedBox(height: BunoSpace.s4),
                      BunoInfoRow('خدته من', rentalSession.station?.name ?? '[اسم المكان]', divider: true),
                      BunoInfoRow('رجّعته في', rentalSession.returnStation?.name ?? '[اسم المكان]', divider: true),
                      BunoInfoRow(
                        'المدة',
                        duration == null ? '[المدة]' : spokenDuration(duration, zero: 'أقل من دقيقة'),
                        divider: true,
                      ),
                      const BunoInfoRow('أول ساعة', '[السعر]', divider: true),
                      const BunoInfoRow('الدقايق الزيادة', '[السعر]'),
                      const SizedBox(height: BunoSpace.s5),
                      Text('قيّم الرحلة', textAlign: TextAlign.center, style: secondary),
                      const SizedBox(height: BunoSpace.s2),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var n = 1; n <= 5; n++)
                            _Star(
                              value: n,
                              filled: n <= _rating,
                              playKey: n <= _rating ? _rating : null,
                              onTap: () => setState(() => _rating = n),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(child: BunoPrimaryButton(label: 'تمام', onPressed: _done)),
                  const SizedBox(width: BunoSpace.s3),
                  SizedBox(
                    width: _pdfWidth,
                    child: BunoSecondaryButton(
                      label: 'PDF',
                      height: BunoSize.buttonLg,
                      labelWeight: FontWeight.w700,
                      leading: const BunoLottieIcon(
                        name: 'download',
                        size: BunoSize.iconSm,
                        color: BunoDark.text_primary,
                      ),
                      onPressed: _pdf,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Star extends StatelessWidget {
  const _Star({required this.value, required this.filled, required this.playKey, required this.onTap});

  final int value;
  final bool filled;
  final Object? playKey;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return BunoPressable(
      onTap: onTap,
      semanticLabel: filled ? '$value من 5، متقيّم' : '$value من 5',
      child: SizedBox.square(
        dimension: BunoSize.buttonMd,
        child: Center(
          child: BunoLottieIcon(
            name: 'star',
            size: BunoSize.iconLg,
            color: filled ? BunoColors.primary : BunoDark.text_disabled,
            playKey: playKey,
          ),
        ),
      ),
    );
  }
}
