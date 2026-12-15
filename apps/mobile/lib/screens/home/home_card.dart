import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../data/mock_rental.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_buttons.dart';
import '../../widgets/buno_icon.dart';
import '../../widgets/buno_pressable.dart';
import '../../widgets/buno_text.dart';
import '../../widgets/buno_text_link.dart';
import 'home_state_bodies.dart' show shortStationName;

/// Home's calm palette (Home_Calm references). Only the shades no token
/// covers; the rest come from [BunoColors] / [BunoDark].
abstract final class HomeCalm {
  /// Return state accent: markers, the selected pill and the button.
  static const returnBlue = BunoCalmColors.returnBlue;

  /// Search field, battery pill and recenter button outline.
  static const line = BunoCalmColors.line;

  /// Card outline and its divider.
  static const cardLine = BunoCalmColors.cardLine;

  /// Station marker fill and outline.
  static const marker = BunoCalmColors.marker;
  static const markerLine = BunoCalmColors.markerLine;

  /// Map ground under the tiles.
  static const ground = BunoCalmColors.ground;

  /// A bay whose unit is too low to rent, on the bay strip.
  static const bay = BunoCalmColors.cardLine;

  /// Gap from the screen sides and the nav bar.
  static const gutter = 12.0;
}

/// The floating card over the map: 12pt from the sides, radius 28.
/// Reports its height so the map keeps the user above it.
class HomeCard extends StatelessWidget {
  const HomeCard({super.key, required this.child, required this.onHeight});

  final Widget child;
  final ValueChanged<double> onHeight;

  @override
  Widget build(BuildContext context) {
    return HomeSizeReporter(
      onSize: (s) => onHeight(s.height),
      child: Container(
        padding: const EdgeInsets.all(BunoSpace.s5),
        decoration: BoxDecoration(
          color: BunoDark.surface,
          borderRadius: BorderRadius.circular(BunoRadius.xxl),
          border: Border.all(
            color: HomeCalm.cardLine,
            width: BunoStroke.hairline,
          ),
        ),
        child: child,
      ),
    );
  }
}

/// State A, no rental (Home_Calm_1_Normal): the selected station, walk and
/// ready count, directions, and "امسح وخد بونو".
class HomeTakeBody extends StatelessWidget {
  const HomeTakeBody({
    super.key,
    required this.station,
    required this.onScan,
    required this.onDirections,
    this.reserve = false,
    this.onReserve,
    this.onAskFriend,
  });

  final Station station;
  final VoidCallback onScan;
  final VoidCallback onDirections;

  /// Phone below 20%: the button holds a unit instead of scanning.
  final bool reserve;
  final VoidCallback? onReserve;

  /// Phone low: «اطلب من صاحبك» under the button opens /sos.
  final VoidCallback? onAskFriend;

  @override
  Widget build(BuildContext context) {
    final line = BunoType.body.copyWith(fontSize: 15, height: 1.3);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BunoText(
                    station.name,
                    maxLines: 1,
                    style: BunoType.h3.copyWith(
                      fontSize: 20,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Flexible(
                        child: BunoText(
                          tr(
                            '${station.walkMinutes} د مشي · ',
                            '${station.walkMinutes} min walk · ',
                          ),
                          maxLines: 1,
                          style: line.copyWith(color: BunoDark.text_secondary),
                        ),
                      ),
                      BunoText(
                        tr(
                          '${station.readyCount} جاهزين',
                          '${station.readyCount} ready',
                        ),
                        maxLines: 1,
                        style: line.copyWith(
                          color: BunoColors.primary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: BunoSpace.s3),
            _DirectionsButton(onTap: onDirections, station: station),
          ],
        ),
        const SizedBox(height: 18),
        if (reserve)
          BunoPrimaryButton(
            label: tr('احجزلي وودّيني', 'Reserve and take me'),
            icon: BunoIcons.location,
            radius: 28,
            onPressed: onReserve,
          )
        else
          BunoPrimaryButton(
            label: tr('امسح وخد بونو', 'Scan & take Buno'),
            icon: BunoIcons.scan,
            radius: 28,
            onPressed: onScan,
          ),
        if (onAskFriend != null)
          BunoTextLink(
            tr('اطلب من صاحبك', 'Ask a friend'),
            onTap: onAskFriend!,
          ),
      ],
    );
  }
}

/// State B, renting (Home_Calm_2_Renting): the live timer, cost so far,
/// the nearest return spot and "امسح ورجّع", all in return blue.
class HomeReturnBody extends StatelessWidget {
  const HomeReturnBody({
    super.key,
    required this.elapsed,
    required this.station,
    required this.nearest,
    required this.onReturn,
  });

  final Duration elapsed;

  /// Where to return; null when no open station has a free slot.
  final Station? station;

  /// False when the user picked [station] on the map.
  final bool nearest;
  final VoidCallback onReturn;

  /// "24:10" (minutes:seconds), "1:04:10" past the hour.
  static String clock(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final s = two(d.inSeconds % 60);
    return d.inHours > 0
        ? '${d.inHours}:${two(d.inMinutes % 60)}:$s'
        : '${two(d.inMinutes)}:$s';
  }

  @override
  Widget build(BuildContext context) {
    final secondary = BunoType.body.copyWith(
      color: BunoDark.text_secondary,
      height: 1.3,
    );
    final back = station;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: BunoColors.primary,
                        ),
                      ),
                      const SizedBox(width: BunoSpace.s2),
                      Flexible(
                        child: BunoText(
                          tr('معاك بونو', 'You have Buno'),
                          maxLines: 1,
                          style: secondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: BunoSpace.s1),
                  Semantics(
                    label: tr(
                      'وقت الإيجار ${clock(elapsed)}',
                      'Rental time ${clock(elapsed)}',
                    ),
                    excludeSemantics: true,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        clock(elapsed),
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          fontFamily: BunoFonts.sora,
                          fontWeight: FontWeight.w600,
                          fontSize: 34,
                          height: 1.15,
                          color: BunoDark.text_primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: BunoSpace.s3),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                BunoText(
                  tr('التكلفة لحد دلوقتي', 'Cost so far'),
                  maxLines: 1,
                  style: secondary,
                ),
                const SizedBox(height: BunoSpace.s1),
                BunoText(
                  tr('[السعر]', '[Price]'),
                  style: BunoType.title.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: BunoSpace.s4),
        Container(height: 1, color: HomeCalm.cardLine),
        const SizedBox(height: BunoSpace.s4),
        if (back != null)
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: nearest
                      ? tr('أقرب مكان للإرجاع: ', 'Nearest return spot: ')
                      : tr('مكان الإرجاع: ', 'Return spot: '),
                ),
                TextSpan(
                  text: shortStationName(back.name),
                  style: const TextStyle(color: BunoDark.text_primary),
                ),
                TextSpan(text: ' · '),
                ..._numbered(
                  tr('${back.walkMinutes} د', '${back.walkMinutes} min'),
                  secondary,
                ),
                TextSpan(text: ' · '),
                ..._numbered(
                  tr(
                    '${back.emptyCount} أماكن فاضية',
                    '${back.emptyCount} free slots',
                  ),
                  secondary.copyWith(color: HomeCalm.returnBlue),
                ),
              ],
            ),
            maxLines: 2,
            style: secondary,
          )
        else
          BunoText(
            tr(
              'مفيش مكان فاضي للإرجاع دلوقتي',
              'No free return slot right now',
            ),
            maxLines: 2,
            style: secondary,
          ),
        const SizedBox(height: 18),
        BunoPrimaryButton(
          label: tr('امسح ورجّع', 'Scan & return'),
          icon: BunoIcons.scan,
          color: HomeCalm.returnBlue,
          radius: 28,
          onPressed: onReturn,
        ),
      ],
    );
  }

  /// [text] with its leading number isolated LTR in Sora, like [BunoText].
  static List<InlineSpan> _numbered(String text, TextStyle style) {
    final m = RegExp(r'^\d+').firstMatch(text);
    if (m == null) return [TextSpan(text: text, style: style)];
    return [
      TextSpan(text: '\u2066${m[0]}\u2069', style: BunoType.number(style)),
      TextSpan(text: text.substring(m.end), style: style),
    ];
  }
}

/// 50pt round button: the station on the stations map with the walk to it.
class _DirectionsButton extends StatelessWidget {
  const _DirectionsButton({required this.onTap, required this.station});

  final VoidCallback onTap;
  final Station station;

  @override
  Widget build(BuildContext context) {
    return BunoPressable(
      onTap: onTap,
      semanticLabel: tr(
        'الاتجاهات لـ${shortStationName(station.name)}',
        'Directions to ${shortStationName(station.name)}',
      ),
      child: Container(
        width: 50,
        height: 50,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: BunoDark.elevated,
        ),
        child: const CustomPaint(
          size: Size.square(BunoSize.iconMd),
          painter: _DirectionsGlyph(BunoDark.text_primary),
        ),
      ),
    );
  }
}

/// A turn sign: a diamond with a right-turn arrow inside.
class _DirectionsGlyph extends CustomPainter {
  const _DirectionsGlyph(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(12 * s, 2.5 * s)
        ..lineTo(21.5 * s, 12 * s)
        ..lineTo(12 * s, 21.5 * s)
        ..lineTo(2.5 * s, 12 * s)
        ..close(),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(9 * s, 15 * s)
        ..lineTo(9 * s, 12 * s)
        ..quadraticBezierTo(9 * s, 10.5 * s, 10.5 * s, 10.5 * s)
        ..lineTo(15 * s, 10.5 * s)
        ..moveTo(13 * s, 8.5 * s)
        ..lineTo(15 * s, 10.5 * s)
        ..lineTo(13 * s, 12.5 * s),
      paint,
    );
  }

  @override
  bool shouldRepaint(_DirectionsGlyph old) => old.color != color;
}

/// Calls [onSize] after a frame whenever its child's size changes.
class HomeSizeReporter extends SingleChildRenderObjectWidget {
  const HomeSizeReporter({
    super.key,
    required this.onSize,
    required super.child,
  });

  final ValueChanged<Size> onSize;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderHomeSizeReporter(onSize);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderHomeSizeReporter renderObject,
  ) => renderObject.onSize = onSize;
}

/// Render object of [HomeSizeReporter].
class RenderHomeSizeReporter extends RenderProxyBox {
  RenderHomeSizeReporter(this.onSize);

  ValueChanged<Size> onSize;
  Size? _last;

  @override
  void performLayout() {
    super.performLayout();
    if (size == _last) return;
    _last = size;
    final s = size;
    WidgetsBinding.instance.addPostFrameCallback((_) => onSize(s));
  }
}
