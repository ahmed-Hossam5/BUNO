import '../l10n/buno_locale.dart';

sealed class RentalError implements Exception {
  const RentalError();
  String get message;
  @override
  String toString() => message;
}

class StationClosedError extends RentalError {
  const StationClosedError();
  @override
  String get message => tr('المحطة مقفولة دلوقتي', 'Station is closed now');
}

class InsufficientBalanceError extends RentalError {
  const InsufficientBalanceError();
  @override
  String get message => tr(
    'رصيدك مش كفاية، اشحن المحفظة',
    'Insufficient balance; top up your wallet',
  );
}

class EmptyBayError extends RentalError {
  const EmptyBayError();
  @override
  String get message => tr('الخانة فاضية', 'The bay is empty');
}

class LowChargeError extends RentalError {
  const LowChargeError();
  @override
  String get message =>
      tr('شحن الوحدة مش كفاية للإيجار', 'The unit charge is too low to rent');
}

class InvalidBayError extends RentalError {
  const InvalidBayError();
  @override
  String get message => tr('الخانة مش موجودة', 'This bay does not exist');
}

class RentalBusyError extends RentalError {
  const RentalBusyError();
  @override
  String get message =>
      tr('عندك إيجار شغّال بالفعل', 'You already have an active rental');
}

class UnknownStationError extends RentalError {
  const UnknownStationError();
  @override
  String get message => tr('المحطة مش موجودة', 'Station not found');
}

class UnlockFailedError extends RentalError {
  const UnlockFailedError();
  @override
  String get message => tr(
    'الخانة مفتحتش · مفيش فلوس اتخصمت',
    "The bay did not open · nothing was charged",
  );
}

class UnlockCancelledError extends RentalError {
  const UnlockCancelledError();
  @override
  String get message => tr('طلب الفتح اتلغى', 'Unlock request was cancelled');
}

class NothingToReturnError extends RentalError {
  const NothingToReturnError();
  @override
  String get message => tr('مفيش وحدة للإرجاع', 'No unit to return');
}

class BayNotEmptyError extends RentalError {
  const BayNotEmptyError();
  @override
  String get message => tr('الخانة مش فاضية', 'The bay is not empty');
}

class ReturnNotConfirmedError extends RentalError {
  const ReturnNotConfirmedError();
  @override
  String get message => tr(
    'المحطة متعرفتش على الوحدة. جرّب تاني.',
    'The station did not recognize the unit. Try again.',
  );
}
