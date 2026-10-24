import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_rental.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_back_button.dart';
import '../../widgets/buno_buttons.dart';
import '../../widgets/buno_info_row.dart';
import '../../widgets/buno_pressable.dart';
import '../../widgets/buno_text.dart';

/// /confirm (reference 04_confirm): the chosen unit's charge and the price
/// rows. The CTA unlocks the bay and opens /unlocking, or shows the
/// low-balance sheet (05) when the wallet is below [mockMinBalance].
class ConfirmScreen extends StatelessWidget {
  const ConfirmScreen({super.key, required this.station, required this.bayIndex});

  final Station station;
  final int bayIndex;

  void _unlock(BuildContext context) {
    if (rentalSession.balance < mockMinBalance) {
      showLowBalanceSheet(context);
      return;
    }
    final state = rentalSession.state;
    if (state != RentalState.idle && state != RentalState.returned) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
          content: Text('عندك إيجار شغّال بالفعل'),
          behavior: SnackBarBehavior.floating,
        ));
      return;
    }
    unawaited(rentalSession.unlock(station, bayIndex));
    Navigator.of(context).pushNamed(AppRoutes.unlocking);
  }

  @override
  Widget build(BuildContext context) {
    final charge = station.bays[bayIndex];
    return Scaffold(
      backgroundColor: BunoDark.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  Text('قبل ما تاخد', style: BunoType.title),
                  const Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: BunoBackButton(),
                  ),
                ],
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: BunoSpace.s6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'هتاخد وحدة شحنها',
                        textAlign: TextAlign.center,
                        style: BunoType.bodySm.copyWith(
                          color: BunoDark.text_secondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: BunoText(
                          charge == null ? '—' : '$charge%',
                          style: BunoType.display.copyWith(
                            fontSize: 88,
                            height: 1.15,
                            color: BunoColors.primary,
                          ),
                        ),
                      ),
                      BunoText(
                        'من ${station.name} · خانة ${bayIndex + 1}',
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: BunoType.bodySm.copyWith(
                          color: BunoDark.text_secondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: BunoSpace.s6),
                      const BunoInfoRow('أول ساعة', '[السعر]', divider: true),
                      const BunoInfoRow('بعدها', '[السعر] / دقيقة', divider: true),
                      const BunoInfoRow('أقصى حاجة في اليوم', '[السقف اليومي]', divider: true),
                      const BunoInfoRow('لو مرجعتهاش في 24 ساعة', '[رسوم عدم الإرجاع]'),
                    ],
                  ),
                ),
              ),
              BunoPrimaryButton(
                label: 'تمام، افتح الخانة',
                onPressed: charge == null ? null : () => _unlock(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Low-balance bottom sheet (reference 05): balance vs first hour, 50/100/200
/// chips, and a top-up CTA that opens /topup with the chosen amount.
Future<void> showLowBalanceSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: BunoDark.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(BunoRadius.xxl)),
    ),
    builder: (_) => const LowBalanceSheet(),
  );
}

class LowBalanceSheet extends StatefulWidget {
  const LowBalanceSheet({super.key});

  static const amounts = [50, 100, 200];

  @override
  State<LowBalanceSheet> createState() => _LowBalanceSheetState();
}

class _LowBalanceSheetState extends State<LowBalanceSheet> {
  int _amount = 100;

  void _topUp() {
    final nav = Navigator.of(context);
    nav.pop();
    nav.pushNamed(AppRoutes.topup, arguments: _amount);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, BunoSpace.s3, 22, BunoSpace.s4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: BunoDark.border,
                  borderRadius: BorderRadius.circular(BunoRadius.pill),
                ),
              ),
            ),
            const SizedBox(height: BunoSpace.s5),
            Text('رصيدك مش مكفّي', style: BunoType.h2),
            Text(
              'محتاج يغطي أول ساعة على الأقل.',
              style: BunoType.bodySm.copyWith(color: BunoDark.text_secondary),
            ),
            const SizedBox(height: BunoSpace.s3),
            const BunoInfoRow('رصيدك', '[الرصيد]', divider: true),
            const BunoInfoRow('أول ساعة', '[السعر]'),
            const SizedBox(height: BunoSpace.s4),
            Row(
              children: [
                for (final a in LowBalanceSheet.amounts) ...[
                  if (a != LowBalanceSheet.amounts.first) const SizedBox(width: BunoSpace.s3),
                  Expanded(
                    child: _AmountChip(
                      amount: a,
                      selected: a == _amount,
                      onTap: () => setState(() => _amount = a),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: BunoSpace.s4),
            BunoPrimaryButton(label: 'اشحن $_amount', onPressed: _topUp),
            const SizedBox(height: BunoSpace.s3),
            Text(
              'مشترك؟ مش محتاج رصيد.',
              textAlign: TextAlign.center,
              style: BunoType.caption.copyWith(color: BunoDark.text_secondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _AmountChip extends StatelessWidget {
  const _AmountChip({required this.amount, required this.selected, required this.onTap});

  final int amount;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return BunoPressable(
      onTap: onTap,
      semanticLabel: '$amount',
      child: AnimatedContainer(
        duration: MediaQuery.of(context).disableAnimations ? Duration.zero : BunoMotion.fast,
        height: BunoSize.buttonLg,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? BunoColors.primary_soft : BunoDark.background,
          borderRadius: BorderRadius.circular(BunoRadius.md),
          border: Border.all(
            color: selected ? BunoColors.primary : BunoDark.border,
            width: selected ? BunoStroke.defaultWidth : BunoStroke.hairline,
          ),
        ),
        child: BunoText('$amount', style: BunoType.title),
      ),
    );
  }
}
