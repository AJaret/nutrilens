final _decimal = RegExp(r'^\d+(?:[.,]\d+)?$');

/// Digits with an optional comma or dot decimal; anything else (NaN,
/// Infinity, 1e2) is junk.
double? parseDecimal(String? text) {
  final value = (text ?? '').trim();
  return _decimal.hasMatch(value)
      ? double.tryParse(value.replaceFirst(',', '.'))
      : null;
}
