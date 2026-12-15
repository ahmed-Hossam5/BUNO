import 'package:flutter/material.dart';

import '../../data/mock_rental.dart';
import '../../data/mock_search.dart';
import '../../data/mock_station_info.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_icon.dart';
import '../../widgets/buno_pressable.dart';
import '../../widgets/buno_text.dart';
import 'home_card.dart' show HomeCalm;
import 'home_state_bodies.dart' show shortStationName;

/// Pieces shared by the الرئيسية and الخريطة tabs (B2_Home, B2_Map): the
/// Data-driven bay strip and its legend, the walk chip, the walking route and the
/// drawn calm map.

/// One slot per bay, ready units first (green), then empty slots to return
/// to (blue, dashed), then units too low to rent (grey).
class BayStrip extends StatelessWidget {
  const BayStrip({super.key, required this.station, this.height = 22});

  final Station station;
  final double height;

  @override
  Widget build(BuildContext context) {
    final ready = station.readyCount, empty = station.emptyCount;
    final low = station.bays.length - ready - empty;
    final kinds = [
      for (var i = 0; i < ready; i++) _Bay.ready,
      for (var i = 0; i < empty; i++) _Bay.empty,
      for (var i = 0; i < low; i++) _Bay.low,
    ];
    return ExcludeSemantics(
      child: Row(
        children: [
          for (final (i, kind) in kinds.indexed) ...[
            if (i > 0) const SizedBox(width: 7),
            Expanded(
              child: SizedBox(
                height: height,
                child: switch (kind) {
                  _Bay.ready => const DecoratedBox(
                    decoration: BoxDecoration(
                      color: BunoColors.primary,
                      borderRadius: BorderRadius.all(Radius.circular(7)),
                    ),
                  ),
                  _Bay.empty => const CustomPaint(
                    painter: _DashedBox(HomeCalm.returnBlue),
                  ),
                  _Bay.low => const DecoratedBox(
                    decoration: BoxDecoration(
                      color: HomeCalm.bay,
                      borderRadius: BorderRadius.all(Radius.circular(7)),
                    ),
                  ),
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

enum _Bay { ready, empty, low }

class _DashedBox extends CustomPainter {
  const _DashedBox(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.6),
          const Radius.circular(7),
        ),
      );
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 7) {
        canvas.drawPath(metric.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBox old) => old.color != color;
}

/// "■ 4 جاهزين" on the start side, "▢ 2 فاضيين" on the end side.
class BayLegend extends StatelessWidget {
  const BayLegend({super.key, required this.station, this.forReturn = false});

  final Station station;

  /// "فاضيين للإرجاع" instead of "فاضيين".
  final bool forReturn;

  @override
  Widget build(BuildContext context) {
    final style = BunoType.bodySm.copyWith(color: BunoDark.text_secondary);
    final ready = station.readyCount, empty = station.emptyCount;
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Container(width: 8, height: 8, color: BunoColors.primary),
              const SizedBox(width: BunoSpace.s2),
              Flexible(
                child: BunoText(
                  tr('$ready جاهزين', '$ready ready'),
                  maxLines: 1,
                  style: style,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: BunoSpace.s3),
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            border: Border.all(color: HomeCalm.returnBlue, width: 1.2),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: BunoSpace.s2),
        BunoText(
          forReturn
              ? tr('$empty فاضيين للإرجاع', '$empty free to return')
              : tr('$empty فاضيين', '$empty free'),
          maxLines: 1,
          style: style,
        ),
      ],
    );
  }
}

/// "مفتوحة · 240 م": open in green (or the red "مقفولة دلوقتي"), then how far.
class OpenStatusLine extends StatelessWidget {
  const OpenStatusLine({super.key, required this.station, this.prefix});

  final Station station;

  /// Before the status, e.g. "أقرب محطة".
  final String? prefix;

  @override
  Widget build(BuildContext context) {
    final open = isStationOpen(station);
    final muted = BunoType.bodySm.copyWith(color: BunoDark.text_secondary);
    final meters = station.metersAway;
    return Row(
      children: [
        if (prefix != null)
          Flexible(child: BunoText('$prefix · ', maxLines: 1, style: muted)),
        BunoText(
          open ? tr('مفتوحة', 'Open') : tr('مقفولة دلوقتي', 'Closed now'),
          maxLines: 1,
          style: muted.copyWith(
            color: open ? BunoColors.primary : BunoColors.error,
            fontWeight: FontWeight.w500,
          ),
        ),
        if (prefix == null && meters != null)
          Flexible(
            child: BunoText(
              ' · ${distanceLabel(meters)}',
              maxLines: 1,
              style: muted,
            ),
          ),
      ],
    );
  }
}

/// "🚶 3 د" on the walking route.
class WalkChip extends StatelessWidget {
  const WalkChip({super.key, required this.minutes});

  final int minutes;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: BunoDark.surface,
        borderRadius: BorderRadius.circular(BunoRadius.pill),
        border: Border.all(color: HomeCalm.line, width: BunoStroke.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const BunoIcon(
            BunoIcons.walk,
            size: BunoSize.iconSm,
            color: BunoDark.text_secondary,
          ),
          const SizedBox(width: 6),
          BunoText(
            tr('$minutes د', '$minutes min'),
            style: BunoType.bodySm.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// The walking route from [from] (the user) to [to] (the station): up,
/// across on a diagonal, then up again, 4pt at 85% in [color].
class RoutePainter extends CustomPainter {
  const RoutePainter({
    required this.from,
    required this.to,
    required this.color,
  });

  final Offset from;
  final Offset to;
  final Color color;

  /// Where along the route its walk chip sits.
  static Offset chipAt(Offset from, Offset to) =>
      Offset.lerp(_bend1(from, to), _bend2(from, to), 0.5)!;

  static Offset _bend1(Offset a, Offset b) =>
      Offset(a.dx, a.dy + (b.dy - a.dy) * 0.35);
  static Offset _bend2(Offset a, Offset b) =>
      Offset(b.dx, a.dy + (b.dy - a.dy) * 0.62);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(from.dx, from.dy)
      ..lineTo(_bend1(from, to).dx, _bend1(from, to).dy)
      ..lineTo(_bend2(from, to).dx, _bend2(from, to).dy)
      ..lineTo(to.dx, to.dy);
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(RoutePainter old) =>
      old.from != from || old.to != to || old.color != color;
}

/// The calm map drawn locally (B2 references): city blocks, a park, the
/// river along the left, two main streets and a diagonal, faint street
/// names. Used when real tiles can't load and for home's preview.
class CalmMap extends StatelessWidget {
  const CalmMap({super.key, this.labels = true});

  /// Street and river names.
  final bool labels;

  static const ground = BunoCalmColors.ground;
  static const block = BunoCalmColors.marker;
  static const park = BunoCalmColors.park;
  static const river = BunoCalmColors.river;
  static const road = BunoCalmColors.road;
  static const roadMinor = BunoCalmColors.cardLine;
  static const label = BunoCalmColors.mapLabel;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      painter: _CalmMapPainter(
        labels: labels,
        street: tr('شارع التحرير', 'Tahrir St'),
        riverName: tr('النيل', 'Nile'),
      ),
      child: const SizedBox.expand(),
    ),
  );
}

class _CalmMapPainter extends CustomPainter {
  _CalmMapPainter({
    required this.labels,
    required this.street,
    required this.riverName,
  });

  final bool labels;
  final String street;
  final String riverName;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = CalmMap.ground);
    const cellW = 80.0, cellH = 110.0, gap = 18.0;
    final blockPaint = Paint()..color = CalmMap.block;
    final parkPaint = Paint()..color = CalmMap.park;
    var n = 0;
    for (var y = -40.0; y < size.height; y += cellH) {
      for (var x = 40.0; x < size.width; x += cellW) {
        final r = RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, cellW - gap, cellH - gap),
          const Radius.circular(6),
        );
        canvas.drawRRect(r, n++ == 5 ? parkPaint : blockPaint);
      }
    }
    // River on the left.
    final river = Path()
      ..moveTo(0, 0)
      ..lineTo(26, 0)
      ..quadraticBezierTo(44, size.height * 0.5, 30, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(river, Paint()..color = CalmMap.river);
    // Main streets.
    final mainY = size.height * 0.35, mainX = size.width * 0.6;
    final road = Paint()..color = CalmMap.road;
    canvas.drawRect(Rect.fromLTWH(0, mainY - 6, size.width, 12), road);
    canvas.drawRect(Rect.fromLTWH(mainX - 6, 0, 12, size.height), road);
    canvas.drawLine(
      Offset(size.width * 0.35, size.height),
      Offset(size.width, size.height * 0.45),
      Paint()
        ..color = CalmMap.roadMinor
        ..strokeWidth = 14,
    );
    if (!labels) return;
    _label(canvas, street, Offset(size.width * 0.78, mainY), 0);
    _label(canvas, riverName, Offset(14, size.height * 0.75), -1.5708);
  }

  void _label(Canvas canvas, String text, Offset at, double angle) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: BunoType.caption.copyWith(fontSize: 10, color: CalmMap.label),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(angle);
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CalmMapPainter old) =>
      old.labels != labels || old.street != street;
}

/// Round 44pt button on a card: the stations map with the walk to [station].
class DirectionsButton extends StatelessWidget {
  const DirectionsButton({
    super.key,
    required this.station,
    required this.onTap,
    this.label,
  });

  final Station station;
  final VoidCallback onTap;

  /// "اتجاهات" next to the glyph (home's card); a round button without.
  final String? label;

  @override
  Widget build(BuildContext context) {
    return BunoPressable(
      onTap: onTap,
      semanticLabel: tr(
        'الاتجاهات لـ${shortStationName(station.name)}',
        'Directions to ${shortStationName(station.name)}',
      ),
      child: Container(
        height: label == null ? 44 : 48,
        width: label == null ? 44 : null,
        padding: label == null
            ? null
            : const EdgeInsets.symmetric(horizontal: 20),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: BunoDark.elevated,
          borderRadius: BorderRadius.circular(BunoRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CustomPaint(
              size: Size.square(BunoSize.iconMd),
              painter: DirectionsGlyph(BunoDark.text_primary),
            ),
            if (label != null) ...[
              const SizedBox(width: 10),
              BunoText(
                label!,
                style: BunoType.body.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A turn sign: a diamond with a right-turn arrow inside.
class DirectionsGlyph extends CustomPainter {
  const DirectionsGlyph(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * s
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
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
        ..lineTo(9 * s, 11.5 * s)
        ..quadraticBezierTo(9 * s, 10 * s, 10.5 * s, 10 * s)
        ..lineTo(15 * s, 10 * s),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(13 * s, 8 * s)
        ..lineTo(15 * s, 10 * s)
        ..lineTo(13 * s, 12 * s),
      paint,
    );
  }

  @override
  bool shouldRepaint(DirectionsGlyph old) => old.color != color;
}
