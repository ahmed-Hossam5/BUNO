import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_settings.dart';
import '../../data/phone_battery.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_icon.dart';
import '../../widgets/buno_lottie_icon.dart';
import '../../widgets/buno_pressable.dart';
import '../../widgets/buno_text.dart';
import '../auth/auth_scaffold.dart' show showBunoToast;
import 'account_scaffold.dart';

/// Settings (reference 21). Toggles live in [MockSettings] (memory only);
/// "تقليل الحركة" stops every BunoLottieIcon in the app.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _logout(BuildContext context) =>
      Navigator.of(context).pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: BunoDark.elevated,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(BunoRadius.xl)),
        title: Text('تمسح حسابك؟', style: BunoType.title),
        content: Text(
          'هتخسر رحلاتك ورصيدك ومش هتقدر ترجّعهم.',
          style: BunoType.bodySm.copyWith(color: BunoDark.text_secondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('لأ', style: BunoType.body.copyWith(color: BunoDark.text_primary)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('امسح', style: BunoType.body.copyWith(fontWeight: FontWeight.w700, color: BunoColors.error)),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    showBunoToast(context, 'اتمسح الحساب');
    _logout(context);
  }

  @override
  Widget build(BuildContext context) {
    return AccountScaffold(
      title: 'الإعدادات',
      children: [
        _ToggleRow(lottie: 'bell', label: 'تذكير قبل الساعة الجاية', value: MockSettings.hourReminder),
        accountDivider,
        _ToggleRow(lottie: 'battery_low', label: 'تنبيه لما بطاريتي تقل', value: MockSettings.lowBatteryAlert),
        accountDivider,
        _ToggleRow(lottie: 'moon', label: 'تقليل الحركة', value: MockSettings.reduceMotion),
        accountDivider,
        if (kDebugMode) ...[
          _ToggleRow(lottie: 'offline', label: 'تجربة: من غير نت', value: MockSettings.simulateOffline),
          accountDivider,
          _ToggleRow(lottie: 'calendar', label: 'تجربة: أسبوع الامتحانات', value: MockSettings.examMode),
          accountDivider,
          const _BatteryDebugRow(),
          accountDivider,
        ],
        _SettingsRow(
          lottie: 'globe',
          label: 'اللغة',
          value: 'العربية',
          onTap: () => showBunoToast(context, 'لغات تانية هتيجي قريب'),
        ),
        accountDivider,
        _SettingsRow(
          lottie: 'shield',
          label: 'الخصوصية والشروط',
          onTap: () => showBunoToast(context, 'الخصوصية والشروط هتكون جاهزة قريب'),
        ),
        accountDivider,
        _SettingsRow(
          lottie: 'chat_typing',
          label: 'كلّمنا على واتساب',
          onTap: () => showBunoToast(context, 'بنفتح واتساب الدعم…'),
        ),
        accountDivider,
        const SizedBox(height: BunoSpace.s7),
        _SettingsRow(icon: BunoIcons.logout, label: 'خروج', onTap: () => _logout(context)),
        accountDivider,
        _SettingsRow(
          lottie: 'trash',
          label: 'حذف الحساب',
          color: BunoColors.error,
          onTap: () => _confirmDelete(context),
        ),
      ],
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    this.lottie,
    this.icon,
    required this.label,
    this.value,
    this.trailing,
    this.onTap,
    this.color = BunoDark.text_primary,
  });

  /// Animated icon in assets/lottie/; [icon] is used instead when set.
  final String? lottie;
  final BunoIcons? icon;
  final String label;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color color;

  static const _height = 64.0;

  @override
  Widget build(BuildContext context) {
    final iconColor = color == BunoDark.text_primary ? BunoDark.text_secondary : color;
    return Semantics(
      button: onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: _height,
          child: Row(
            children: [
              if (icon != null)
                BunoIcon(icon!, size: BunoSize.iconSm, color: iconColor)
              else
                BunoLottieIcon(name: lottie!, size: BunoSize.iconSm, playKey: true, color: iconColor),
              const SizedBox(width: BunoSpace.s3),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BunoType.body.copyWith(fontSize: 16, fontWeight: FontWeight.w600, color: color),
                ),
              ),
              if (value != null)
                Text(value!, style: BunoType.bodySm.copyWith(fontWeight: FontWeight.w600, color: BunoDark.text_secondary)),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// Debug-only "تجربة: البطارية": pick a fixed phone battery reading
/// ([PhoneBattery.debugOverride]) or the real one.
class _BatteryDebugRow extends StatelessWidget {
  const _BatteryDebugRow();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<BatteryDebug>(
      valueListenable: PhoneBattery.debugOverride,
      builder: (context, current, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SettingsRow(lottie: 'battery_fill', label: 'تجربة: البطارية', value: current.label),
          Padding(
            padding: const EdgeInsets.only(bottom: BunoSpace.s4),
            child: Wrap(
              spacing: BunoSpace.s2,
              runSpacing: BunoSpace.s2,
              children: [
                for (final option in BatteryDebug.values)
                  _Choice(
                    label: option.label,
                    selected: option == current,
                    onTap: () => PhoneBattery.debugOverride.value = option,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One option pill: green when [selected].
class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: BunoPressable(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: BunoSize.touchMin),
          padding: const EdgeInsets.symmetric(horizontal: BunoSpace.s4),
          decoration: BoxDecoration(
            color: selected ? BunoColors.primary : null,
            borderRadius: BorderRadius.circular(BunoRadius.pill),
            border: Border.all(color: selected ? BunoColors.primary : BunoDark.border),
          ),
          // Hugs the label; centred in the 44pt height.
          child: Align(
            widthFactor: 1,
            heightFactor: 1,
            child: BunoText(
              label,
              style: BunoType.bodySm.copyWith(
                fontWeight: FontWeight.w600,
                color: selected ? BunoDark.on_primary : BunoDark.text_secondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({required this.lottie, required this.label, required this.value});

  final String lottie;
  final String label;
  final ValueNotifier<bool> value;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: value,
      builder: (context, on, _) => MergeSemantics(
        child: _SettingsRow(
          lottie: lottie,
          label: label,
          onTap: () => value.value = !on,
          trailing: Switch(
            value: on,
            onChanged: (v) => value.value = v,
            thumbColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? BunoDark.on_primary : BunoDark.text_secondary,
            ),
            trackColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? BunoColors.primary : BunoDark.border,
            ),
            trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
          ),
        ),
      ),
    );
  }
}
