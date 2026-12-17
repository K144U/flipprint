import '../models/printer_profile.dart';

/// Compact, 100% offline QR code codec so users can share a calibrated printer
/// profile with family or office teammates in one quick scan.
///
/// Format: `FP:PROF:1:<uriEncodedName>|<rev1>|<rev2>|<rot180>|<padOdd>`
class ProfileQrCodec {
  const ProfileQrCodec._();

  static const String _prefix = 'FP:PROF:1:';

  static String encode(PrinterProfile profile) {
    final encodedName = Uri.encodeComponent(profile.name.trim());
    final flags = [
      profile.reversePass1 ? '1' : '0',
      profile.reversePass2 ? '1' : '0',
      profile.rotatePass2ForLongEdge ? '1' : '0',
      profile.padOddPageWithBlank ? '1' : '0',
    ].join('|');
    return '$_prefix$encodedName|$flags';
  }

  static PrinterProfile? tryDecode(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith(_prefix)) return null;

    final body = trimmed.substring(_prefix.length);
    final parts = body.split('|');
    if (parts.length != 5) return null;

    try {
      final name = Uri.decodeComponent(parts[0]).trim();
      final rev1 = parts[1] == '1';
      final rev2 = parts[2] == '1';
      final rot180 = parts[3] == '1';
      final padOdd = parts[4] == '1';

      if (parts[1] != '0' && parts[1] != '1') return null;
      if (parts[2] != '0' && parts[2] != '1') return null;
      if (parts[3] != '0' && parts[3] != '1') return null;
      if (parts[4] != '0' && parts[4] != '1') return null;

      return PrinterProfile(
        id: 'qr_${DateTime.now().millisecondsSinceEpoch}',
        name: name.isEmpty ? 'Shared Printer' : name,
        description:
            'Shared via QR (${rev2 ? "Reverse" : "Same-order"} Pass 2, ${rot180 ? "Auto-rotate 180°" : "Upright"})',
        reversePass1: rev1,
        reversePass2: rev2,
        rotatePass2ForLongEdge: rot180,
        padOddPageWithBlank: padOdd,
        reinsertHeadline: 'Flip stack over & reload tray',
        reinsertSteps: const [
          'Take the entire printed stack from the output tray in order.',
          'Flip the stack over using the calibrated left-to-right flip.',
          'Place back in the paper tray and tap Print Back Side.',
        ],
        isCalibrated: true,
        isPreset: false,
      );
    } catch (_) {
      return null;
    }
  }
}
