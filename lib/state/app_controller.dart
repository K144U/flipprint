import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../core/engine/calibration_pdf_generator.dart';
import '../core/engine/duplex_planner.dart';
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

  PdfDocumentInfo? _document;
  Uint8List? _firstPageThumbnail;
  String? _incomingSourceLabel;
  String _pageRangeInput = '';
  String? _pageRangeError;
  DuplexPlan? _currentPlan;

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
  PdfDocumentInfo? get document => _document;
  Uint8List? get firstPageThumbnail => _firstPageThumbnail;
  String? get incomingSourceLabel => _incomingSourceLabel;
  String get pageRangeInput => _pageRangeInput;
  String? get pageRangeError => _pageRangeError;
  DuplexPlan? get currentPlan => _currentPlan;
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

  Future<void> loadPdfFile(
    String filePath, {
    String? displayName,
    String? source,
  }) async {
    _setBusy(true, 'Analyzing & checkpointing PDF…');
    _errorMessage = null;
    try {
      // Persist a protected copy in ApplicationSupport so OS cache sweeps
      // never destroy an in-progress duplex print job.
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
      );
      _activeJobId = 'job_${DateTime.now().millisecondsSinceEpoch}';
      _incomingSourceLabel = _formatSourceLabel(source);
      _pageRangeInput = '';
      _pageRangeError = null;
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

  /// Restores an interrupted print job directly from the saved [PrintCheckpoint]
  /// — preserving the exact PDF, printer profile, page range, pass, and sheet counts!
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
      _pageRangeInput = cp.pageRangeInput;
      _pass1CompletedCount = cp.pass1CompletedCount;
      _pass2CompletedCount = cp.pass2CompletedCount;
      _document = PdfDocumentInfo(
        filePath: cp.pdfPath,
        displayName: cp.displayName,
        pageCount: info.pageCount > 0 ? info.pageCount : cp.totalDocumentPages,
        fileSizeBytes: info.fileSizeBytes,
        isEncrypted: info.isEncrypted,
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

  /// Closes the studio view while KEEPING any active unfinished checkpoint
  /// safely stored so you can still resume from the Home screen!
  void closeDocument({bool clearCheckpoint = false}) {
    _document = null;
    _firstPageThumbnail = null;
    _currentPlan = null;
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

  void setPageRangeInput(String value) {
    _pageRangeInput = value;
    _pass1CompletedCount = 0;
    _pass2CompletedCount = 0;
    _recomputePlan();
    _syncCheckpointIfOpen();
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

  /// Flips the 180° back rotation flag on [profile] when live camera
  /// verification catches an upside-down back side.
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

  /// Prints Pass 1 (or only the remaining Pass 1 pages if resuming after a jam!).
  Future<void> printPass1() async {
    final doc = _document;
    final plan = _currentPlan;
    if (doc == null || plan == null) return;

    final pagesToPrint = _pass1CompletedCount > 0
        ? DuplexPlanner.remainingPass1Pages(
            plan,
            completedCount: _pass1CompletedCount,
          )
        : plan.pass1Pages;

    if (pagesToPrint.isEmpty) {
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
          ? 'Preparing remaining ${pagesToPrint.length} front sheets…'
          : 'Preparing Front Side (Pass 1)…',
    );
    _errorMessage = null;
    try {
      final tempDir = await getTemporaryDirectory();
      final outPath =
          '${tempDir.path}${Platform.pathSeparator}flipprint_pass1_${DateTime.now().millisecondsSinceEpoch}.pdf';
      await _bridge.buildPassPdf(
        sourcePath: doc.filePath,
        outputPath: outPath,
        pages: pagesToPrint,
      );

      final cleanTitle = _stripPdfExtension(doc.displayName);
      final jobName = plan.isSinglePage
          ? cleanTitle
          : _pass1CompletedCount > 0
              ? '$cleanTitle (Pass 1 Resume)'
              : '$cleanTitle (Pass 1 - Front)';

      // Save checkpoint BEFORE launching Android/iOS print dialog so even if
      // the OS kills FlipPrint while printing, progress is already saved!
      await _persistCurrentCheckpoint(
        plan.needsPass2
            ? CheckpointStage.waitingToFlip
            : CheckpointStage.completed,
        overridePass1Completed: plan.pass1Pages.length,
      );

      _setBusy(false);
      await _bridge.printPdf(pdfPath: outPath, jobName: jobName);

      _pass1CompletedCount = plan.pass1Pages.length;
      _stage = plan.needsPass2
          ? PrintPassStage.waitingToFlip
          : PrintPassStage.completed;
      if (_stage == PrintPassStage.completed) {
        await discardSavedCheckpoint();
      }
      notifyListeners();
    } catch (e) {
      _errorMessage = 'Could not print Pass 1: $e';
      _setBusy(false);
    }
  }

  /// Prints Pass 2 (or only the remaining Pass 2 back pages if resuming after a jam!).
  Future<void> printPass2() async {
    final doc = _document;
    final plan = _currentPlan;
    if (doc == null || plan == null || !plan.needsPass2) return;

    final pagesToPrint = _pass2CompletedCount > 0
        ? DuplexPlanner.remainingPass2Pages(
            plan,
            completedCount: _pass2CompletedCount,
          )
        : plan.pass2Pages;

    if (pagesToPrint.isEmpty) {
      _stage = PrintPassStage.completed;
      await discardSavedCheckpoint();
      notifyListeners();
      return;
    }

    _setBusy(
      true,
      _pass2CompletedCount > 0
          ? 'Preparing remaining ${pagesToPrint.length} back pages…'
          : 'Preparing Back Side (Pass 2)…',
    );
    _errorMessage = null;
    try {
      final tempDir = await getTemporaryDirectory();
      final outPath =
          '${tempDir.path}${Platform.pathSeparator}flipprint_pass2_${DateTime.now().millisecondsSinceEpoch}.pdf';
      await _bridge.buildPassPdf(
        sourcePath: doc.filePath,
        outputPath: outPath,
        pages: pagesToPrint,
      );

      final cleanTitle = _stripPdfExtension(doc.displayName);
      final jobName = _pass2CompletedCount > 0
          ? '$cleanTitle (Pass 2 Resume)'
          : '$cleanTitle (Pass 2 - Back)';

      _setBusy(false);
      await _bridge.printPdf(pdfPath: outPath, jobName: jobName);

      _pass2CompletedCount = plan.pass2Pages.length;
      _stage = PrintPassStage.completed;
      // Keep checkpoint until user confirms completion or prints next PDF,
      // in case printer jammed during Pass 2 and they tap "Printer Jammed"!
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

  /// Records a mid-Pass-1 printer error after [cleanlyPrintedCount] sheets,
  /// saves the checkpoint immediately, and resumes printing ONLY remaining fronts.
  Future<void> recoverPass1FromSheet(int cleanlyPrintedCount) async {
    final plan = _currentPlan;
    if (plan == null) return;
    _pass1CompletedCount = cleanlyPrintedCount.clamp(0, plan.pass1Pages.length);
    _stage = PrintPassStage.readyForPass1;
    await _persistCurrentCheckpoint(
      _pass1CompletedCount > 0
          ? CheckpointStage.pass1Interrupted
          : CheckpointStage.readyForPass1,
    );
    notifyListeners();
    await printPass1();
  }

  /// Records a mid-Pass-2 printer error after [cleanlyPrintedCount] back pages,
  /// saves the checkpoint immediately, and resumes printing ONLY remaining backs.
  Future<void> recoverPass2FromCount(int cleanlyPrintedCount) async {
    final plan = _currentPlan;
    if (plan == null) return;
    _pass2CompletedCount = cleanlyPrintedCount.clamp(0, plan.pass2Pages.length);
    _stage = PrintPassStage.waitingToFlip;
    await _persistCurrentCheckpoint(
      _pass2CompletedCount > 0
          ? CheckpointStage.pass2Interrupted
          : CheckpointStage.waitingToFlip,
    );
    notifyListeners();
    await printPass2();
  }

  /// Prints Front (or Back) of ONE single damaged physical sheet (`sheetNumber`, 1-based).
  Future<void> reprintSingleSheet({
    required int sheetNumber,
    required bool printBack,
  }) async {
    final doc = _document;
    final plan = _currentPlan;
    if (doc == null || plan == null) return;

    final miniPlan = DuplexPlanner.createSingleSheetReprintPlan(
      plan: plan,
      sheetNumber: sheetNumber,
    );
    final pages = printBack ? miniPlan.pass2Pages : miniPlan.pass1Pages;
    if (pages.isEmpty) return;

    _setBusy(
      true,
      'Preparing Sheet $sheetNumber (${printBack ? "Back" : "Front"})…',
    );
    _errorMessage = null;
    try {
      final tempDir = await getTemporaryDirectory();
      final outPath =
          '${tempDir.path}${Platform.pathSeparator}flipprint_reprint_s${sheetNumber}_${printBack ? "b" : "f"}_${DateTime.now().millisecondsSinceEpoch}.pdf';
      await _bridge.buildPassPdf(
        sourcePath: doc.filePath,
        outputPath: outPath,
        pages: pages,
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
    if (_document == null || _currentPlan == null) return;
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
    final plan = _currentPlan;
    if (doc == null || plan == null) return;

    final cp = PrintCheckpoint(
      jobId: _activeJobId ?? 'job_${DateTime.now().millisecondsSinceEpoch}',
      pdfPath: doc.filePath,
      displayName: doc.displayName,
      totalDocumentPages: doc.pageCount,
      profileId: activeProfile.id,
      bindingEdge: _bindingEdge,
      pageRangeInput: _pageRangeInput,
      selectedZeroBasedPages: plan.selectedSourcePages,
      stage: cpStage,
      pass1CompletedCount: overridePass1Completed ?? _pass1CompletedCount,
      pass2CompletedCount: overridePass2Completed ?? _pass2CompletedCount,
      updatedAt: DateTime.now(),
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
      _currentPlan = null;
      _pageRangeError = null;
      return;
    }

    final parsed = PageRangeParser.parse(
      _pageRangeInput,
      totalPages: doc.pageCount,
    );
    if (!parsed.isValid) {
      _pageRangeError = parsed.errorMessage;
      _currentPlan = null;
      return;
    }

    _pageRangeError = null;
    _currentPlan = DuplexPlanner.createPlan(
      selectedZeroBasedPages: parsed.zeroBasedPages,
      profile: activeProfile,
      bindingEdge: _bindingEdge,
    );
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
      'view' => 'Opened with FlipPrint',
      'ios_open_in' => 'Opened from iOS Share / Files',
      _ => null,
    };
  }
}
