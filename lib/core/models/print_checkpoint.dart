import 'dart:convert';

import 'printer_profile.dart';

/// Persistent lifecycle stage of an active 2-pass manual duplex job.
enum CheckpointStage {
  readyForPass1,
  pass1Interrupted,
  waitingToFlip,
  pass2Interrupted,
  completed,
}

/// Snapshot of an in-progress duplex print job persisted to disk so a printer
/// error, paper jam, app crash, or phone restart NEVER wastes paper or progress.
class PrintCheckpoint {
  const PrintCheckpoint({
    required this.jobId,
    required this.pdfPath,
    required this.displayName,
    required this.totalDocumentPages,
    required this.profileId,
    required this.bindingEdge,
    required this.pageRangeInput,
    required this.selectedZeroBasedPages,
    required this.stage,
    required this.pass1CompletedCount,
    required this.pass2CompletedCount,
    required this.updatedAt,
  });

  final String jobId;
  final String pdfPath;
  final String displayName;
  final int totalDocumentPages;
  final String profileId;
  final BindingEdge bindingEdge;
  final String pageRangeInput;
  final List<int> selectedZeroBasedPages;
  final CheckpointStage stage;

  /// How many Pass 1 (Front) sheets printed cleanly before interruption/completion.
  final int pass1CompletedCount;

  /// How many Pass 2 (Back) pages printed cleanly before interruption/completion.
  final int pass2CompletedCount;

  final DateTime updatedAt;

  int get totalSheets => (selectedZeroBasedPages.length + 1) ~/ 2;
  bool get isResumable => stage != CheckpointStage.completed;

  String get statusHeadline {
    return switch (stage) {
      CheckpointStage.readyForPass1 =>
        'Ready for Pass 1 · $totalSheets ${totalSheets == 1 ? "sheet" : "sheets"}',
      CheckpointStage.pass1Interrupted =>
        'Pass 1 paused · $pass1CompletedCount of $totalSheets fronts printed',
      CheckpointStage.waitingToFlip =>
        'Pass 1 done · Ready to flip & print backs',
      CheckpointStage.pass2Interrupted =>
        'Pass 2 paused · $pass2CompletedCount back ${pass2CompletedCount == 1 ? "page" : "pages"} printed',
      CheckpointStage.completed => 'Completed',
    };
  }

  PrintCheckpoint copyWith({
    String? jobId,
    String? pdfPath,
    String? displayName,
    int? totalDocumentPages,
    String? profileId,
    BindingEdge? bindingEdge,
    String? pageRangeInput,
    List<int>? selectedZeroBasedPages,
    CheckpointStage? stage,
    int? pass1CompletedCount,
    int? pass2CompletedCount,
    DateTime? updatedAt,
  }) {
    return PrintCheckpoint(
      jobId: jobId ?? this.jobId,
      pdfPath: pdfPath ?? this.pdfPath,
      displayName: displayName ?? this.displayName,
      totalDocumentPages: totalDocumentPages ?? this.totalDocumentPages,
      profileId: profileId ?? this.profileId,
      bindingEdge: bindingEdge ?? this.bindingEdge,
      pageRangeInput: pageRangeInput ?? this.pageRangeInput,
      selectedZeroBasedPages:
          selectedZeroBasedPages ?? this.selectedZeroBasedPages,
      stage: stage ?? this.stage,
      pass1CompletedCount: pass1CompletedCount ?? this.pass1CompletedCount,
      pass2CompletedCount: pass2CompletedCount ?? this.pass2CompletedCount,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'jobId': jobId,
        'pdfPath': pdfPath,
        'displayName': displayName,
        'totalDocumentPages': totalDocumentPages,
        'profileId': profileId,
        'bindingEdge': bindingEdge.name,
        'pageRangeInput': pageRangeInput,
        'selectedZeroBasedPages': selectedZeroBasedPages,
        'stage': stage.name,
        'pass1CompletedCount': pass1CompletedCount,
        'pass2CompletedCount': pass2CompletedCount,
        'updatedAt': updatedAt.toIso8601String(),
      };

  String encode() => jsonEncode(toJson());

  static PrintCheckpoint? tryDecode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final stageName = map['stage'] as String? ?? '';
      final stage = CheckpointStage.values.firstWhere(
        (s) => s.name == stageName,
        orElse: () => CheckpointStage.readyForPass1,
      );
      final bindingName = map['bindingEdge'] as String? ?? '';
      final binding = bindingName == BindingEdge.shortEdge.name
          ? BindingEdge.shortEdge
          : BindingEdge.longEdge;
      return PrintCheckpoint(
        jobId: map['jobId'] as String,
        pdfPath: map['pdfPath'] as String,
        displayName: map['displayName'] as String,
        totalDocumentPages: (map['totalDocumentPages'] as num).toInt(),
        profileId: map['profileId'] as String,
        bindingEdge: binding,
        pageRangeInput: (map['pageRangeInput'] as String?) ?? '',
        selectedZeroBasedPages: (map['selectedZeroBasedPages'] as List<dynamic>)
            .map((e) => (e as num).toInt())
            .toList(),
        stage: stage,
        pass1CompletedCount: (map['pass1CompletedCount'] as num?)?.toInt() ?? 0,
        pass2CompletedCount: (map['pass2CompletedCount'] as num?)?.toInt() ?? 0,
        updatedAt: DateTime.tryParse(map['updatedAt'] as String? ?? '') ??
            DateTime.now(),
      );
    } catch (_) {
      return null;
    }
  }
}
