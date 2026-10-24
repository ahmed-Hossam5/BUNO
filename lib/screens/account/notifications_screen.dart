import 'package:flutter/material.dart';

import '../../data/mock_settings.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_lottie_icon.dart';
import '../../widgets/buno_text.dart';
import 'account_scaffold.dart';

/// Notifications (reference 20). Mock list; tapping a row marks it read.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _read = <int>{};

  static const _tints = {
    'clock': BunoColors.warning,
    'battery_low': BunoColors.primary,
    'heart': BunoColors.secondary,
  };

  @override
  Widget build(BuildContext context) {
    return AccountScaffold(
      title: 'الإشعارات',
      titleIcon: const BunoLottieIcon(name: 'bell', playKey: true, color: BunoDark.text_primary),
      children: [
        for (var i = 0; i < mockNotifications.length; i++) ...[
          if (i > 0) accountDivider,
          _NotificationRow(
            n: mockNotifications[i],
            tint: _tints[mockNotifications[i].lottie] ?? BunoColors.secondary,
            unread: mockNotifications[i].unread && !_read.contains(i),
            onTap: () => setState(() => _read.add(i)),
          ),
        ],
        accountDivider,
      ],
    );
  }
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({required this.n, required this.tint, required this.unread, required this.onTap});

  final BunoNotification n;
  final Color tint;
  final bool unread;
  final VoidCallback onTap;

  static const _dot = 8.0;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: unread ? 'غير مقروء' : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: BunoSpace.s4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: BunoSize.touchMin,
                height: BunoSize.touchMin,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: BunoDark.card,
                  borderRadius: BorderRadius.circular(BunoRadius.md),
                  border: Border.all(color: BunoDark.border),
                ),
                child: BunoLottieIcon(name: n.lottie, size: BunoSize.iconSm, playKey: unread, color: tint),
              ),
              const SizedBox(width: BunoSpace.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BunoText(n.title,
                        maxLines: 1,
                        style: BunoType.title.copyWith(fontSize: 16, fontWeight: FontWeight.w700, height: 1.3)),
                    BunoText(n.body,
                        maxLines: 2,
                        style: BunoType.bodySm.copyWith(height: 1.4, color: BunoDark.text_secondary)),
                  ],
                ),
              ),
              const SizedBox(width: BunoSpace.s2),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  BunoText(n.time, style: BunoType.caption.copyWith(color: BunoDark.text_secondary)),
                  const SizedBox(height: BunoSpace.s2),
                  Container(
                    width: _dot,
                    height: _dot,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: unread ? BunoColors.primary : Colors.transparent,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
