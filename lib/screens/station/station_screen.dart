import 'package:flutter/material.dart';

import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_back_button.dart';
import '../../widgets/buno_text.dart';

/// Placeholder for /station (reference 03_station, not built yet). Shows the
/// code that was scanned or typed.
class StationScreen extends StatelessWidget {
  const StationScreen({super.key, this.code});

  /// Raw QR text or a typed `BUN-01` code.
  final String? code;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BunoDark.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Align(
                alignment: AlignmentDirectional.centerEnd,
                child: BunoBackButton(),
              ),
              const SizedBox(height: 16),
              Text('المحطة', style: BunoType.h1),
              const SizedBox(height: 4),
              if (code != null)
                BunoText(
                  code!,
                  maxLines: 2,
                  style: BunoType.title.copyWith(color: BunoColors.primary),
                ),
              const SizedBox(height: 12),
              Text(
                'تفاصيل المحطة هتكون جاهزة في الخطوة الجاية.',
                style: BunoType.body.copyWith(color: BunoDark.text_secondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
