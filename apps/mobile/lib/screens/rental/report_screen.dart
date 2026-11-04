import 'package:flutter/material.dart';

import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_buttons.dart';
import '../../widgets/buno_icon.dart';
import '../../widgets/buno_lottie_icon.dart';
import '../../widgets/buno_pressable.dart';
import '../../widgets/buno_title_bar.dart';

/// /report (reference 09_report): pick what went wrong, send, and go back
/// with a confirmation snackbar. Nothing is sent anywhere yet.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  static const problems = [
    (
      title: 'مش بيشحن',
      detail: 'متوصل بس النسبة مش بتزيد',
      icon: BunoIcons.charging,
      lottie: null,
    ),
    (
      title: 'سخن أو مكسور',
      detail: 'متستخدموش وبلّغ فورًا',
      icon: null,
      lottie: 'temperature',
    ),
    (
      title: 'ضاع مني',
      detail: 'هنكلمك قبل أي رسوم',
      icon: null,
      lottie: 'search',
    ),
    (
      title: 'المحطة مش بتستلم',
      detail: 'الخانة مش بتقفل أو مطفية',
      icon: BunoIcons.lock,
      lottie: null,
    ),
  ];

  static const sentMessage = 'البلاغ وصل، هنكلمك قريب';

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  int? _selected;

  void _send() {
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(ReportScreen.sentMessage),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BunoDark.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const BunoTitleBar('فيه مشكلة؟'),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: BunoSpace.s5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, p) in ReportScreen.problems.indexed) ...[
                        if (i > 0) const SizedBox(height: BunoSpace.s3),
                        _ProblemTile(
                          title: p.title,
                          detail: p.detail,
                          icon: p.icon,
                          lottie: p.lottie,
                          selected: i == _selected,
                          onTap: () => setState(() => _selected = i),
                        ),
                      ],
                      const SizedBox(height: BunoSpace.s4),
                      Row(
                        children: [
                          const BunoIcon(
                            BunoIcons.check,
                            size: BunoSize.iconSm,
                            color: BunoColors.primary,
                          ),
                          const SizedBox(width: BunoSpace.s2),
                          Expanded(
                            child: Text(
                              'العداد وقف من لحظة البلاغ.',
                              style: BunoType.bodySm.copyWith(
                                color: BunoColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              BunoPrimaryButton(
                label: 'ابعت البلاغ',
                onPressed: _selected == null ? null : _send,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProblemTile extends StatelessWidget {
  const _ProblemTile({
    required this.title,
    required this.detail,
    required this.icon,
    required this.lottie,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String detail;
  final BunoIcons? icon;

  /// Animated icon name, used when [icon] is null.
  final String? lottie;
  final bool selected;
  final VoidCallback onTap;

  static const _badge = 44.0;

  @override
  Widget build(BuildContext context) {
    final colour = selected ? BunoColors.primary : BunoDark.text_primary;
    return BunoPressable(
      onTap: onTap,
      semanticLabel: selected ? '$title، مختار' : title,
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: MediaQuery.of(context).disableAnimations
              ? Duration.zero
              : BunoMotion.fast,
          padding: const EdgeInsets.all(BunoSpace.s4),
          decoration: BoxDecoration(
            color: BunoDark.card,
            borderRadius: BorderRadius.circular(BunoRadius.lg),
            border: Border.all(
              color: selected ? BunoColors.primary : BunoDark.card,
              width: BunoStroke.defaultWidth,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: BunoType.body.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      detail,
                      style: BunoType.caption.copyWith(
                        color: BunoDark.text_secondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: BunoSpace.s3),
              Container(
                width: _badge,
                height: _badge,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected
                      ? BunoColors.primary_soft
                      : BunoDark.background,
                  borderRadius: BorderRadius.circular(BunoRadius.md),
                ),
                child: icon != null
                    ? BunoIcon(icon!, color: colour)
                    : BunoLottieIcon(
                        name: lottie!,
                        color: colour,
                        playKey: selected ? true : null,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
