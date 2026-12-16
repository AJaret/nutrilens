/// 150 g, not 150.0 g.
String grams(double value) =>
    value == value.roundToDouble() ? '${value.round()}' : '$value';
