import 'mock_rental.dart';

/// How the user pays for a wallet top-up (/topup).
enum TopupMethod {
  vodafoneCash(
    'فودافون كاش',
    'حوّل وارفع صورة الإيصال',
    'حوّل %s جنيه على',
    '01X XXXX XXXX',
  ),
  instaPay(
    'إنستا باي',
    'تحويل لحظي',
    'حوّل %s جنيه على',
    'buno@instapay',
  ),
  cash(
    'كاش عند المكان',
    'ادفع للموظف واخد كود',
    'ادفع %s جنيه للموظف عند',
    '[اسم المكان]',
  );

  const TopupMethod(this.title, this.subtitle, this._payTo, this.account);

  final String title;
  final String subtitle;
  final String _payTo;

  /// Where the money goes. Placeholder until the real accounts exist.
  final String account;

  /// "Transfer [amount] EGP to" line on /topup/transfer.
  String payTo(int amount) => _payTo.replaceFirst('%s', '$amount');
}

/// A top-up the user is paying for: from /topup through /topup/pending.
class TopupRequest {
  const TopupRequest({required this.amount, required this.method});

  /// EGP.
  final int amount;
  final TopupMethod method;
}

/// A reviewed top-up: the wallet went from [before] to [after] (EGP).
class TopupReceipt {
  const TopupReceipt({required this.request, required this.before, required this.after});

  final TopupRequest request;
  final double before;
  final double after;
}

/// Amount chips on /topup.
const topupAmounts = [50, 100, 200, 500];

/// Mock time for staff to review a transfer.
const topupReviewDelay = Duration(seconds: 2);

/// Stand-in for the review: waits [topupReviewDelay], then adds the amount
/// to [rentalSession]'s balance. Nothing is sent anywhere.
Future<TopupReceipt> reviewTopup(TopupRequest request) async {
  await Future<void>.delayed(topupReviewDelay);
  final before = rentalSession.balance;
  rentalSession.balance += request.amount;
  return TopupReceipt(request: request, before: before, after: rentalSession.balance);
}
