import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../app_routes.dart';
import '../../data/mock_topup.dart';
import '../../data/mock_wallet.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_icon.dart';
import '../../widgets/buno_pressable.dart';
import '../wallet/wallet_parts.dart';

/// Picks the receipt photo from [source]; null when the user cancels.
typedef ReceiptPicker = Future<XFile?> Function(ImageSource source);

Future<XFile?> _pick(ImageSource source) =>
    ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 85);

/// /topup/transfer (Buno-Wallet W3 / W3b): the top-up summary and the
/// receipt photo (gallery or camera). "ابعت للمراجعة" stays grey until a
/// photo is picked, then sends a pending top-up and opens /topup/pending.
class TransferScreen extends StatefulWidget {
  const TransferScreen({
    super.key,
    required this.request,
    this.pickReceipt = _pick,
  });

  final TopupRequest request;

  /// Swapped in tests; defaults to image_picker.
  final ReceiptPicker pickReceipt;

  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  Uint8List? _receipt;
  String? _name;
  bool _sending = false;

  Future<void> _choose() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: BunoDark.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(BunoRadius.xxl),
        ),
      ),
      builder: (context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            WalletCalm.gutter,
            BunoSpace.s5,
            WalletCalm.gutter,
            BunoSpace.s3,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SourceRow(
                icon: BunoIcons.image,
                label: tr('من الصور', 'From photos'),
                onTap: () => Navigator.of(context).pop(ImageSource.gallery),
              ),
              _SourceRow(
                icon: BunoIcons.scan,
                label: tr('صوّر بالكاميرا', 'Take a photo'),
                onTap: () => Navigator.of(context).pop(ImageSource.camera),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null) return;
    try {
      final file = await widget.pickReceipt(source);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _receipt = bytes;
        _name = file.name.isNotEmpty ? file.name : file.path.split('/').last;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'الصورة متفتحتش. جرّب تاني.',
                'Could not open the photo. Try again.',
              ),
            ),
          ),
        );
    }
  }

  Future<void> _send() async {
    if (_sending) return;
    setState(() => _sending = true);
    late final WalletTopup topup;
    try {
      topup = await walletStore.submit(
        widget.request,
        receipt: _receipt,
        receiptName: _name,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'مقدرناش نبعت الإيصال. جرّب تاني.',
                'Could not send the receipt. Try again.',
              ),
            ),
          ),
        );
      return;
    }
    if (!mounted) return;
    // Back from the status screen goes to what opened /topup.
    final nav = Navigator.of(context);
    nav.pushNamedAndRemoveUntil(
      AppRoutes.topupPending,
      (r) => r.isFirst || !(r.settings.name ?? '').startsWith(AppRoutes.topup),
      arguments: topup.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    return WalletScaffold(
      title: tr('ارفع الإيصال', 'Upload the receipt'),
      bottom: [
        WalletButton(
          label: tr('ابعت للمراجعة', 'Send for review'),
          onPressed: _receipt == null || _sending ? null : _send,
        ),
      ],
      children: [
        WalletRows([
          (tr('المبلغ', 'Amount'), walletPounds(request.amount)),
          (tr('الطريقة', 'Method'), request.method.title),
          (tr('حوّلت على', 'Sent to'), request.method.account),
        ]),
        const SizedBox(height: BunoSpace.s4),
        if (_receipt == null)
          _UploadArea(onTap: _choose)
        else
          _Picked(
            image: _receipt!,
            name: _name ?? 'receipt.jpg',
            onChange: _choose,
          ),
        const SizedBox(height: BunoSpace.s4),
        Text(
          tr(
            'اتأكد إن رقم العملية والمبلغ باينين في الصورة.',
            'Make sure the transaction number and amount are visible.',
          ),
          style: BunoType.bodySm.copyWith(color: BunoDark.text_secondary),
        ),
      ],
    );
  }
}

class _SourceRow extends StatelessWidget {
  const _SourceRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final BunoIcons icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return BunoPressable(
      onTap: onTap,
      semanticLabel: label,
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            BunoIcon(icon, color: BunoColors.primary),
            const SizedBox(width: BunoSpace.s3),
            Text(
              label,
              style: BunoType.body.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

/// W3: dashed area, "ارفع صورة الإيصال".
class _UploadArea extends StatelessWidget {
  const _UploadArea({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final title = tr('ارفع صورة الإيصال', 'Upload the receipt photo');
    return BunoPressable(
      onTap: onTap,
      semanticLabel: title,
      child: CustomPaint(
        painter: const _DashedBorder(),
        child: Container(
          height: 230,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(BunoSpace.s5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const WalletBadge(
                BunoIcons.image,
                BunoColors.primary,
                size: 60,
                fill: BunoColors.primary_soft,
              ),
              const SizedBox(height: BunoSpace.s4),
              Text(
                title,
                textAlign: TextAlign.center,
                style: BunoType.title.copyWith(fontWeight: FontWeight.w700),
              ),
              Text(
                tr(
                  'من الصور أو صوّره بالكاميرا',
                  'From your photos or take one with the camera',
                ),
                textAlign: TextAlign.center,
                style: BunoType.body.copyWith(color: BunoDark.text_secondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  const _DashedBorder();

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(WalletCalm.radius),
    );
    canvas.drawRRect(rrect, Paint()..color = WalletCalm.dashedFill);
    final paint = Paint()
      ..color = BunoDark.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = BunoStroke.defaultWidth;
    for (final metric
        in (Path()..addRRect(rrect.deflate(0.75))).computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 12) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => false;
}

/// W3b: thumbnail, "الصورة جاهزة", the file name and "تغيير".
class _Picked extends StatelessWidget {
  const _Picked({
    required this.image,
    required this.name,
    required this.onChange,
  });

  final Uint8List image;
  final String name;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    return WalletCard(
      padding: const EdgeInsets.all(BunoSpace.s4),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(BunoRadius.lg),
            child: Image.memory(
              image,
              width: 120,
              height: 196,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  const ReceiptSketch(width: 120, height: 196),
            ),
          ),
          const SizedBox(width: BunoSpace.s4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const BunoIcon(
                      BunoIcons.check,
                      color: BunoColors.primary,
                      size: BunoSize.iconSm,
                    ),
                    const SizedBox(width: BunoSpace.s2),
                    Flexible(
                      child: Text(
                        tr('الصورة جاهزة', 'Photo ready'),
                        style: BunoType.title.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.ltr,
                  style: BunoType.number(
                    BunoType.bodySm,
                  ).copyWith(color: BunoDark.text_secondary),
                ),
                const SizedBox(height: BunoSpace.s3),
                BunoPressable(
                  onTap: onChange,
                  semanticLabel: tr('تغيير', 'Change'),
                  child: Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(
                      horizontal: BunoSpace.s5,
                    ),
                    decoration: BoxDecoration(
                      color: BunoDark.elevated,
                      borderRadius: BorderRadius.circular(BunoRadius.pill),
                    ),
                    child: Center(
                      widthFactor: 1,
                      child: Text(
                        tr('تغيير', 'Change'),
                        style: BunoType.bodySm.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
