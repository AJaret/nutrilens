import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

const _waveHeight = 44.0;

/// Content column shared by every section: centred, capped at 400 wide on
/// big screens, clear of side cut-outs.
class Gutter extends StatelessWidget {
  const Gutter({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      bottom: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 448),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// A coloured section whose top edge is a wave over the [behind] colour.
class WaveEdge extends StatelessWidget {
  const WaveEdge({
    super.key,
    required this.color,
    required this.behind,
    required this.child,
  });

  final Color color;
  final Color behind;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _WavePainter(color, behind),
      child: Padding(
        padding: const EdgeInsets.only(top: _waveHeight),
        child: child,
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  const _WavePainter(this.color, this.behind);

  final Color color;
  final Color behind;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 390;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, _waveHeight),
      Paint()..color = behind,
    );
    final path = Path()
      ..moveTo(0, 30)
      ..quadraticBezierTo(65 * k, -16, 130 * k, 20)
      ..quadraticBezierTo(195 * k, 56, 260 * k, 26)
      ..quadraticBezierTo(325 * k, -4, size.width, 16)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.color != color || old.behind != behind;
}

/// A page that scrolls as one: [top] at its natural height, then [bottom]
/// stretched to fill whatever height is left.
class JuicePage extends StatelessWidget {
  const JuicePage({
    super.key,
    required this.background,
    required this.top,
    required this.bottom,
  });

  final Color background;
  final Widget top;
  final Widget bottom;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: top),
          SliverFillRemaining(hasScrollBody: false, child: bottom),
        ],
      ),
    );
  }
}

/// Decorative, so screen readers skip it.
class _Drawing extends StatelessWidget {
  const _Drawing(this.painter, {required this.size});

  final CustomPainter painter;
  final Size size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(size: size, painter: painter),
    );
  }
}

/// A grapefruit slice. Centred in a box of [radius] * 2, so a parent can
/// push it past the screen edge to crop it.
class CitrusSlice extends StatelessWidget {
  const CitrusSlice({super.key, required this.radius});

  final double radius;

  @override
  Widget build(BuildContext context) =>
      _Drawing(_SlicePainter(radius), size: Size.square(radius * 2));
}

class _SlicePainter extends CustomPainter {
  const _SlicePainter(this.radius);

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final k = radius / 74;
    canvas.translate(radius, radius);
    canvas.scale(k);
    canvas.drawCircle(
      Offset.zero,
      74,
      Paint()..color = const Color(0xFFFFD9D2),
    );
    canvas.drawCircle(
      Offset.zero,
      62,
      Paint()..color = const Color(0xFFFF8A7A),
    );
    final rib = Paint()..color = const Color(0xFFFFD9D2);
    for (var i = 0; i < 3; i++) {
      canvas.save();
      canvas.rotate(i * math.pi / 3);
      canvas.drawRect(const Rect.fromLTWH(-3, -62, 6, 124), rib);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_SlicePainter old) => old.radius != radius;
}

/// The empty glass with a straw and an orange slice, 190 x 290.
class JuiceGlass extends StatelessWidget {
  const JuiceGlass({super.key});

  @override
  Widget build(BuildContext context) =>
      const _Drawing(_GlassPainter(), size: Size(190, 290));
}

class _GlassPainter extends CustomPainter {
  const _GlassPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final straw = Path()
      ..moveTo(84, 270)
      ..lineTo(132, 6)
      ..relativeLineTo(34, 0);
    canvas.drawPath(
      straw,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    canvas.save();
    canvas.translate(4, 38);
    final glass = Path()
      ..moveTo(2, 0)
      ..lineTo(162, 0)
      ..lineTo(146, 226)
      ..quadraticBezierTo(143, 250, 120, 250)
      ..lineTo(44, 250)
      ..quadraticBezierTo(21, 250, 18, 226)
      ..close();
    canvas.clipPath(glass);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 164, 250),
      Paint()..color = Colors.white.withValues(alpha: 0.62),
    );
    final shine = Path()
      ..moveTo(16, 0)
      ..relativeLineTo(16, 0)
      ..relativeLineTo(14, 250)
      ..relativeLineTo(-16, 0)
      ..close();
    canvas.drawPath(
      shine,
      Paint()..color = Colors.white.withValues(alpha: 0.3),
    );
    canvas.restore();

    canvas.translate(24, 42);
    canvas.drawCircle(
      Offset.zero,
      29,
      Paint()..color = const Color(0xFFFF7A1F),
    );
    canvas.drawCircle(
      Offset.zero,
      24,
      Paint()..color = const Color(0xFFFFF0D9),
    );
    final segment = Paint()..color = const Color(0xFFFF8A3C);
    const rect = Rect.fromLTRB(-20, -20, 20, 20);
    for (var i = 0; i < 6; i++) {
      final start = (4 + 60 * i) * math.pi / 180;
      canvas.drawPath(
        Path()
          ..arcTo(rect, start, 52 * math.pi / 180, true)
          ..lineTo(0, 0)
          ..close(),
        segment,
      );
    }
  }

  @override
  bool shouldRepaint(_GlassPainter old) => false;
}
