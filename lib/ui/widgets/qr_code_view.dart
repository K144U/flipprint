import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

/// Lightweight vector QR code renderer powered by `package:qr` with zero extra
/// native dependencies — used to share calibrated printer profiles offline.
class QrCodeView extends StatelessWidget {
  const QrCodeView({
    super.key,
    required this.data,
    this.size = 210,
  });

  final String data;
  final double size;

  @override
  Widget build(BuildContext context) {
    final qrCode = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    final qrImage = QrImage(qrCode);

    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.black12, width: 1.5),
      ),
      child: CustomPaint(
        painter: _QrPainter(qrImage),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.qrImage);

  final QrImage qrImage;

  @override
  void paint(Canvas canvas, Size size) {
    final count = qrImage.moduleCount;
    final cellSize = size.width / count;
    final paint = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.fill;

    for (var row = 0; row < count; row++) {
      for (var col = 0; col < count; col++) {
        if (qrImage.isDark(row, col)) {
          canvas.drawRect(
            Rect.fromLTWH(
              col * cellSize,
              row * cellSize,
              cellSize + 0.25,
              cellSize + 0.25,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrPainter oldDelegate) =>
      oldDelegate.qrImage != qrImage;
}
