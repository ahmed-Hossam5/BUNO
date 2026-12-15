import 'package:flutter/widgets.dart';

import '../../data/phone_battery.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_icon.dart';
import '../../widgets/buno_logo.dart';
import '../../widgets/buno_pressable.dart';
import 'home_card.dart' show HomeCalm;

/// Logo on the start side (right in RTL), the phone battery pill on the end
/// side, and under them the search field that opens /search.
class HomeTopBar extends StatelessWidget {
  const HomeTopBar({
    super.key,
    required this.battery,
    this.onSearch,
    this.onLogoLongPress,
    this.onNotifications,
    this.unread = false,
  });

  /// The phone's live battery reading.
  final BatteryReading battery;

  /// Opens the full-screen search (reference 107).
  final VoidCallback? onSearch;

  /// Debug builds only: flips home between taking and returning.
  final VoidCallback? onLogoLongPress;

  /// Opens /notifications; the bell shows a green dot when [unread].
  final VoidCallback? onNotifications;
  final bool unread;

  /// Logo box height (the wordmark ink comes out about 75pt wide).
  static const _logoHeight = 34.0;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    // Pull the SVG's built-in end padding out so the ring sits on the edge.
    final logoNudge = BunoLogo.inkEndInset * _logoHeight / 120;
    Widget logo = Transform.translate(
      offset: Offset(rtl ? logoNudge : -logoNudge, 0),
      child: const BunoLogo(height: _logoHeight, glow: false),
    );
    if (onLogoLongPress != null) {
      logo = GestureDetector(onLongPress: onLogoLongPress, behavior: HitTestBehavior.opaque, child: logo);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: BunoSize.touchMin,
          child: Row(
            children: [
              logo,
              const Spacer(),
              if (onNotifications != null) ...[
                HomeBellButton(unread: unread, onTap: onNotifications!),
                const SizedBox(width: BunoSpace.s2),
              ],
              HomeBatteryPill(reading: battery),
            ],
          ),
        ),
        const SizedBox(height: BunoSpace.s3),
        _SearchButton(onTap: onSearch ?? () {}),
      ],
    );
  }
}

/// Round bell next to the battery pill, with a green dot while anything
/// on /notifications is unread.
class HomeBellButton extends StatelessWidget {
  const HomeBellButton({super.key, required this.unread, required this.onTap});

  final bool unread;
  final VoidCallback onTap;

  static const _size = 36.0;
  static const _dot = 9.0;

  @override
  Widget build(BuildContext context) {
    return BunoPressable(
      onTap: onTap,
      semanticLabel: unread
          ? tr('الإشعارات، فيه جديد', 'Notifications, new items')
          : tr('الإشعارات', 'Notifications'),
      child: SizedBox.square(
        dimension: BunoSize.touchMin,
        child: Center(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: _size,
                height: _size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: BunoDark.surface,
                  border: Border.all(color: HomeCalm.line, width: BunoStroke.hairline),
                ),
                child: const BunoIcon(BunoIcons.notifications, size: BunoSize.iconSm, color: BunoDark.text_primary),
              ),
              if (unread)
                PositionedDirectional(
                  top: 1,
                  end: 1,
                  child: Container(
                    width: _dot,
                    height: _dot,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: BunoColors.primary,
                      border: Border.all(color: BunoDark.surface, width: 1.5),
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

/// Looks like a search field; opens the search screen.
class _SearchButton extends StatelessWidget {
  const _SearchButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hint = tr('دوّر على محطة', 'Search for a station');
    return BunoPressable(
      onTap: onTap,
      semanticLabel: hint,
      child: Container(
        height: 50,
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: BunoDark.surface,
          borderRadius: BorderRadius.circular(25),
          border: Border.all(color: HomeCalm.line, width: BunoStroke.hairline),
        ),
        child: Row(
          children: [
            const BunoIcon(BunoIcons.search, color: BunoDark.text_secondary),
            const SizedBox(width: 10),
            Expanded(
              child: ExcludeSemantics(
                child: Text(
                  hint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BunoType.body.copyWith(color: BunoDark.text_secondary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The phone's live battery: green from 50%, amber from 20%, red below,
/// a bolt while charging, "--%" when unreadable.
class HomeBatteryPill extends StatelessWidget {
  const HomeBatteryPill({super.key, required this.reading});

  final BatteryReading reading;

  static Color colorFor(int? percent) => switch (percent) {
        null => BunoDark.text_secondary,
        >= 50 => BunoColors.primary,
        >= 20 => BunoColors.warning,
        _ => BunoColors.error,
      };

  @override
  Widget build(BuildContext context) {
    final percent = reading.percent;
    final color = colorFor(percent);
    final semantics = percent == null
        ? tr('شحن موبايلك مش معروف', "Your phone's charge is unknown")
        : reading.charging
            ? tr('شحن موبايلك $percent%، بيشحن', "Your phone's charge is $percent%, charging")
            : tr('شحن موبايلك $percent%', "Your phone's charge is $percent%");
    return Semantics(
      label: semantics,
      liveRegion: true,
      excludeSemantics: true,
      child: Container(
        height: 32,
        padding: const EdgeInsetsDirectional.only(start: 10, end: 12),
        decoration: BoxDecoration(
          color: BunoDark.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: HomeCalm.line, width: BunoStroke.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          // The phone glyph stays before the number in both directions.
          textDirection: TextDirection.ltr,
          children: [
            if (reading.charging)
              BunoIcon(BunoIcons.charging, size: BunoSize.iconSm, color: color)
            else
              // A small phone outline (the icon set has no phone).
              Container(
                width: 10,
                height: 16,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(3),
                  border: Border.all(color: color, width: 1.8),
                ),
              ),
            const SizedBox(width: 6),
            Text(
              percent == null ? '--%' : '$percent%',
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontFamily: BunoFonts.sora,
                fontWeight: FontWeight.w600,
                fontSize: 14,
                height: 1,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
