import 'package:flutter/widgets.dart';

import '../theme/buno_tokens_ext.dart';
import 'buno_back_button.dart';

/// Sub-screen header: [title] centred, back button at the end (as on
/// /release).
class BunoTitleBar extends StatelessWidget {
  const BunoTitleBar(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        const Align(alignment: AlignmentDirectional.centerEnd, child: BunoBackButton()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: BunoSize.buttonLg),
          child: Text(title, textAlign: TextAlign.center, maxLines: 1, style: BunoType.title),
        ),
      ],
    );
  }
}
