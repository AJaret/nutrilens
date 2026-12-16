import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const ink = Color(0xFF2A1030);
const coral = Color(0xFFFF6552);
const mango = Color(0xFFFFC63D);
const lilac = Color(0xFFB98CFF);
const muted = Color(0xFF6D5873);

// 6:1 on mango, where field errors are shown.
const _error = Color(0xFF8A0F1F);

const _radius = BorderRadius.all(Radius.circular(18));

/// Dark icons on the coral and mango screens; transparent bars so the page
/// colour reaches under them.
const systemOverlay = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarIconBrightness: Brightness.dark,
  systemNavigationBarContrastEnforced: false,
);

/// A filled field whose label floats inside it. An outline border would put
/// the label on the edge, so this rounds an underline border instead.
class _FieldBorder extends UnderlineInputBorder {
  const _FieldBorder([BorderSide side = BorderSide.none])
    : super(borderSide: side, borderRadius: _radius);

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0,
    double gapPercentage = 0,
    TextDirection? textDirection,
  }) {
    if (borderSide.style == BorderStyle.none) return;
    final inset = rect.deflate(borderSide.width / 2);
    canvas.drawRRect(_radius.toRRect(inset), borderSide.toPaint());
  }

  @override
  UnderlineInputBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
  }) => _FieldBorder(borderSide ?? this.borderSide);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: coral).copyWith(
    primary: ink,
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: ink,
    error: _error,
  );
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Sora',
    colorScheme: scheme,
    scaffoldBackgroundColor: mango,
  );
  const pill = StadiumBorder();
  // Button text replaces the theme style, so it must name the font itself.
  final label = base.textTheme.labelLarge!;
  final bold = label.copyWith(fontWeight: FontWeight.w800, fontSize: 17);
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: Colors.white,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      labelStyle: const TextStyle(color: muted, fontWeight: FontWeight.w600),
      floatingLabelStyle: const TextStyle(
        color: ink,
        fontWeight: FontWeight.w700,
      ),
      errorStyle: const TextStyle(color: _error, fontWeight: FontWeight.w600),
      errorMaxLines: 3,
      border: const _FieldBorder(),
      focusedBorder: const _FieldBorder(BorderSide(color: ink, width: 2)),
      errorBorder: const _FieldBorder(BorderSide(color: _error, width: 2)),
      focusedErrorBorder: const _FieldBorder(
        BorderSide(color: _error, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: ink,
        foregroundColor: Colors.white,
        disabledBackgroundColor: ink.withValues(alpha: 0.6),
        disabledForegroundColor: Colors.white,
        minimumSize: const Size.fromHeight(60),
        shape: pill,
        textStyle: bold,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ink,
        minimumSize: const Size.fromHeight(56),
        shape: pill,
        side: const BorderSide(color: ink, width: 2),
        textStyle: bold,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: ink,
        minimumSize: const Size(48, 48),
        textStyle: label.copyWith(fontWeight: FontWeight.w700, fontSize: 16),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: ink),
    ),
    // Mango keeps white fields and the error colour readable in a dialog.
    dialogTheme: DialogThemeData(
      backgroundColor: mango,
      titleTextStyle: base.textTheme.titleLarge!.copyWith(
        color: ink,
        fontWeight: FontWeight.w800,
      ),
      contentTextStyle: base.textTheme.bodyLarge!.copyWith(color: ink),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: ink),
  );
}
