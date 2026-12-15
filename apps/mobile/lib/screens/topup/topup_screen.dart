import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_routes.dart';
import '../../data/mock_topup.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_pressable.dart';
import '../../widgets/buno_text.dart';
import '../auth/auth_scaffold.dart' show showBunoToast;
import '../wallet/wallet_parts.dart';

/// /topup (Buno-Wallet W2 / W2b): the amount with 50/100/200/500 pills,
/// Vodafone Cash or InstaPay, and the steps for the chosen method. "كمّل"
/// opens /topup/transfer with a [TopupRequest].
class TopupScreen extends StatefulWidget {
  const TopupScreen({super.key, this.amount, this.method = TopupMethod.vodafoneCash});

  /// Preselected amount (EGP), e.g. from the low-balance sheet; 100 if null.
  final int? amount;
  final TopupMethod method;

  @override
  State<TopupScreen> createState() => _TopupScreenState();
}

class _TopupScreenState extends State<TopupScreen> {
  late int _amount = widget.amount ?? 100;
  late TopupMethod _method = widget.method;

  void _continue() => Navigator.of(context).pushNamed(
        AppRoutes.topupTransfer,
        arguments: TopupRequest(amount: _amount, method: _method),
      );

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _method.account));
    if (mounted) showBunoToast(context, tr('اتنسخ', 'Copied'));
  }

  @override
  Widget build(BuildContext context) {
    return WalletScaffold(
      title: tr('اشحن المحفظة', 'Top up wallet'),
      bottom: [WalletButton(label: tr('كمّل', 'Continue'), onPressed: _continue)],
      children: [
        Text(tr('المبلغ', 'Amount'), textAlign: TextAlign.center, style: BunoType.body.copyWith(color: BunoDark.text_secondary)),
        Center(child: WalletAmount('$_amount', size: 72)),
        const SizedBox(height: BunoSpace.s5),
        Row(
          children: [
            for (final a in topupAmounts) ...[
              if (a != topupAmounts.first) const SizedBox(width: BunoSpace.s2),
              Expanded(child: _AmountPill(amount: a, selected: a == _amount, onTap: () => setState(() => _amount = a))),
            ],
          ],
        ),
        const SizedBox(height: BunoSpace.s6),
        Text(tr('هتدفع إزاي', 'How will you pay'), style: BunoType.body.copyWith(color: BunoDark.text_secondary)),
        const SizedBox(height: BunoSpace.s2),
        for (final m in TopupMethod.values) ...[
          if (m != TopupMethod.values.first) const SizedBox(height: BunoSpace.s3),
          _MethodRow(method: m, selected: m == _method, onTap: () => setState(() => _method = m)),
        ],
        const SizedBox(height: BunoSpace.s4),
        _Steps(amount: _amount, method: _method, onCopy: _copy),
      ],
    );
  }
}

class _AmountPill extends StatelessWidget {
  const _AmountPill({required this.amount, required this.selected, required this.onTap});

  final int amount;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: BunoPressable(
        onTap: onTap,
        semanticLabel: tr('$amount جنيه', '$amount EGP'),
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? BunoColors.primary : BunoDark.surface,
            borderRadius: BorderRadius.circular(BunoRadius.pill),
            border: Border.all(color: selected ? BunoColors.primary : WalletCalm.line),
          ),
          child: Text(
            '$amount',
            style: BunoType.number(BunoType.title).copyWith(
              fontWeight: FontWeight.w700,
              color: selected ? BunoDark.on_primary : BunoDark.text_primary,
            ),
          ),
        ),
      ),
    );
  }
}

class _MethodRow extends StatelessWidget {
  const _MethodRow({required this.method, required this.selected, required this.onTap});

  final TopupMethod method;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.of(context).disableAnimations ? Duration.zero : BunoMotion.fast;
    return Semantics(
      selected: selected,
      child: BunoPressable(
        onTap: onTap,
        semanticLabel: method.title,
        child: AnimatedContainer(
          duration: duration,
          padding: const EdgeInsets.symmetric(horizontal: BunoSpace.s4, vertical: BunoSpace.s4),
          decoration: BoxDecoration(
            color: BunoDark.surface,
            borderRadius: BorderRadius.circular(BunoRadius.xl),
            border: Border.all(
              color: selected ? BunoColors.primary : WalletCalm.line,
              width: selected ? BunoStroke.defaultWidth : BunoStroke.hairline,
            ),
          ),
          child: Row(
            children: [
              MethodTile(method),
              const SizedBox(width: BunoSpace.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(method.title, style: BunoType.title.copyWith(fontWeight: FontWeight.w700)),
                    Text(method.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: BunoType.bodySm.copyWith(color: BunoDark.text_secondary)),
                  ],
                ),
              ),
              const SizedBox(width: BunoSpace.s3),
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: selected ? BunoColors.primary : BunoDark.border, width: 2.5),
                ),
                child: selected
                    ? Container(
                        width: 11,
                        height: 11,
                        decoration: const BoxDecoration(color: BunoColors.primary, shape: BoxShape.circle),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "الخطوات": where to send it (with "نسخ"), what to upload, then review.
class _Steps extends StatelessWidget {
  const _Steps({required this.amount, required this.method, required this.onCopy});

  final int amount;
  final TopupMethod method;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final muted = BunoType.body.copyWith(color: BunoDark.text_secondary);
    Widget step(int n, Widget child) => Padding(
          padding: const EdgeInsets.only(top: BunoSpace.s3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 22,
                child: Text('$n', style: BunoType.number(BunoType.body).copyWith(color: BunoColors.primary, fontWeight: FontWeight.w600)),
              ),
              Expanded(child: child),
            ],
          ),
        );
    return WalletCard(
      padding: const EdgeInsets.all(BunoSpace.s5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr('الخطوات', 'Steps'), style: BunoType.title.copyWith(fontWeight: FontWeight.w700)),
          step(
            1,
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: BunoSpace.s1,
              children: [
                BunoText(method.transferTo(amount), style: muted),
                BunoText(method.account, style: BunoType.body),
                BunoPressable(
                  onTap: onCopy,
                  semanticLabel: tr('نسخ', 'Copy'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: BunoSpace.s1),
                    child: Text(tr('نسخ', 'Copy'), style: BunoType.body.copyWith(color: BunoColors.primary)),
                  ),
                ),
              ],
            ),
          ),
          step(2, Text(method.uploadStep, style: muted)),
          step(3, Text(tr('الرصيد هيتضاف بعد المراجعة', 'The balance is added after review'), style: muted)),
        ],
      ),
    );
  }
}
