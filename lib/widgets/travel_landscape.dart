import 'package:flutter/material.dart';

/// In-app illustration: no downloads, location access or asset registration.
class TravelLandscape extends StatelessWidget {
  const TravelLandscape({super.key, this.height = 116});

  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: ClipRect(
        child: CustomPaint(painter: _Hills(Theme.of(context).colorScheme)),
      ),
    ),
  );
}

class _Hills extends CustomPainter {
  const _Hills(this.colors);
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final paint = Paint();
    final forest = colors.primary;
    final mist = Color.lerp(colors.surface, forest, .1)!;
    final amber = Color.lerp(colors.secondary, const Color(0xFFFFBD63), .78)!;
    canvas.drawRect(Offset.zero & size, paint..color = mist);
    canvas.drawCircle(Offset(w * .71, h * .38), h * .23, paint..color = amber);

    void ridge(Path path, Color color) {
      path
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      canvas.drawPath(path, paint..color = color);
    }

    ridge(
      Path()
        ..moveTo(0, h * .63)
        ..lineTo(w * .25, h * .11)
        ..lineTo(w * .42, h * .5)
        ..lineTo(w * .55, h * .24)
        ..lineTo(w * .73, h * .61)
        ..lineTo(w, h * .28),
      Color.lerp(mist, forest, .36)!,
    );
    ridge(
      Path()
        ..moveTo(0, h * .41)
        ..quadraticBezierTo(w * .24, h * .34, w * .52, h * .68)
        ..quadraticBezierTo(w * .69, h * .8, w, h * .38),
      Color.lerp(mist, forest, .65)!,
    );
    ridge(
      Path()
        ..moveTo(0, h * .83)
        ..quadraticBezierTo(w * .2, h * .54, w * .52, h * .73)
        ..quadraticBezierTo(w * .73, h * .55, w, h * .66),
      forest,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * .51, h * .714)
        ..cubicTo(w * .30, h * .81, w * .71, h * .82, w * .45, h)
        ..lineTo(w * .59, h)
        ..cubicTo(w * .72, h * .78, w * .37, h * .83, w * .51, h * .714)
        ..close(),
      paint..color = Color.lerp(amber, Colors.white, .55)!,
    );

    for (final (x, height) in const [
      (.09, .39),
      (.155, .29),
      (.85, .27),
      (.91, .45),
    ]) {
      final dx = x * w;
      final top = h * (.81 - height);
      for (final offset in [0.0, height * .25]) {
        final dy = top + offset * h;
        canvas.drawPath(
          Path()
            ..moveTo(dx, dy)
            ..lineTo(dx - h * height * .26, dy + h * height * .78)
            ..lineTo(dx + h * height * .26, dy + h * height * .78)
            ..close(),
          paint..color = forest,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Hills oldDelegate) => oldDelegate.colors != colors;
}
