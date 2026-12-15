import 'package:flutter/widgets.dart';

import '../theme/buno_tokens.dart';
import '../theme/buno_tokens_ext.dart';
import 'buno_icon.dart';
import 'buno_lottie_icon.dart';

/// The raised scan button in the middle of the nav.
class BunoNavScan {
  const BunoNavScan({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;
}

class BunoNavItem {
  const BunoNavItem({required this.icon, required this.label});

  final BunoIcons icon;
  final String label;
}

/// Bottom navigation (components.md): 72 high, up to 4 items, icon 22 +
/// label, active item in `--color-primary`, 1px top border, safe-area
/// padding added below. With [scan], a raised 66pt green scan circle (6pt
/// black ring, label under it) sits in the middle, rising [scanOverhang]
/// above the bar; the area beside it stays see-through.
class BunoBottomNav extends StatelessWidget {
  const BunoBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelected,
    this.scan,
  });

  final List<BunoNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelected;
  final BunoNavScan? scan;

  /// How far the scan circle rises above the bar.
  static const scanOverhang = 34.0;

  static const _scanSize = 66.0;
  static const _scanRing = 6.0;

  @override
  Widget build(BuildContext context) {
    final scan = this.scan;
    if (scan == null) return _bar(context, items);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    const outer = _scanSize + 2 * _scanRing;
    final half = items.length ~/ 2;
    return SizedBox(
      height: scanOverhang + BunoSize.bottomNav + bottomInset,
      child: Stack(
        children: [
          Positioned(
            top: scanOverhang,
            left: 0,
            right: 0,
            bottom: 0,
            child: _bar(context, [...items.sublist(0, half), null, ...items.sublist(half)]),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Center(
              child: Semantics(
                button: true,
                label: scan.label,
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: scan.onTap,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: outer,
                        height: outer,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: BunoDark.background),
                        child: Container(
                          width: _scanSize,
                          height: _scanSize,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(shape: BoxShape.circle, color: BunoColors.primary),
                          child: const BunoIcon(BunoIcons.scan, size: BunoSize.iconLg, color: BunoDark.on_primary),
                        ),
                      ),
                      Text(
                        scan.label,
                        style: BunoType.caption.copyWith(
                          fontSize: 11,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                          color: BunoColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The bar; a null slot is left empty for the scan circle.
  Widget _bar(BuildContext context, List<BunoNavItem?> slots) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    var next = 0;
    final numbered = [for (final item in slots) (item, item == null ? -1 : next++)];
    return Container(
      decoration: const BoxDecoration(
        color: BunoDark.background,
        border: Border(
          top: BorderSide(color: BunoDark.border, width: BunoStroke.hairline),
        ),
      ),
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SizedBox(
        height: BunoSize.bottomNav,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (final (item, i) in numbered)
                Expanded(
                  child: item == null
                      ? const SizedBox()
                      : _NavButton(
                          item: item,
                          selected: i == currentIndex,
                          onTap: () => onSelected(i),
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final BunoNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? BunoColors.primary : BunoDark.text_secondary;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _NavIcon(icon: item.icon, selected: selected, color: color),
            const SizedBox(height: 5),
            AnimatedDefaultTextStyle(
              duration: BunoMotion.fast,
              style: BunoType.caption.copyWith(
                fontSize: 11,
                height: 1.2,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: color,
              ),
              child: Text(item.label),
            ),
          ],
        ),
      ),
    );
  }
}

/// Animated assets in assets/lottie/ for the tab icons that have one.
const _navLottie = {
  BunoIcons.home: 'nav_home',
  BunoIcons.history: 'clock',
  BunoIcons.location: 'nav_map',
  BunoIcons.map: 'nav_map',
  BunoIcons.wallet: 'nav_wallet',
  BunoIcons.profile: 'nav_user',
};

/// Static [BunoIcon] while unselected, its Lottie animation while selected.
///
/// The Lottie icon stays mounted (hidden, tickers off) while the tab is
/// unselected and gets a playKey only while selected, so it plays once when
/// the tab becomes selected, and also when a nav is first built with the tab
/// already selected (each screen builds its own nav).
class _NavIcon extends StatelessWidget {
  const _NavIcon({
    required this.icon,
    required this.selected,
    required this.color,
  });

  final BunoIcons icon;
  final bool selected;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final lottie = _navLottie[icon];
    if (lottie == null) return BunoIcon(icon, color: color);
    return SizedBox.square(
      dimension: BunoSize.iconMd,
      child: Stack(
        children: [
          Visibility(
            visible: selected,
            maintainState: true,
            child: BunoLottieIcon(
              name: lottie,
              playKey: selected ? true : null,
            ),
          ),
          if (!selected) BunoIcon(icon, color: color),
        ],
      ),
    );
  }
}
