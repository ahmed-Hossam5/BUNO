import 'package:flutter/material.dart';

import '../data/buno_demo.dart';
import '../l10n/buno_locale.dart';
import '../theme/buno_tokens.dart';
import '../theme/buno_tokens_ext.dart';
import 'buno_pressable.dart';

/// Quiet, consistently sized control for local demo actions.
class BunoDemoChip extends StatelessWidget {
  const BunoDemoChip({
    super.key,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) => BunoPressable(
    onTap: onTap,
    semanticLabel: '${tr('عرض تجريبي', 'Demo')}: $label',
    child: Container(
      constraints: const BoxConstraints(minHeight: BunoSize.touchMin),
      padding: const EdgeInsets.symmetric(horizontal: BunoSpace.s3),
      decoration: BoxDecoration(
        color: selected ? BunoColors.primary_soft : BunoDark.surface,
        border: Border.all(
          color: selected ? BunoColors.primary : BunoDark.border,
        ),
        borderRadius: BorderRadius.circular(BunoRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            tr('تجربة', 'Demo'),
            style: BunoType.caption.copyWith(color: BunoColors.primary),
          ),
          const SizedBox(width: BunoSpace.s2),
          Text(
            label,
            style: BunoType.bodySm.copyWith(color: BunoDark.text_secondary),
          ),
        ],
      ),
    ),
  );
}

class BunoDemoOnly extends StatelessWidget {
  const BunoDemoOnly({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: BunoDemo.showControls,
    builder: (context, show, _) => show ? child : const SizedBox.shrink(),
  );
}
