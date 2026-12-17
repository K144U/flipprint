import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../core/engine/calibration_pdf_generator.dart';
import '../core/engine/image_to_pdf_converter.dart';
import '../core/engine/imposition_planner.dart';
import '../core/engine/page_range_parser.dart';
import '../core/models/print_checkpoint.dart';
import '../core/models/printer_profile.dart';
import '../core/services/checkpoint_repository.dart';
import '../core/services/native_duplex_bridge.dart';
import '../core/services/profile_repository.dart';

enum PrintPassStage {
  readyForPass1,
  waitingToFlip,
  completed,
}

class FlipPrintController extends ChangeNotifier {
  FlipPrintController({
    ProfileRepository? repository,
    CheckpointRepository? checkpointRepository,
    NativeDuplexBridge? bridge,
  })  : _repository = repository ?? ProfileRepository(),
        _checkpointRepo = checkpointRepository ?? CheckpointRepository(),
        _bridge = bridge ?? NativeDuplexBridge.instance;

  final ProfileRepository _repository;
  final CheckpointRepository _checkpointRepo;
  final NativeDuplexBridge _bridge;

  StreamSubscription<IncomingPdfEvent>? _incomingSub;

  List<PrinterProfile> _profiles = List.of(PrinterProfile.defaultPresets);
  String _activeProfileId = PrinterProfile.defaultPresets.first.id;
  BindingEdge _bindingEdge = BindingEdge.longEdge;
  ImpositionMode _impositionMode = ImpositionMode.normal;
  int? _maxSheetsPerBatch;
  bool _autoAlignLandscape = false;

  PdfDocumentInfo? _document;
  Uint8List? _firstPageThumbnail;
  String? _incomingSourceLabel;
  String _pageRangeInput = '';
  String? _pageRangeError;
  List<PrintBatch> _batches = const [];
  int _currentBatchIndex = 0;

  PrintPassStage _stage = PrintPassStage.readyForPass1;
  String? _activeJobId;
  int _pass1CompletedCount = 0;
  int _pass2CompletedCount = 0;
  PrintCheckpoint? _savedCheckpoint;

  bool _isBusy = false;
  String? _busyMessage;
  String? _errorMessage;

  List<PrinterProfile> get profiles => List.unmodifiable(_profiles);
  PrinterProfile get activeProfile => _profiles.firstWhere(
        (p) => p.id == _activeProfileId,
        orElse: () => _profiles.first,
      );
  BindingEdge get bindingEdge => _bindingEdge;
  ImpositionMode get impositionMode => _impositionMode;
  int? get maxSheetsPerBatch => _maxSheetsPerBatch;
  bool get autoAlignLandscape => _autoAlignLandscape;
  PdfDocumentInfo? get document => _document;
  Uint8List? get firstPageThumbnail => _firstPageThumbnail;
  String? get incomingSourceLabel => _incomingSourceLabel;
  String get pageRangeInput => _pageRangeInput;
  String? get pageRangeError => _pageRangeError;

  List<PrintBatch> get batches => List.unmodifiable(_batches);
  int get currentBatchIndex => _currentBatchIndex;
  PrintBatch? get currentBatch => _batches.isEmpty
      ? null
      : _batches[_currentBatchIndex.clamp(0, _batches.length - 1)];
  ImposedDuplexPlan? get currentPlan => currentBatch?.plan;

  bool get hasMoreBatches =>
      _batches.length > 1 && _currentBatchIndex < _batches.length - 1;

  int get totalSheetsAcrossAllBatches =>
      _batches.fold<int>(0, (sum, b) => sum + b.plan.totalSheets);

  int get totalSelectedPagesAcrossAllBatches =>
      _batches.fold<int>(0, (sum, b) => sum + b.plan.totalSelectedPages);

  int get totalSheetsSavedAcrossAllBatches {
    final p = totalSelectedPagesAcrossAllBatches;
    final s = totalSheetsAcrossAllBatches;
    return p > s ? p - s : 0;
  }

  /// Suggests Safe Batch Mode when a single pass exceeds 12 physical sheets.
  bool get shouldSuggestBatching =>
      _impositionMode != ImpositionMode.booklet &&
      _maxSheetsPerBatch == null &&
      totalSheetsAcrossAllBatches > 12;

  /// Suggests a brief 10-second ink-dry countdown for likely inkjet profiles.
  bool get suggestsInkDryWait {
    final lower = '${activeProfile.name} ${activeProfile.description}'.toLowerCase();
    if (lower.contains('laser')) return false;
    return lower.contains('ink') ||
        lower.contains('deskjet') ||
        lower.contains('ecotank') ||
        lower.contains('pixma') ||
        activeProfile.reversePass2;
  }

  PrintPassStage get stage => _stage;
  int get pass1CompletedCount => _pass1CompletedCount;
  int get pass2CompletedCount => _pass2CompletedCount;
  PrintCheckpoint? get savedCheckpoint => _savedCheckpoint;
  bool get hasResumableCheckpoint =>
      _savedCheckpoint != null && _savedCheckpoint!.isResumable;
  bool get isBusy => _isBusy;
  String? get busyMessage => _busyMessage;
  String? get errorMessage => _errorMessage;

  Future<void> initialize() async {
    _profiles = await _repository.loadAllProfiles();
    _activeProfileId = await _repository.loadActiveProfileId();
    _bindingEdge = await _repository.loadDefaultBinding();
    try {
      _savedCheckpoint = await _checkpointRepo.loadActiveCheckpoint();
    } catch (_) {
      _savedCheckpoint = null;
    }
    notifyListeners();

    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      _incomingSub = _bridge.incomingPdfs.listen((event) {
        loadPdfFile(
          event.filePath,
          displayName: event.displayName,
          source: event.source,
        );
      });

      try {
        final initial = await _bridge.consumeInitialIncomingPdf();
        if (initial != null) {
          await loadPdfFile(
            initial.filePath,
            displayName: initial.displayName,
            source: initial.source,
          );
        }
      } catch (_) {
        // Ignore if native channel is unavailable (e.g. unit tests).
      }
    }
  }

  @override
  void dispose() {
    _incomingSub?.cancel();
    super.dispose();
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> pickPdfFromDevice() async {
    clearError();
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        withData: false,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      final path = file.path;
      if (path == null || path.isEmpty) {
        _errorMessage = 'Could not access the selected PDF file.';
        notifyListeners();
        return;
      }
      await loadPdfFile(path, displayName: file.name, source: 'picker');
    } catch (e) {
      _errorMessage = 'Failed to open file picker: $e';
      notifyListeners();
    }
  }

  /// Picks 1 or more photos (e.g. handwritten notes from WhatsApp/Gallery),
  /// packs them into a crisp A4 PDF, and opens them straight in Duplex Studio!
  Future<void> pickPhotosToPrint() async {
    clearError();
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: true,
        withData: false,
      );
      if (result == null || result.files.isEmpty) return;
      final paths = result.files
          .map((f) => f.path)
          .whereType<String>()
          .where((p) => p.isNotEmpty)
          .toList();
      if (paths.isEmpty) return;

      _setBusy(true, 'Converting ${paths.length} photo${paths.length == 1 ? "" : "s"} to PDF…');
      final tempDir = await getTemporaryDirectory();
      final outPdf =
          '${tempDir.path}${Platform.pathSeparator}flipprint_photos_${DateTime.now().millisecondsSinceEpoch}.pdf';
      await ImageToPdfConverter.convertImagesToPdf(
        imagePaths: paths,
        outputPath: outPdf,
      );

      final label = paths.length == 1
          ? 'Photo (1 page).pdf'
          : 'Photos (${paths.length} pages).pdf';
      await loadPdfFile(outPdf, displayName: label, source: 'share_photos');
    } catch (e) {
      _errorMessage = 'Could not convert photos to PDF: $e';
      _setBusy(false);
    }
  }

  Future<void> loadPdfFile(
    String filePath, {
    String? displayName,
    String? source,
  }) async {
    _setBusy(true, 'Analyzing & checkpointing PDF…');
    _errorMessage = null;
    try {
      String safePath = filePath;
      try {
        safePath = await _checkpointRepo.persistActiveJobPdf(filePath);
      } catch (_) {
        safePath = filePath;
      }

      final info = await _bridge.inspectPdf(
        safePath,
        fallbackDisplayName: displayName,
      );

      if (info.isEncrypted && info.pageCount == 0) {
        _errorMessage =
            'This PDF is password-protected. Please unlock it first, then open it in FlipPrint.';
        _setBusy(false);
        return;
      }
      if (info.pageCount <= 0) {
        _errorMessage = 'This PDF appears to have no printable pages.';
        _setBusy(false);
        return;
      }

      _document = PdfDocumentInfo(
        filePath: safePath,
        displayName: displayName ?? info.displayName,
        pageCount: info.pageCount,
        fileSizeBytes: info.fileSizeBytes,
        isEncrypted: info.isEncrypted,
        hasMixedOrientations: info.hasMixedOrientations,
      );
      _activeJobId = 'job_${DateTime.now().millisecondsSinceEpoch}';
      _incomingSourceLabel = _formatSourceLabel(source);
      _pageRangeInput = '';
      _pageRangeError = null;
      _impositionMode = ImpositionMode.normal;
      _maxSheetsPerBatch = null;
      _currentBatchIndex = 0;
      _autoAlignLandscape = false;
      _stage = PrintPassStage.readyForPass1;
      _pass1CompletedCount = 0;
      _pass2CompletedCount = 0;
      _firstPageThumbnail = null;
      _recomputePlan();
      await _persistCurrentCheckpoint(CheckpointStage.readyForPass1);
      notifyListeners();

      _fetchThumbnailAsync(safePath);
    } catch (e) {
      _errorMessage = 'Could not load PDF: $e';
    } finally {
      _setBusy(false);
    }
  }

  Future<void> resumeFromSavedCheckpoint() async {
    final cp = _savedCheckpoint;
    if (cp == null) return;

    _setBusy(true, 'Restoring checkpoint…');
    _errorMessage = null;
    try {
      final info = await _bridge.inspectPdf(
        cp.pdfPath,
        fallbackDisplayName: cp.displayName,
      );

      _activeJobId = cp.jobId;
      _activeProfileId = _profiles.any((p) => p.id == cp.profileId)
          ? cp.profileId
          : _profiles.first.id;
      _bindingEdge = cp.bindingEdge;
      _impositionMode = cp.impositionMode;
      _maxSheetsPerBatch = cp.maxSheetsPerBatch;
      _currentBatchIndex = cp.currentBatchIndex;
      _autoAlignLandscape = cp.autoAlignLandscape;
      _pageRangeInput = cp.pageRangeInput;
      _pass1CompletedCount = cp.pass1CompletedCount;
      _pass2CompletedCount = cp.pass2CompletedCount;
      _document = PdfDocumentInfo(
        filePath: cp.pdfPath,
        displayName: cp.displayName,
        pageCount: info.pageCount > 0 ? info.pageCount : cp.totalDocumentPages,
        fileSizeBytes: info.fileSizeBytes,
        isEncrypted: info.isEncrypted,
        hasMixedOrientations: info.hasMixedOrientations,
      );
      _incomingSourceLabel = 'Resumed from Checkpoint';
      _stage = switch (cp.stage) {
        CheckpointStage.readyForPass1 ||
        CheckpointStage.pass1Interrupted =>
          PrintPassStage.readyForPass1,
        CheckpointStage.waitingToFlip ||
        CheckpointStage.pass2Interrupted =>
          PrintPassStage.waitingToFlip,
        CheckpointStage.completed => PrintPassStage.completed,
      };
      _firstPageThumbnail = null;
      _recomputePlan();
      if (_currentBatchIndex >= _batches.length && _batches.isNotEmpty) {
        _currentBatchIndex = _batches.length - 1;
      }
      notifyListeners();

      _fetchThumbnailAsync(cp.pdfPath);
    } catch (e) {
      _errorMessage = 'Could not restore saved checkpoint: $e';
      await discardSavedCheckpoint();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> discardSavedCheckpoint() async {
    _savedCheckpoint = null;
    await _checkpointRepo.clearCheckpoint();
    notifyListeners();
  }

  void closeDocument({bool clearCheckpoint = false}) {
    _document = null;
    _firstPageThumbnail = null;
    _batches = const [];
    _currentBatchIndex = 0;
    _incomingSourceLabel = null;
    _pageRangeInput = '';
    _pageRangeError = null;
    _stage = PrintPassStage.readyForPass1;
    _errorMessage = null;
    if (clearCheckpoint) {
      _savedCheckpoint = null;
      _checkpointRepo.clearCheckpoint();
    }
    notifyListeners();
  }

  Future<void> selectProfile(String profileId) async {
    _activeProfileId = profileId;
    await _repository.saveActiveProfileId(profileId);
    _recomputePlan();
    await _syncCheckpointIfOpen();
    notifyListeners();
  }

  Future<void> setBindingEdge(BindingEdge edge) async {
    _bindingEdge = edge;
    await _repository.saveDefaultBinding(edge);
    _recomputePlan();
    await _syncCheckpointIfOpen();
    notifyListeners();
  }

  Future<void> setImpositionMode(ImpositionMode mode) async {
    _impositionMode = mode;
    if (mode == ImpositionMode.booklet) {
      _maxSheetsPerBatch = null;
    }
    _currentBatchIndex = 0;
    _pass1CompletedCount = 0;
    _pass2CompletedCount = 0;
    _stage = PrintPassStage.readyForPass1;
    _recomputePlan();
    await _syncCheckpointIfOpen();
    notifyListeners();
  }

  Future<void> setMaxSheetsPerBatch(int? sheets) async {
    _maxSheetsPerBatch = (sheets != null && sheets > 0) ? sheets : null;
    _currentBatchIndex = 0;
    _pass1CompletedCount = 0;
    _pass2CompletedCount = 0;
    _stage = PrintPassStage.readyForPass1;
    _recomputePlan();
    await _syncCheckpointIfOpen();
    notifyListeners();
  }

  Future<void> setAutoAlignLandscape(bool enabled) async {
    _autoAlignLandscape = enabled;
    await _syncCheckpointIfOpen();
    notifyListeners();
  }

  void setPageRangeInput(String value) {
    _pageRangeInput = value;
    _currentBatchIndex = 0;
    _pass1CompletedCount = 0;
    _pass2CompletedCount = 0;
    _recomputePlan();
    _syncCheckpointIfOpen();
    notifyListeners();
  }

  Future<void> advanceToNextBatch() async {
    if (!hasMoreBatches) return;
    _currentBatchIndex++;
    _pass1CompletedCount = 0;
    _pass2CompletedCount = 0;
    _stage = PrintPassStage.readyForPass1;
    await _persistCurrentCheckpoint(CheckpointStage.readyForPass1);
    notifyListeners();
  }

  Future<void> saveCustomProfile(PrinterProfile profile) async {
    await _repository.saveCustomProfile(profile);
    _profiles = await _repository.loadAllProfiles();
    _activeProfileId = profile.id;
    _recomputePlan();
    await _syncCheckpointIfOpen();
    notifyListeners();
  }

  Future<PrinterProfile> autoFixProfileRotation(PrinterProfile profile) async {
    final fixed = profile.copyWith(
      rotatePass2ForLongEdge: !profile.rotatePass2ForLongEdge,
      description:
          'Calibrated (${profile.reversePass2 ? "Reverse Pass 2" : "Same-order Pass 2"}, '
          '${!profile.rotatePass2ForLongEdge ? "Auto-rotate 180°" : "Upright"})',
      isCalibrated: true,
      isPreset: false,
    );
    await saveCustomProfile(fixed);
    return fixed;
  }

  Future<void> deleteCustomProfile(String profileId) async {
    await _repository.deleteCustomProfile(profileId);
    _profiles = await _repository.loadAllProfiles();
    _activeProfileId = await _repository.loadActiveProfileId();
    _recomputePlan();
    notifyListeners();
  }

  Future<void> printPass1() async {
    final doc = _document;
    final batch = currentBatch;
    if (doc == null || batch == null) return;
    final plan = batch.plan;

    final sidesToPrint = _pass1CompletedCount > 0
        ? ImpositionPlanner.remainingPass1Sides(
            plan,
            completedCount: _pass1CompletedCount,
          )
        : plan.pass1Sides;

    if (sidesToPrint.isEmpty) {
      _stage = plan.needsPass2
          ? PrintPassStage.waitingToFlip
          : PrintPassStage.completed;
      await _persistCurrentCheckpoint(
        plan.needsPass2
            ? CheckpointStage.waitingToFlip
            : CheckpointStage.completed,
      );
      notifyListeners();
      return;
    }

    _setBusy(
      true,
      _pass1CompletedCount > 0
          ? 'Preparing remaining ${sidesToPrint.length} front sheets…'
          : 'Preparing Front Side (Pass 1)…',
    );
    _errorMessage = null;
    try {
      final tempDir = await getTemporaryDirectory();
      final outPath =
          '${tempDir.path}${Platform.pathSeparator}flipprint_pass1_${DateTime.now().millisecondsSinceEpoch}.pdf';
      await _bridge.buildImposedPassPdf(
        sourcePath: doc.filePath,
        outputPath: outPath,
        sides: sidesToPrint,
        autoAlignLandscape: _autoAlignLandscape,
      );

      final cleanTitle = _stripPdfExtension(doc.displayName);
      final batchTag =
          batch.totalBatches > 1 ? ' B${batch.batchNumber}/${batch.totalBatches}' : '';
      final jobName = plan.isSinglePassOnly
          ? '$cleanTitle$batchTag'
          : _pass1CompletedCount > 0
              ? '$cleanTitle$batchTag (Pass 1 Resume)'
              : '$cleanTitle$batchTag (Pass 1 - Front)';

      await _persistCurrentCheckpoint(
        plan.needsPass2
            ? CheckpointStage.waitingToFlip
            : CheckpointStage.completed,
        overridePass1Completed: plan.pass1Sides.length,
      );

      _setBusy(false);
      await _bridge.printPdf(pdfPath: outPath, jobName: jobName);

      _pass1CompletedCount = plan.pass1Sides.length;
      _stage = plan.needsPass2
          ? PrintPassStage.waitingToFlip
          : PrintPassStage.completed;
      if (_stage == PrintPassStage.completed && !hasMoreBatches) {
        await discardSavedCheckpoint();
      }
      notifyListeners();
    } catch (e) {
      _errorMessage = 'Could not print Pass 1: $e';
      _setBusy(false);
    }
  }

  Future<void> printPass2() async {
    final doc = _document;
    final batch = currentBatch;
    if (doc == null || batch == null || !batch.plan.needsPass2) return;
    final plan = batch.plan;

    final sidesToPrint = _pass2CompletedCount > 0
        ? ImpositionPlanner.remainingPass2Sides(
            plan,
            completedCount: _pass2CompletedCount,
          )
        : plan.pass2Sides;

    if (sidesToPrint.isEmpty) {
      _stage = PrintPassStage.completed;
      notifyListeners();
      return;
    }

    _setBusy(
      true,
      _pass2CompletedCount > 0
          ? 'Preparing remaining ${sidesToPrint.length} back sides…'
          : 'Preparing Back Side (Pass 2)…',
    );
    _errorMessage = null;
    try {
      final tempDir = await getTemporaryDirectory();
      final outPath =
          '${tempDir.path}${Platform.pathSeparator}flipprint_pass2_${DateTime.now().millisecondsSinceEpoch}.pdf';
      await _bridge.buildImposedPassPdf(
        sourcePath: doc.filePath,
        outputPath: outPath,
        sides: sidesToPrint,
        autoAlignLandscape: _autoAlignLandscape,
      );

      final cleanTitle = _stripPdfExtension(doc.displayName);
      final batchTag =
          batch.totalBatches > 1 ? ' B${batch.batchNumber}/${batch.totalBatches}' : '';
      final jobName = _pass2CompletedCount > 0
          ? '$cleanTitle$batchTag (Pass 2 Resume)'
          : '$cleanTitle$batchTag (Pass 2 - Back)';

      _setBusy(false);
      await _bridge.printPdf(pdfPath: outPath, jobName: jobName);

      _pass2CompletedCount = plan.pass2Sides.length;
      _stage = PrintPassStage.completed;
      await _persistCurrentCheckpoint(
        CheckpointStage.waitingToFlip,
        overridePass2Completed: 0,
      );
      notifyListeners();
    } catch (e) {
      _errorMessage = 'Could not print Pass 2: $e';
      _setBusy(false);
    }
  }

  Future<void> recoverPass1FromSheet(int cleanlyPrintedCount) async {
    final plan = currentPlan;
    if (plan == null) return;
    _pass1CompletedCount = cleanlyPrintedCount.clamp(0, plan.pass1Sides.length);
    _stage = PrintPassStage.readyForPass1;
    await _persistCurrentCheckpoint(
      _pass1CompletedCount > 0
          ? CheckpointStage.pass1Interrupted
          : CheckpointStage.readyForPass1,
    );
    notifyListeners();
    await printPass1();
  }

  Future<void> recoverPass2FromCount(int cleanlyPrintedCount) async {
    final plan = currentPlan;
    if (plan == null) return;
    _pass2CompletedCount = cleanlyPrintedCount.clamp(0, plan.pass2Sides.length);
    _stage = PrintPassStage.waitingToFlip;
    await _persistCurrentCheckpoint(
      _pass2CompletedCount > 0
          ? CheckpointStage.pass2Interrupted
          : CheckpointStage.waitingToFlip,
    );
    notifyListeners();
    await printPass2();
  }

  Future<void> reprintSingleSheet({
    required int sheetNumber,
    required bool printBack,
  }) async {
    final doc = _document;
    final plan = currentPlan;
    if (doc == null || plan == null) return;

    final miniPlan = ImpositionPlanner.createSingleSheetReprintPlan(
      plan: plan,
      sheetNumber: sheetNumber,
    );
    final sides = printBack ? miniPlan.pass2Sides : miniPlan.pass1Sides;
    if (sides.isEmpty) return;

    _setBusy(
      true,
      'Preparing Sheet $sheetNumber (${printBack ? "Back" : "Front"})…',
    );
    _errorMessage = null;
    try {
      final tempDir = await getTemporaryDirectory();
      final outPath =
          '${tempDir.path}${Platform.pathSeparator}flipprint_reprint_s${sheetNumber}_${printBack ? "b" : "f"}_${DateTime.now().millisecondsSinceEpoch}.pdf';
      await _bridge.buildImposedPassPdf(
        sourcePath: doc.filePath,
        outputPath: outPath,
        sides: sides,
        autoAlignLandscape: _autoAlignLandscape,
      );
      _setBusy(false);
      await _bridge.printPdf(
        pdfPath: outPath,
        jobName:
            '${_stripPdfExtension(doc.displayName)} (Sheet $sheetNumber ${printBack ? "Back" : "Front"})',
      );
    } catch (e) {
      _errorMessage = 'Could not reprint Sheet $sheetNumber: $e';
      _setBusy(false);
    }
  }

  Future<void> markJobFullyFinished() async {
    await discardSavedCheckpoint();
    closeDocument(clearCheckpoint: true);
  }

  void resetStageToPass1() {
    _stage = PrintPassStage.readyForPass1;
    _pass1CompletedCount = 0;
    _pass2CompletedCount = 0;
    _persistCurrentCheckpoint(CheckpointStage.readyForPass1);
    notifyListeners();
  }

  Future<void> printCalibrationPass1() async {
    _setBusy(true, 'Generating Calibration Pass 1…');
    _errorMessage = null;
    try {
      final bytes = await CalibrationPdfGenerator.buildPass1Pdf();
      final tempDir = await getTemporaryDirectory();
      final file = File(
        '${tempDir.path}${Platform.pathSeparator}flipprint_cal_pass1.pdf',
      );
      await file.writeAsBytes(bytes, flush: true);
      _setBusy(false);
      await _bridge.printPdf(
        pdfPath: file.path,
        jobName: 'FlipPrint Calibration Pass 1 (Front)',
      );
    } catch (e) {
      _errorMessage = 'Could not print calibration pass 1: $e';
      _setBusy(false);
    }
  }

  Future<void> printCalibrationPass2() async {
    _setBusy(true, 'Generating Calibration Pass 2…');
    _errorMessage = null;
    try {
      final bytes = await CalibrationPdfGenerator.buildPass2Pdf();
      final tempDir = await getTemporaryDirectory();
      final file = File(
        '${tempDir.path}${Platform.pathSeparator}flipprint_cal_pass2.pdf',
      );
      await file.writeAsBytes(bytes, flush: true);
      _setBusy(false);
      await _bridge.printPdf(
        pdfPath: file.path,
        jobName: 'FlipPrint Calibration Pass 2 (Back)',
      );
    } catch (e) {
      _errorMessage = 'Could not print calibration pass 2: $e';
      _setBusy(false);
    }
  }

  Future<void> printVerificationFront() async {
    _setBusy(true, 'Generating Verification Front…');
    _errorMessage = null;
    try {
      final bytes = await CalibrationPdfGenerator.buildVerificationFrontPdf();
      final tempDir = await getTemporaryDirectory();
      final file = File(
        '${tempDir.path}${Platform.pathSeparator}flipprint_verify_front.pdf',
      );
      await file.writeAsBytes(bytes, flush: true);
      _setBusy(false);
      await _bridge.printPdf(
        pdfPath: file.path,
        jobName: 'FlipPrint Verification Front',
      );
    } catch (e) {
      _errorMessage = 'Could not print verification front: $e';
      _setBusy(false);
    }
  }

  Future<void> printVerificationBack(PrinterProfile profile) async {
    _setBusy(true, 'Generating Verification Back…');
    _errorMessage = null;
    try {
      final bytes = await CalibrationPdfGenerator.buildVerificationBackPdf(
        rotate180: profile.rotatePass2ForLongEdge,
      );
      final tempDir = await getTemporaryDirectory();
      final file = File(
        '${tempDir.path}${Platform.pathSeparator}flipprint_verify_back.pdf',
      );
      await file.writeAsBytes(bytes, flush: true);
      _setBusy(false);
      await _bridge.printPdf(
        pdfPath: file.path,
        jobName: 'FlipPrint Verification Back',
      );
    } catch (e) {
      _errorMessage = 'Could not print verification back: $e';
      _setBusy(false);
    }
  }

  Future<void> openSystemPrintSettings() => _bridge.openSystemPrintSettings();

  void _fetchThumbnailAsync(String filePath) {
    _bridge.renderPageThumbnail(filePath, 0, maxWidth: 320).then((png) {
      if (_document?.filePath == filePath && png != null) {
        _firstPageThumbnail = png;
        notifyListeners();
      }
    }).catchError((_) {});
  }

  Future<void> _syncCheckpointIfOpen() async {
    if (_document == null || _batches.isEmpty) return;
    final cpStage = switch (_stage) {
      PrintPassStage.readyForPass1 => _pass1CompletedCount > 0
          ? CheckpointStage.pass1Interrupted
          : CheckpointStage.readyForPass1,
      PrintPassStage.waitingToFlip => _pass2CompletedCount > 0
          ? CheckpointStage.pass2Interrupted
          : CheckpointStage.waitingToFlip,
      PrintPassStage.completed => CheckpointStage.completed,
    };
    await _persistCurrentCheckpoint(cpStage);
  }

  Future<void> _persistCurrentCheckpoint(
    CheckpointStage cpStage, {
    int? overridePass1Completed,
    int? overridePass2Completed,
  }) async {
    final doc = _document;
    if (doc == null || _batches.isEmpty) return;

    final allSelected =
        _batches.expand((b) => b.selectedSourcePages).toList(growable: false);

    final cp = PrintCheckpoint(
      jobId: _activeJobId ?? 'job_${DateTime.now().millisecondsSinceEpoch}',
      pdfPath: doc.filePath,
      displayName: doc.displayName,
      totalDocumentPages: doc.pageCount,
      profileId: activeProfile.id,
      bindingEdge: _bindingEdge,
      pageRangeInput: _pageRangeInput,
      selectedZeroBasedPages: allSelected,
      stage: cpStage,
      pass1CompletedCount: overridePass1Completed ?? _pass1CompletedCount,
      pass2CompletedCount: overridePass2Completed ?? _pass2CompletedCount,
      updatedAt: DateTime.now(),
      impositionMode: _impositionMode,
      maxSheetsPerBatch: _maxSheetsPerBatch,
      currentBatchIndex: _currentBatchIndex,
      autoAlignLandscape: _autoAlignLandscape,
    );
    _savedCheckpoint = cp;
    try {
      await _checkpointRepo.saveCheckpoint(cp);
    } catch (_) {
      // Ignore storage error cleanly in tests.
    }
  }

  void _recomputePlan() {
    final doc = _document;
    if (doc == null) {
      _batches = const [];
      _pageRangeError = null;
      return;
    }

    final parsed = PageRangeParser.parse(
      _pageRangeInput,
      totalPages: doc.pageCount,
    );
    if (!parsed.isValid) {
      _pageRangeError = parsed.errorMessage;
      _batches = const [];
      return;
    }

    _pageRangeError = null;
    _batches = ImpositionPlanner.createBatches(
      selectedZeroBasedPages: parsed.zeroBasedPages,
      profile: activeProfile,
      bindingEdge: _bindingEdge,
      mode: _impositionMode,
      maxSheetsPerBatch: _maxSheetsPerBatch,
    );
    if (_currentBatchIndex >= _batches.length) {
      _currentBatchIndex = 0;
    }
  }

  void _setBusy(bool value, [String? message]) {
    _isBusy = value;
    _busyMessage = value ? message : null;
    notifyListeners();
  }

  String _stripPdfExtension(String name) {
    if (name.toLowerCase().endsWith('.pdf')) {
      return name.substring(0, name.length - 4);
    }
    return name;
  }

  String? _formatSourceLabel(String? source) {
    return switch (source) {
      'print_service' => 'Received from Android Print Menu',
      'share' => 'Shared from another app',
      'share_photos' => 'Converted from Photos',
      'view' => 'Opened with FlipPrint',
      'ios_open_in' => 'Opened from iOS Share / Files',
      _ => null,
    };
  }
}
