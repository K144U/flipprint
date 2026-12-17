import 'package:material_ui/material_ui.dart';

/// Clean vector illustration demonstrating taking a stack of sheets and
/// flipping them over like turning a book page before reinserting.
class PaperFlipIllustration extends StatelessWidget {
  const PaperFlipIllustration({
    super.key,
    this.rotate180 = false,
    this.height = 128,
  });

  final bool rotate180;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _PaperFlipPainter(
          primary: scheme.primary,
          secondary: scheme.secondary,
          surface: scheme.surface,
          outline: scheme.outlineVariant,
          onSurface: scheme.onSurface,
          rotate180: rotate180,
        ),
      ),
    );
  }
}

class _PaperFlipPainter extends CustomPainter {
  _PaperFlipPainter({
    required this.primary,
    required this.secondary,
    required this.surface,
    required this.outline,
    required this.onSurface,
    required this.rotate180,
  });

  final Color primary;
  final Color secondary;
  final Color surface;
  final Color outline;
  final Color onSurface;
  final bool rotate180;

  @override
  void paint(Canvas canvas, Size size) {
    final sheetW = 68.0;
    final sheetH = 88.0;
    final centerY = size.height / 2;
    final leftCenterX = size.width * 0.25;
    final rightCenterX = size.width * 0.75;

    // Draw Left Stack (Printed Side Up)
    _drawStack(
      canvas,
      Offset(leftCenterX - sheetW / 2, centerY - sheetH / 2),
      sheetW,
      sheetH,
      printedLines: true,
      label: '1',
    );

    // Draw Right Stack (Blank Side Up / Ready for Pass 2)
    _drawStack(
      canvas,
      Offset(rightCenterX - sheetW / 2, centerY - sheetH / 2),
      sheetW,
      sheetH,
      printedLines: false,
      label: rotate180 ? '180°' : '2',
    );

    // Curved Flip Arrow between stacks
    final arrowPaint = Paint()
      ..color = secondary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    final startX = leftCenterX + sheetW / 2 + 12;
    final endX = rightCenterX - sheetW / 2 - 12;
    final path = Path()
      ..moveTo(startX, centerY + 6)
      ..quadraticBezierTo(
        size.width / 2,
        centerY - 34,
        endX,
        centerY + 6,
      );
    canvas.drawPath(path, arrowPaint);

    // Arrowhead
    final headPaint = Paint()
      ..color = secondary
      ..style = PaintingStyle.fill;
    final head = Path()
      ..moveTo(endX + 4, centerY + 8)
      ..lineTo(endX - 9, centerY + 9)
      ..lineTo(endX - 3, centerY - 3)
      ..close();
    canvas.drawPath(head, headPaint);

    // Small "FLIP" pill text
    final tp = TextPainter(
      text: TextSpan(
        text: 'FLIP',
        style: TextStyle(
          color: secondary,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.2,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(size.width / 2 - tp.width / 2, centerY + 12));
  }

  void _drawStack(
    Canvas canvas,
    Offset topLeft,
    double w,
    double h, {
    required bool printedLines,
    required String label,
  }) {
    final shadowPaint = Paint()
      ..color = outline.withValues(alpha: 0.45)
      ..style = PaintingStyle.fill;
    final borderPaint = Paint()
      ..color = printedLines ? primary : secondary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final fillPaint = Paint()
      ..color = surface
      ..style = PaintingStyle.fill;

    // Back stacked sheets
    for (final offset in [const Offset(6, 6), const Offset(3, 3)]) {
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(topLeft.dx + offset.dx, topLeft.dy + offset.dy, w, h),
        const Radius.circular(8),
      );
      canvas.drawRRect(r, shadowPaint);
    }

    final topRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(topLeft.dx, topLeft.dy, w, h),
      const Radius.circular(8),
    );
    canvas.drawRRect(topRect, fillPaint);
    canvas.drawRRect(topRect, borderPaint);

    if (printedLines) {
      final linePaint = Paint()
        ..color = primary.withValues(alpha: 0.35)
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 4; i++) {
        final y = topLeft.dy + 20 + i * 11;
        canvas.drawLine(
          Offset(topLeft.dx + 12, y),
          Offset(topLeft.dx + w - (i == 3 ? 22 : 12), y),
          linePaint,
        );
      }
    }

    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: printedLines ? primary : secondary,
          fontSize: label.length > 1 ? 14 : 18,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(
        topLeft.dx + (w - tp.width) / 2,
        topLeft.dy + h - tp.height - 8,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _PaperFlipPainter oldDelegate) {
    return oldDelegate.rotate180 != rotate180 ||
        oldDelegate.primary != primary ||
        oldDelegate.secondary != secondary;
  }
}
