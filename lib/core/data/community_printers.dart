import '../models/printer_profile.dart';

class CommunityPrinterEntry {
  const CommunityPrinterEntry({
    required this.brand,
    required this.modelSeries,
    required this.isInkjet,
    required this.profile,
  });

  final String brand;
  final String modelSeries;
  final bool isInkjet;
  final PrinterProfile profile;

  String get fullName => '$brand $modelSeries';
}

/// Bundled offline open-source registry of popular single-sided consumer &
/// office printers so many users work out of the box (and can still run the
/// 2-sheet Calibration Wizard anytime to fine-tune).
class CommunityPrinters {
  const CommunityPrinters._();

  static const _inkjetFaceUpSteps = [
    'Take the entire printed stack from the front output tray — do not shuffle.',
    'Flip the stack left-to-right like turning a book page so blank sides face the print head.',
    'Slide neatly back into the paper tray and tap Print Back Side.',
  ];

  static const _rearTraySteps = [
    'Take the printed stack straight from the output tray in order.',
    'Flip the stack over so blank sides face forward in the rear top-feed tray.',
    'FlipPrint automatically handles page order & rotation.',
  ];

  static const _laserFaceDownSteps = [
    'Pick up the printed stack from the face-down output bin without reversing.',
    'Flip the stack horizontally so the blank sides face the toner drum.',
    'Place into the bottom cassette (Sheet 1 feeds first).',
  ];

  static final List<CommunityPrinterEntry> catalog = [
    // HP Inkjets & Smart Tank
    _ink('HP', 'DeskJet 2320 / 2331 / 2332', reverse2: true, rot180: false),
    _ink('HP', 'DeskJet 2720 / 2755 / 2775', reverse2: true, rot180: false),
    _ink('HP', 'DeskJet 4120 / 4155', reverse2: true, rot180: false),
    _ink('HP', 'Ink Tank 315 / 319 / 415 / 419', reverse2: true, rot180: false),
    _ink('HP', 'Smart Tank 515 / 580 / 585', reverse2: true, rot180: false),
    // HP Lasers
    _laser('HP', 'LaserJet 1020 / P1102 / P1108', reverse2: false, rot180: false),
    _laser('HP', 'LaserJet M111 / M141 / M1005', reverse2: false, rot180: false),
    // Epson EcoTank
    _rear('Epson', 'EcoTank L3110 / L3150', reverse2: true, rot180: false),
    _rear('Epson', 'EcoTank L3210 / L3250 / L3260', reverse2: true, rot180: false),
    _rear('Epson', 'EcoTank L130 / L220 / L380', reverse2: true, rot180: false),
    _rear('Epson', 'EcoTank ET-2800 / ET-2850', reverse2: true, rot180: false),
    // Canon PIXMA & imageCLASS
    _rear('Canon', 'PIXMA G2010 / G3010 / G3020', reverse2: true, rot180: false),
    _rear('Canon', 'PIXMA MG2570 / TS3320 / E470', reverse2: true, rot180: false),
    _rear('Canon', 'PIXMA G1010 / G2020', reverse2: true, rot180: true),
    _laser('Canon', 'imageCLASS LBP2900 / LBP6030', reverse2: false, rot180: false),
    // Brother InkTank & Laser
    _ink('Brother', 'DCP-T220 / T420W / T520W', reverse2: true, rot180: false),
    _laser('Brother', 'HL-1210W / HL-L2321D (Simplex)', reverse2: false, rot180: false),
    _laser('Brother', 'DCP-1510 / DCP-1616NW', reverse2: false, rot180: false),
    // Samsung / Pantum
    _laser('Samsung', 'Xpress M2020 / ML-2161', reverse2: false, rot180: false),
    _laser('Pantum', 'P2500W / M6550NW', reverse2: false, rot180: false),
  ];

  static List<CommunityPrinterEntry> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return catalog;
    final tokens = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    return catalog.where((entry) {
      final hay = '${entry.brand} ${entry.modelSeries}'.toLowerCase();
      return tokens.every(hay.contains);
    }).toList();
  }

  static CommunityPrinterEntry _ink(
    String brand,
    String model, {
    required bool reverse2,
    required bool rot180,
  }) {
    final slug = '${brand}_$model'.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return CommunityPrinterEntry(
      brand: brand,
      modelSeries: model,
      isInkjet: true,
      profile: PrinterProfile(
        id: 'community_$slug',
        name: '$brand $model',
        description: 'Community Inkjet preset (${reverse2 ? "Reverse" : "Same"} Pass 2)',
        reversePass1: false,
        reversePass2: reverse2,
        rotatePass2ForLongEdge: rot180,
        padOddPageWithBlank: true,
        reinsertHeadline: 'Flip stack left-to-right & reload',
        reinsertSteps: _inkjetFaceUpSteps,
        isCalibrated: false,
        isPreset: false,
      ),
    );
  }

  static CommunityPrinterEntry _rear(
    String brand,
    String model, {
    required bool reverse2,
    required bool rot180,
  }) {
    final slug = '${brand}_$model'.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return CommunityPrinterEntry(
      brand: brand,
      modelSeries: model,
      isInkjet: true,
      profile: PrinterProfile(
        id: 'community_$slug',
        name: '$brand $model',
        description:
            'Community Rear-Feed Inkjet (${rot180 ? "Auto-rotate 180°" : "Upright"})',
        reversePass1: false,
        reversePass2: reverse2,
        rotatePass2ForLongEdge: rot180,
        padOddPageWithBlank: true,
        reinsertHeadline: 'Flip stack & insert into rear tray',
        reinsertSteps: _rearTraySteps,
        isCalibrated: false,
        isPreset: false,
      ),
    );
  }

  static CommunityPrinterEntry _laser(
    String brand,
    String model, {
    required bool reverse2,
    required bool rot180,
  }) {
    final slug = '${brand}_$model'.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return CommunityPrinterEntry(
      brand: brand,
      modelSeries: model,
      isInkjet: false,
      profile: PrinterProfile(
        id: 'community_$slug',
        name: '$brand $model',
        description: 'Community Face-Down Laser preset (Same-order Pass 2)',
        reversePass1: false,
        reversePass2: reverse2,
        rotatePass2ForLongEdge: rot180,
        padOddPageWithBlank: true,
        reinsertHeadline: 'Flip stack & slide into tray',
        reinsertSteps: _laserFaceDownSteps,
        isCalibrated: false,
        isPreset: false,
      ),
    );
  }
}
