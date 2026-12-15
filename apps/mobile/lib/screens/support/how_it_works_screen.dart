import 'package:flutter/material.dart';

import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_buttons.dart';
import '../../widgets/buno_text.dart';
import '../home/home_card.dart' show HomeCalm;
import 'support_scaffold.dart';

/// One step on /how-it-works.
class HowItWorksStep {
  const HowItWorksStep(this._title, this._body);

  final Tr _title;
  final Tr _body;

  String get title => _title.text;
  String get body => _body.text;
}

/// /how-it-works (reference 109), from the stations list's "?" and
/// /profile → Help: the four steps on one screen, no carousel.
class HowItWorksScreen extends StatelessWidget {
  const HowItWorksScreen({super.key});

  static const steps = [
    HowItWorksStep(
      Tr('دوّر على محطة', 'Find a station'),
      Tr('افتح الخريطة وشوف أقرب محطة فيها بونو جاهز.', 'Open the map and see the nearest station with a Buno ready.'),
    ),
    HowItWorksStep(
      Tr('امسح الكود', 'Scan'),
      Tr('امسح كود المحطة، الخانة هتفتح وتطلّعلك بونو.', "Scan the station's code; a bay opens and hands you a Buno."),
    ),
    HowItWorksStep(
      Tr('اشحن وانت ماشي', 'Charge on the move'),
      Tr('وصّل موبايلك وكمّل يومك، البونو معاك.', 'Plug in your phone and carry on with your day.'),
    ),
    HowItWorksStep(
      Tr('رجّعه في أي محطة', 'Return anywhere'),
      Tr('حطّه في أي خانة فاضية في أي محطة، والرحلة بتخلص لوحدها.', 'Put it in any free bay at any station; the rental ends by itself.'),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return SupportScaffold(
      buttons: [
        BunoPrimaryButton(label: tr('فهمت', 'Got it'), onPressed: () => Navigator.of(context).maybePop()),
      ],
      children: [
        BunoText(tr('إزاي بونو بيشتغل', 'How Buno works'), style: BunoType.h1),
        const SizedBox(height: BunoSpace.s2),
        BunoText(
          tr('أربع خطوات بس، من غير ما تقف تشحن.', "Four steps, and you never stop to charge."),
          style: BunoType.body.copyWith(color: BunoDark.text_secondary),
        ),
        const SizedBox(height: BunoSpace.s5),
        for (final (i, step) in steps.indexed) ...[
          if (i > 0) const SizedBox(height: BunoSpace.s3),
          _Step(number: i + 1, step: step),
        ],
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.step});

  final int number;
  final HowItWorksStep step;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(BunoSpace.s4),
      decoration: BoxDecoration(
        color: BunoDark.surface,
        borderRadius: BorderRadius.circular(BunoRadius.xxl),
        border: Border.all(color: HomeCalm.cardLine, width: BunoStroke.hairline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: HomeCalm.line, width: BunoStroke.hairline),
            ),
            child: BunoText('$number', style: BunoType.title.copyWith(fontWeight: FontWeight.w700, color: BunoColors.primary)),
          ),
          const SizedBox(width: BunoSpace.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BunoText(step.title, style: BunoType.title.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: BunoSpace.s1),
                BunoText(step.body, maxLines: 3, style: BunoType.bodySm.copyWith(color: BunoDark.text_secondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
