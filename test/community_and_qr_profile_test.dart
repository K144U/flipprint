import 'package:flipprint/core/data/community_printers.dart';
import 'package:flipprint/core/engine/profile_qr_codec.dart';
import 'package:flipprint/core/models/printer_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ProfileQrCodec', () {
    test('round-trips a calibrated profile including spaces & punctuation', () {
      final original = PrinterProfile.fromCalibration(
        id: 'cal_1',
        name: 'Office HP LaserJet (2nd Floor) #3',
        letterOnBackOfSheet1IsY: true,
        arrowOnBackPointsDown: true,
      );

      final encoded = ProfileQrCodec.encode(original);
      expect(encoded.startsWith('FP:PROF:1:'), isTrue);

      final decoded = ProfileQrCodec.tryDecode(encoded);
      expect(decoded, isNotNull);
      expect(decoded!.name, equals(original.name));
      expect(decoded.reversePass1, equals(original.reversePass1));
      expect(decoded.reversePass2, equals(original.reversePass2));
      expect(
        decoded.rotatePass2ForLongEdge,
        equals(original.rotatePass2ForLongEdge),
      );
      expect(decoded.padOddPageWithBlank, equals(original.padOddPageWithBlank));
      expect(decoded.isCalibrated, isTrue);
    });

    test('rejects unrelated or malformed QR payloads', () {
      expect(ProfileQrCodec.tryDecode('https://example.com'), isNull);
      expect(ProfileQrCodec.tryDecode('FP:X:T'), isNull);
      expect(ProfileQrCodec.tryDecode('FP:PROF:1:Bad|2|0|0|1'), isNull);
    });
  });

  group('CommunityPrinters', () {
    test('finds popular Epson, HP, Canon, and Brother models', () {
      expect(CommunityPrinters.search('L3250'), isNotEmpty);
      expect(CommunityPrinters.search('hp deskjet'), isNotEmpty);
      expect(CommunityPrinters.search('canon g3010'), isNotEmpty);
      expect(CommunityPrinters.search('brother'), isNotEmpty);
      expect(CommunityPrinters.search('nonexistent_xyz_999'), isEmpty);
    });
  });
}
