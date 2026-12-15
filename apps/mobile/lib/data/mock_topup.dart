import '../l10n/buno_locale.dart';

/// How the user pays for a wallet top-up (/topup).
enum TopupMethod {
  vodafoneCash(
    Tr('فودافون كاش', 'Vodafone Cash'),
    Tr('حوّل وارفع صورة الإيصال', 'Transfer and upload the receipt'),
    Tr('[رقم المحفظة]', '[Wallet number]'),
    'assets/payment/vodafone_cash.png',
  ),
  instaPay(
    Tr('إنستا باي', 'InstaPay'),
    Tr('تحويل لحظي من البنك', 'Instant bank transfer'),
    Tr('[عنوان إنستا باي]', '[InstaPay address]'),
    'assets/payment/instapay.png',
  );

  const TopupMethod(this._title, this._subtitle, this._account, this.logo);

  final Tr _title;
  final Tr _subtitle;
  final Tr _account;

  /// Brand logo; the screens fall back to a generic icon while it's missing.
  final String logo;

  String get title => _title.text;
  String get subtitle => _subtitle.text;

  /// Where the money goes. Placeholder until the real accounts exist.
  String get account => _account.text;

  /// Step 1 on /topup: "حوّل 100 جنيه على" (InstaPay adds "عنوان").
  String transferTo(int amount) => switch (this) {
        vodafoneCash => tr('حوّل $amount جنيه على', 'Send $amount EGP to'),
        instaPay => tr('حوّل $amount جنيه على عنوان', 'Send $amount EGP to the address'),
      };

  /// Step 2 on /topup.
  String get uploadStep => switch (this) {
        vodafoneCash => tr('ارفع صورة الإيصال', 'Upload a photo of the receipt'),
        instaPay => tr('ارفع سكرين شوت من التحويل', 'Upload a screenshot of the transfer'),
      };
}

/// A top-up the user is paying for: /topup → /topup/transfer.
class TopupRequest {
  const TopupRequest({required this.amount, required this.method});

  /// EGP.
  final int amount;
  final TopupMethod method;
}

/// Amount chips on /topup.
const topupAmounts = [50, 100, 200, 500];
