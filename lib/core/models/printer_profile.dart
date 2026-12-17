import 'dart:convert';

/// How the final double-sided stack is meant to be flipped when reading.
enum BindingEdge {
  /// Book / portrait-document style: flip pages left-to-right along the long edge.
  longEdge,

  /// Notepad / calendar / presentation style: flip pages bottom-to-top along the short edge.
  shortEdge,
}

extension BindingEdgeLabel on BindingEdge {
  String get title => switch (this) {
        BindingEdge.longEdge => 'Book (Long Edge)',
        BindingEdge.shortEdge => 'Flip-Up (Short Edge)',
      };

  String get subtitle => switch (this) {
        BindingEdge.longEdge => 'Turn pages left-to-right like a book',
        BindingEdge.shortEdge => 'Flip pages upward like a notepad',
      };
}

/// Captures the physical paper-feed kinematics of a specific single-sided printer.
///
/// Instead of relying on fragile printer-model databases, any printer on Earth
/// is fully characterized by these exact physical properties (either via a
/// preset or discovered in 30 seconds by the 2-sheet Calibration Wizard).
class PrinterProfile {
  const PrinterProfile({
    required this.id,
    required this.name,
    required this.description,
    required this.reversePass1,
    required this.reversePass2,
    required this.rotatePass2ForLongEdge,
    this.padOddPageWithBlank = true,
    required this.reinsertHeadline,
    required this.reinsertSteps,
    this.isCalibrated = false,
    this.isPreset = false,
  });

  final String id;
  final String name;
  final String description;

  /// If true, Pass 1 prints front pages in reverse order (e.g., 5, 3, 1).
  final bool reversePass1;

  /// If true, when the user reinserts the Pass 1 stack as-is without shuffling,
  /// the LAST sheet printed in Pass 1 feeds FIRST in Pass 2.
  final bool reversePass2;

  /// If true, reinserting the stack flips the top/bottom edge relative to Pass 1,
  /// so Pass 2 needs a 180-degree rotation for normal long-edge (book) binding.
  final bool rotatePass2ForLongEdge;

  /// When total page count is odd, automatically include a blank sheet on Pass 2
  /// for the final single-sided page so the user can put the ENTIRE stack back
  /// untouched without manually removing the last sheet.
  final bool padOddPageWithBlank;

  /// Short headline shown on the Pass 1 -> Pass 2 transition screen.
  final String reinsertHeadline;

  /// Concrete step-by-step instructions for flipping the paper stack.
  final List<String> reinsertSteps;

  /// Whether this profile was verified with the 2-sheet calibration wizard.
  final bool isCalibrated;

  /// Whether this profile is a built-in default preset.
  final bool isPreset;

  /// Computes the required rotation (0 or 180 degrees) for Pass 2 pages given
  /// the requested [binding] edge.
  int pass2RotationFor(BindingEdge binding) {
    final needs180 = switch (binding) {
      BindingEdge.longEdge => rotatePass2ForLongEdge,
      BindingEdge.shortEdge => !rotatePass2ForLongEdge,
    };
    return needs180 ? 180 : 0;
  }

  PrinterProfile copyWith({
    String? id,
    String? name,
    String? description,
    bool? reversePass1,
    bool? reversePass2,
    bool? rotatePass2ForLongEdge,
    bool? padOddPageWithBlank,
    String? reinsertHeadline,
    List<String>? reinsertSteps,
    bool? isCalibrated,
    bool? isPreset,
  }) {
    return PrinterProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      reversePass1: reversePass1 ?? this.reversePass1,
      reversePass2: reversePass2 ?? this.reversePass2,
      rotatePass2ForLongEdge:
          rotatePass2ForLongEdge ?? this.rotatePass2ForLongEdge,
      padOddPageWithBlank: padOddPageWithBlank ?? this.padOddPageWithBlank,
      reinsertHeadline: reinsertHeadline ?? this.reinsertHeadline,
      reinsertSteps: reinsertSteps ?? this.reinsertSteps,
      isCalibrated: isCalibrated ?? this.isCalibrated,
      isPreset: isPreset ?? this.isPreset,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'reversePass1': reversePass1,
        'reversePass2': reversePass2,
        'rotatePass2ForLongEdge': rotatePass2ForLongEdge,
        'padOddPageWithBlank': padOddPageWithBlank,
        'reinsertHeadline': reinsertHeadline,
        'reinsertSteps': reinsertSteps,
        'isCalibrated': isCalibrated,
        'isPreset': isPreset,
      };

  factory PrinterProfile.fromJson(Map<String, dynamic> json) {
    return PrinterProfile(
      id: json['id'] as String,
      name: json['name'] as String,
      description: (json['description'] as String?) ?? '',
      reversePass1: (json['reversePass1'] as bool?) ?? false,
      reversePass2: (json['reversePass2'] as bool?) ?? false,
      rotatePass2ForLongEdge: (json['rotatePass2ForLongEdge'] as bool?) ?? false,
      padOddPageWithBlank: (json['padOddPageWithBlank'] as bool?) ?? true,
      reinsertHeadline: (json['reinsertHeadline'] as String?) ??
          'Flip stack over & reload tray',
      reinsertSteps: (json['reinsertSteps'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [
            'Take the printed stack straight from the output tray.',
            'Keep all pages together in order.',
            'Flip the stack left-to-right like turning a book page.',
            'Place it back into the paper tray.',
          ],
      isCalibrated: (json['isCalibrated'] as bool?) ?? false,
      isPreset: (json['isPreset'] as bool?) ?? false,
    );
  }

  static String encodeList(List<PrinterProfile> profiles) =>
      jsonEncode(profiles.map((p) => p.toJson()).toList());

  static List<PrinterProfile> decodeList(String raw) {
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((e) => PrinterProfile.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Creates a calibrated profile from the 2-sheet Calibration Wizard answers.
  ///
  /// - [letterOnBackOfSheet1IsY]:
  ///   - `false` if letter `X` (1st back page) landed on Sheet `1` -> same order (`reversePass2 = false`).
  ///   - `true` if letter `Y` (2nd back page) landed on Sheet `1` -> reversed order (`reversePass2 = true`).
  /// - [arrowOnBackPointsDown]:
  ///   - `false` if when flipping Sheet `1` left-to-right like a book, the arrow points UP (`rotatePass2ForLongEdge = false`).
  ///   - `true` if the arrow points DOWN (`rotatePass2ForLongEdge = true`).
  factory PrinterProfile.fromCalibration({
    required String id,
    required String name,
    required bool letterOnBackOfSheet1IsY,
    required bool arrowOnBackPointsDown,
  }) {
    final orderLabel = letterOnBackOfSheet1IsY
        ? 'Reverse Pass 2'
        : 'Same-order Pass 2';
    final rotLabel = arrowOnBackPointsDown ? 'Auto-rotate 180°' : 'Upright';
    return PrinterProfile(
      id: id,
      name: name.trim().isEmpty ? 'My Calibrated Printer' : name.trim(),
      description: 'Calibrated ($orderLabel, $rotLabel)',
      reversePass1: false,
      reversePass2: letterOnBackOfSheet1IsY,
      rotatePass2ForLongEdge: arrowOnBackPointsDown,
      padOddPageWithBlank: true,
      reinsertHeadline: 'Use the exact flip you calibrated',
      reinsertSteps: const [
        'Take the entire printed stack straight from the output tray — do not shuffle or remove any sheet.',
        'Flip the stack over using the exact same flip motion you used during calibration.',
        'Place the stack neatly back into the input tray and tap Print Back Side.',
      ],
      isCalibrated: true,
      isPreset: false,
    );
  }

  /// Default built-in printer profiles covering the vast majority of consumer
  /// inkjet and laser printers out of the box.
  static const List<PrinterProfile> defaultPresets = [
    PrinterProfile(
      id: 'preset_inkjet_face_up',
      name: 'Standard Inkjet (Face-Up)',
      description:
          'Most HP DeskJet, Canon PIXMA, Epson EcoTank & front-tray inkjets.',
      reversePass1: false,
      reversePass2: true,
      rotatePass2ForLongEdge: false,
      padOddPageWithBlank: true,
      reinsertHeadline: 'Flip stack left-to-right & keep order',
      reinsertSteps: [
        'Pick up the entire stack from the output tray — do NOT reverse or remove any pages.',
        'Flip the stack horizontally (left-to-right, like turning a book page) so the blank sides face the print head.',
        'Place the stack straight back into the input tray.',
      ],
      isPreset: true,
    ),
    PrinterProfile(
      id: 'preset_laser_face_down',
      name: 'Standard Laser (Face-Down)',
      description:
          'Most HP LaserJet, Brother HL/DCP, Samsung & office laser printers.',
      reversePass1: false,
      reversePass2: false,
      rotatePass2ForLongEdge: false,
      padOddPageWithBlank: true,
      reinsertHeadline: 'Keep stack face-up/down flipped & reload',
      reinsertSteps: [
        'Take the printed stack from the face-down output bin without reordering.',
        'Flip the stack horizontally (left-to-right) so the blank side faces the printer roller/drum.',
        'Slide the stack into the input cassette (Page 1 will feed first).',
      ],
      isPreset: true,
    ),
    PrinterProfile(
      id: 'preset_rear_feed_inverted',
      name: 'Rear-Tray Inkjet (Auto-Rotate 180°)',
      description:
          'Vertical rear-feed printers where flipping the stack inverts top/bottom.',
      reversePass1: false,
      reversePass2: true,
      rotatePass2ForLongEdge: true,
      padOddPageWithBlank: true,
      reinsertHeadline: 'Flip stack & insert into rear tray',
      reinsertSteps: [
        'Take the whole stack from the output tray in order.',
        'Flip the stack over so the blank sides face forward in the rear tray.',
        'FlipPrint automatically rotates the back pages 180° so every page reads right-side-up.',
      ],
      isPreset: true,
    ),
  ];
}
