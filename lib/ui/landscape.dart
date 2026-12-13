import 'package:flutter/material.dart';

/// A lake at sunrise. Keep the foreground dark under the text.
class Landscape extends StatelessWidget {
  final Widget child;
  const Landscape({super.key, required this.child});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: CustomPaint(
      painter: const _Lake(),
      child: Padding(padding: const EdgeInsets.all(20), child: child),
    ),
  );
}

class _Lake extends CustomPainter {
  const _Lake();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xff59b7bb),
            Color(0xffffdfa0),
            Color(0xff57c5be),
            Color(0xff096165),
          ],
          stops: [0, .56, .57, 1],
        ).createShader(bounds),
    );
    canvas.save();
    canvas.translate(size.width, 0);
    final scale = size.height / 180;
    canvas.scale(scale);
    final paint = Paint();
    canvas.drawCircle(
      const Offset(-58, 60),
      26,
      paint..color = const Color(0xffffedb7),
    );
    void fill(Path path, int color) =>
        canvas.drawPath(path, paint..color = Color(color));
    fill(
      Path()
        ..moveTo(-340, 102)
        ..lineTo(-173, 35)
        ..lineTo(-134, 66)
        ..lineTo(-119, 59)
        ..lineTo(-58, 102),
      0xff499899,
    );
    fill(
      Path()
        ..moveTo(0, 44)
        ..lineTo(-26, 71)
        ..lineTo(-37, 69)
        ..lineTo(-79, 102)
        ..lineTo(0, 102),
      0xff347f83,
    );
    fill(
      Path()
        ..moveTo(0, 70)
        ..quadraticBezierTo(-22, 74, -48, 96)
        ..lineTo(-72, 105)
        ..lineTo(0, 105),
      0xff165960,
    );
    fill(
      Path()
        ..moveTo(-310, 0)
        ..lineTo(-208, 16)
        ..lineTo(-126, 83)
        ..lineTo(-102, 91)
        ..lineTo(-65, 110)
        ..lineTo(-310, 110),
      0xff155960,
    );
    for (var i = 0; i < 9; i++) {
      final x = -58.0 + (i % 3 - 1) * 6;
      final y = 106.0 + i * 4;
      canvas.drawRRect(
        RRect.fromLTRBR(
          x - 9 - i,
          y,
          x + 9 + i,
          y + 1.6,
          const Radius.circular(1),
        ),
        paint..color = const Color(0x99ffe5ac),
      );
    }
    fill(
      Path()
        ..moveTo(0, 123)
        ..quadraticBezierTo(-28, 125, -52, 151)
        ..lineTo(-106, 180)
        ..lineTo(0, 180),
      0xff10434a,
    );
    for (final (x, y, h) in [
      (-10, 132, 47),
      (-23, 137, 35),
      (-35, 145, 29),
      (-45, 148, 18),
    ]) {
      for (var i = 0; i < 3; i++) {
        final top = y - h + i * h * .24;
        final width = h * (.13 + .035 * i);
        fill(
          Path()
            ..moveTo(x.toDouble(), top)
            ..lineTo(x - width, top + h * .55)
            ..lineTo(x + width, top + h * .55),
          0xff10434a,
        );
      }
    }
    canvas.restore();
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xff083d43), Color(0xed083d43), Color(0x00083d43)],
          stops: [0, .49, .91],
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(_Lake oldDelegate) => false;
}
