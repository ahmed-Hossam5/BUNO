import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_rental.dart';
import '../../data/mock_settings.dart';
import '../../data/mock_sos.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_back_button.dart';
import '../../widgets/buno_buttons.dart';
import '../../widgets/buno_info_row.dart';
import '../../widgets/buno_text.dart';
import '../wallet/insufficient_balance_sheet.dart';
import '../../l10n/buno_locale.dart';

export '../wallet/insufficient_balance_sheet.dart'
    show LowBalanceSheet, showLowBalanceSheet;

/// /confirm (reference 04_confirm): the chosen unit's charge and the price
/// rows. The CTA opens /verifying (which unlocks the bay), or shows the
/// low-balance sheet (05) when the wallet is below [mockMinBalance], unless
/// a friend paid the first hour («إلحقني», [SosSession.firstHourPaidBy]).
class ConfirmScreen extends StatefulWidget {
  const ConfirmScreen({
    super.key,
    required this.station,
    required this.bayIndex,
  });

  final Station station;
  final int bayIndex;

  @override
  State<ConfirmScreen> createState() => _ConfirmScreenState();
}

class _ConfirmScreenState extends State<ConfirmScreen> {
  bool _submitting = false;

  void _unlock() {
    if (_submitting) return;
    if (MockSettings.simulateOffline.value) {
      Navigator.of(context).pushNamed(AppRoutes.offline);
      return;
    }
    final paidBy = sosSession.firstHourPaidBy;
    if (paidBy == null && rentalSession.balance < mockMinBalance) {
      showLowBalanceSheet(context);
      return;
    }
    // Same rule as [RentalSession.unlock]: no second rental while one is
    // open. Returning goes through /return → /station, not here.
    final state = rentalSession.state;
    if (state != RentalState.idle &&
        state != RentalState.returned &&
        state != RentalState.kept) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'عندك إيجار شغّال بالفعل',
                'You already have an active rental',
              ),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    setState(() => _submitting = true);
    sosSession.useFirstHour();
    Navigator.of(context)
        .pushNamed(
          AppRoutes.verifying,
          arguments: (widget.station, widget.bayIndex),
        )
        .whenComplete(() {
          if (mounted) setState(() => _submitting = false);
        });
  }

  @override
  Widget build(BuildContext context) {
    final charge = widget.station.bays[widget.bayIndex];
    final paidBy = sosSession.firstHourPaidBy;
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
                  Text(
                    tr('قبل ما تاخد', 'Before you take it'),
                    style: BunoType.title,
                  ),
                  const Align(
                    alignment: AlignmentDirectional.centerStart,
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
                        tr('هتاخد وحدة شحنها', "You'll take a unit charged to"),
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
                        tr(
                          'من ${widget.station.name} · خانة ${widget.bayIndex + 1}',
                          'From ${widget.station.name} · bay ${widget.bayIndex + 1}',
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: BunoType.bodySm.copyWith(
                          color: BunoDark.text_secondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (paidBy != null) ...[
                        const SizedBox(height: BunoSpace.s3),
                        Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: BunoSpace.s4,
                              vertical: BunoSpace.s2,
                            ),
                            decoration: BoxDecoration(
                              color: BunoColors.primary_soft,
                              borderRadius: BorderRadius.circular(
                                BunoRadius.pill,
                              ),
                            ),
                            child: BunoText(
                              tr(
                                'الساعة الأولى مدفوعة من ${paidBy.name}',
                                'First hour paid by ${paidBy.name}',
                              ),
                              textAlign: TextAlign.center,
                              style: BunoType.bodySm.copyWith(
                                fontWeight: FontWeight.w600,
                                color: BunoColors.primary,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: BunoSpace.s6),
                      BunoInfoRow(
                        tr('أول ساعة', 'First hour'),
                        tr('[السعر]', '[Price]'),
                        divider: true,
                      ),
                      BunoInfoRow(
                        tr('بعدها', 'After that'),
                        tr('[السعر] / دقيقة', '[Price] / min'),
                        divider: true,
                      ),
                      BunoInfoRow(
                        tr('أقصى حاجة في اليوم', 'Daily maximum'),
                        tr('[السقف اليومي]', '[Daily cap]'),
                        divider: true,
                      ),
                      BunoInfoRow(
                        tr(
                          'لو مرجعتهاش في 24 ساعة',
                          "If not returned within 24 hours",
                        ),
                        tr('[رسوم عدم الإرجاع]', '[Non-return fee]'),
                      ),
                    ],
                  ),
                ),
              ),
              BunoPrimaryButton(
                label: tr('تمام، افتح الخانة', 'OK, open the bay'),
                loading: _submitting,
                onPressed: charge == null || _submitting ? null : _unlock,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
