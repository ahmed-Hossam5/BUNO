import 'package:flutter/material.dart';

import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_buttons.dart';
import '../../widgets/buno_icon.dart';
import '../../widgets/buno_lottie_icon.dart';
import '../../widgets/buno_text.dart';
import '../auth/auth_scaffold.dart' show showBunoToast;
import 'account_scaffold.dart';

class _Faq {
  const _Faq(this.q, this.a);

  final String q;
  final String a;
}

/// Help (مساعدة, reference 23): searchable FAQ rows that expand, and
/// WhatsApp support as the primary action.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  static const faqs = [
    _Faq('الخانة مش بتفتح', 'اتأكد إن النت شغال وامسح الكود تاني. لو لسه قافلة، كلّمنا على واتساب وإحنا نفتحها من عندنا.'),
    _Faq('الباور بانك مش بيشحن', 'جرّب كابل تاني من اللي فيه، ولو برضه مش بيشحن رجّعه لأقرب محطة وخد غيره من غير ما تدفع تاني.'),
    _Faq('اتحسب عليّا غلط', 'افتح الإيصال من رحلاتي واضغط "في مشكلة"، وهنراجع المدة ونرجّعلك الفرق في المحفظة.'),
    _Faq('الشحن بتاعي لسه مجاش', 'المراجعة بتاخد [المدة]. لو عدّت، ابعتلنا رقم العملية على واتساب.'),
    _Faq('أرجّع فين؟', 'في أي محطة بونو في الجامعة، مش لازم نفس المحطة اللي أخدت منها. شوف الخريطة لأقرب واحدة فاضية.'),
    _Faq('إزاي ألغي الاشتراك؟', 'من الباقات اختار باقتك واضغط إلغاء. هتفضل شغالة لحد آخر الشهر.'),
  ];

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  String _query = '';
  int? _open;

  @override
  Widget build(BuildContext context) {
    final q = _query.trim();
    final rows = [
      for (var i = 0; i < HelpScreen.faqs.length; i++)
        if (q.isEmpty || HelpScreen.faqs[i].q.contains(q) || HelpScreen.faqs[i].a.contains(q)) i,
    ];
    return AccountScaffold(
      title: 'مساعدة',
      button: BunoPrimaryButton(
        label: 'كلّمنا على واتساب',
        leading: const BunoLottieIcon(name: 'chat_typing', loop: true, color: BunoDark.on_primary),
        onPressed: () => showBunoToast(context, 'بنفتح واتساب الدعم…'),
      ),
      children: [
        _SearchField(onChanged: (v) => setState(() => _query = v)),
        const SizedBox(height: BunoSpace.s3),
        for (final i in rows) ...[
          _FaqRow(
            faq: HelpScreen.faqs[i],
            open: _open == i,
            onTap: () => setState(() => _open = _open == i ? null : i),
          ),
          accountDivider,
        ],
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: BunoSpace.s6),
            child: Text(
              'مالقيناش سؤال زي ده، كلّمنا على واتساب.',
              textAlign: TextAlign.center,
              style: BunoType.bodySm.copyWith(color: BunoDark.text_secondary),
            ),
          ),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final style = BunoType.body.copyWith(height: 1.3);
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: BunoSpace.s4),
      decoration: BoxDecoration(
        color: BunoDark.card,
        borderRadius: BorderRadius.circular(BunoRadius.lg),
        border: Border.all(color: BunoDark.border),
      ),
      child: Row(
        children: [
          const BunoLottieIcon(name: 'search', size: BunoSize.iconSm, color: BunoDark.text_secondary),
          const SizedBox(width: BunoSpace.s3),
          Expanded(
            child: TextField(
              onChanged: onChanged,
              cursorColor: BunoColors.primary,
              style: style,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration.collapsed(
                hintText: 'دوّر في الأسئلة',
                hintStyle: style.copyWith(color: BunoDark.text_secondary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FaqRow extends StatelessWidget {
  const _FaqRow({required this.faq, required this.open, required this.onTap});

  final _Faq faq;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.of(context).disableAnimations;
    final duration = still ? Duration.zero : BunoMotion.base;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final answer = open
        ? Padding(
            padding: const EdgeInsetsDirectional.only(start: BunoSize.iconSm + BunoSpace.s3, top: BunoSpace.s2),
            child: BunoText(faq.a, style: BunoType.bodySm.copyWith(color: BunoDark.text_secondary)),
          )
        : const SizedBox(width: double.infinity);
    return Semantics(
      button: true,
      expanded: open,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: BunoSpace.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const BunoLottieIcon(name: 'help', size: BunoSize.iconSm, color: BunoDark.text_secondary),
                  const SizedBox(width: BunoSpace.s3),
                  Expanded(
                    child: Text(faq.q, style: BunoType.body.copyWith(fontSize: 16, fontWeight: FontWeight.w700, height: 1.3)),
                  ),
                  AnimatedRotation(
                    turns: open ? (rtl ? -0.25 : 0.25) : 0,
                    duration: duration,
                    curve: BunoMotion.easing,
                    child: BunoIcon(
                      rtl ? BunoIcons.back : BunoIcons.forward,
                      size: BunoSize.iconSm,
                      color: BunoDark.text_disabled,
                    ),
                  ),
                ],
              ),
              // AnimatedSize can't run with a zero duration, so reduced
              // motion swaps the answer in directly.
              if (still)
                answer
              else
                AnimatedSize(
                  duration: BunoMotion.base,
                  curve: BunoMotion.easing,
                  alignment: AlignmentDirectional.topStart,
                  child: answer,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
