import 'package:flutter/foundation.dart';

/// A reward on /promo: free minutes from a code, a referral, a plan discount.
class PromoOffer {
  const PromoOffer({required this.title, required this.source, this.expired = false});

  final String title;

  /// Where it came from and until when.
  final String source;
  final bool expired;
}

enum PromoResult { added, alreadyUsed, invalid }

/// Discount codes typed on /promo. Amounts and dates stay placeholders until
/// real pricing exists; nothing is sent anywhere.
class PromoSession extends ChangeNotifier {
  PromoSession() : _offers = List.of(_seed);

  /// Codes that work in the mock, upper-case.
  static const _codes = {
    'WELCOME30': PromoOffer(title: '[المدة] ببلاش', source: 'من كود WELCOME30 · لحد [التاريخ]'),
    'BUNO10': PromoOffer(title: 'خصم على إيجار', source: 'من كود BUNO10 · لحد [التاريخ]'),
  };

  static const _seed = [
    PromoOffer(title: 'دعوة صاحب', source: 'اتضافت لما [اسم الصاحب] خد أول بونو'),
    PromoOffer(title: 'خصم أول اشتراك', source: 'انتهى في [التاريخ]', expired: true),
  ];

  final List<PromoOffer> _offers;
  final Set<String> _used = {};

  /// Newest first.
  List<PromoOffer> get offers => List.unmodifiable(_offers);

  /// The last code that worked, for the "اتفعّل" banner.
  PromoOffer? lastAdded;

  /// Checks [raw] (case and spaces ignored) and adds its offer.
  PromoResult redeem(String raw) {
    final code = raw.replaceAll(' ', '').toUpperCase();
    final offer = _codes[code];
    if (offer == null) return PromoResult.invalid;
    if (!_used.add(code)) return PromoResult.alreadyUsed;
    _offers.insert(0, offer);
    lastAdded = offer;
    notifyListeners();
    return PromoResult.added;
  }

  /// Test only: forgets every redeemed code.
  @visibleForTesting
  void debugReset() {
    _offers
      ..clear()
      ..addAll(_seed);
    _used.clear();
    lastAdded = null;
    notifyListeners();
  }
}

/// The one promo session the screens read.
final promoSession = PromoSession();
