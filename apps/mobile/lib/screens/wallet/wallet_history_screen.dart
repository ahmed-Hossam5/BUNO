import 'package:flutter/material.dart';

import '../../data/mock_wallet.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_pressable.dart';
import 'wallet_parts.dart';

/// Filter chips on /wallet/history.
enum WalletFilter {
  all(Tr('الكل', 'All')),
  rentals(Tr('إيجار', 'Rentals')),
  topups(Tr('شحن', 'Top-ups'));

  const WalletFilter(this._label);
  final Tr _label;
  String get label => _label.text;

  bool keeps(WalletItem item) => switch (this) {
    all => true,
    rentals => item is WalletRental,
    topups => item is WalletTopupItem,
  };
}

/// /wallet/history (Buno-Wallet W7): every rental and top-up, filtered by
/// the chips and grouped into النهارده / الأسبوع ده / month.
class WalletHistoryScreen extends StatefulWidget {
  const WalletHistoryScreen({super.key});

  @override
  State<WalletHistoryScreen> createState() => _WalletHistoryScreenState();
}

class _WalletHistoryScreenState extends State<WalletHistoryScreen> {
  WalletFilter _filter = WalletFilter.all;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: walletStore,
      builder: (context, _) {
        final groups = <String, List<WalletItem>>{};
        for (final item in walletStore.items.where(_filter.keeps)) {
          (groups[walletGroup(item.at)] ??= []).add(item);
        }
        return WalletScaffold(
          title: tr('السجل', 'History'),
          children: [
            Row(
              children: [
                for (final f in WalletFilter.values) ...[
                  if (f != WalletFilter.values.first)
                    const SizedBox(width: BunoSpace.s2),
                  _FilterChip(
                    label: f.label,
                    selected: f == _filter,
                    onTap: () => setState(() => _filter = f),
                  ),
                ],
              ],
            ),
            if (groups.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: BunoSpace.s8),
                child: Text(
                  tr('مفيش عمليات هنا لسه', 'Nothing here yet'),
                  textAlign: TextAlign.center,
                  style: BunoType.body.copyWith(color: BunoDark.text_secondary),
                ),
              ),
            for (final MapEntry(key: label, value: items)
                in groups.entries) ...[
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  BunoSpace.s1,
                  BunoSpace.s5,
                  BunoSpace.s1,
                  BunoSpace.s2,
                ),
                child: Text(
                  label,
                  style: BunoType.body.copyWith(color: BunoDark.text_secondary),
                ),
              ),
              WalletItemList(items, history: true),
            ],
          ],
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: BunoPressable(
        onTap: onTap,
        semanticLabel: label,
        child: Container(
          height: BunoSize.touchMin,
          padding: const EdgeInsets.symmetric(horizontal: BunoSpace.s5),
          decoration: BoxDecoration(
            color: selected ? BunoColors.primary : BunoDark.surface,
            borderRadius: BorderRadius.circular(BunoRadius.pill),
            border: Border.all(
              color: selected ? BunoColors.primary : WalletCalm.line,
            ),
          ),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: BunoType.body.copyWith(
                fontWeight: FontWeight.w600,
                color: selected ? BunoDark.on_primary : BunoDark.text_primary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
