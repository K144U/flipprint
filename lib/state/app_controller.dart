import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../core/engine/calibration_pdf_generator.dart';
import '../core/engine/duplex_planner.dart';
import '../core/engine/page_range_parser.dart';
import '../core/models/printer_profile.dart';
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
    NativeDuplexBridge? bridge,
  })  : _repository = repository ?? ProfileRepository(),
        _bridge = bridge ?? NativeDuplexBridge.instance;

  final ProfileRepository _repository;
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
  bool get isBusy => _isBusy;
  String? get busyMessage => _busyMessage;
  String? get errorMessage => _errorMessage;

  Future<void> initialize() async {
    _profiles = await _repository.loadAllProfiles();
    _activeProfileId = await _repository.loadActiveProfileId();
    _bindingEdge = await _repository.loadDefaultBinding();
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
    _setBusy(true, 'Analyzing PDF…');
    _errorMessage = null;
    try {
      final info = await _bridge.inspectPdf(
        filePath,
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
        filePath: info.filePath,
        displayName: displayName ?? info.displayName,
        pageCount: info.pageCount,
        fileSizeBytes: info.fileSizeBytes,
        isEncrypted: info.isEncrypted,
      );
      _incomingSourceLabel = _formatSourceLabel(source);
      _pageRangeInput = '';
      _pageRangeError = null;
      _stage = PrintPassStage.readyForPass1;
      _firstPageThumbnail = null;
      _recomputePlan();
      notifyListeners();

      // Fetch page 1 thumbnail asynchronously so document opens instantly.
      _bridge.renderPageThumbnail(info.filePath, 0, maxWidth: 320).then((png) {
        if (_document?.filePath == info.filePath && png != null) {
          _firstPageThumbnail = png;
          notifyListeners();
        }
      }).catchError((_) {});
    } catch (e) {
      _errorMessage = 'Could not load PDF: $e';
    } finally {
      _setBusy(false);
    }
  }

  void closeDocument() {
    _document = null;
    _firstPageThumbnail = null;
    _currentPlan = null;
    _incomingSourceLabel = null;
    _pageRangeInput = '';
    _pageRangeError = null;
    _stage = PrintPassStage.readyForPass1;
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> selectProfile(String profileId) async {
    _activeProfileId = profileId;
    await _repository.saveActiveProfileId(profileId);
    _recomputePlan();
    notifyListeners();
  }

  Future<void> setBindingEdge(BindingEdge edge) async {
    _bindingEdge = edge;
    await _repository.saveDefaultBinding(edge);
    _recomputePlan();
    notifyListeners();
  }

  void setPageRangeInput(String value) {
    _pageRangeInput = value;
    _recomputePlan();
    notifyListeners();
  }

  Future<void> saveCustomProfile(PrinterProfile profile) async {
    await _repository.saveCustomProfile(profile);
    _profiles = await _repository.loadAllProfiles();
    _activeProfileId = profile.id;
    _recomputePlan();
    notifyListeners();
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
    final plan = _currentPlan;
    if (doc == null || plan == null) return;

    _setBusy(true, 'Preparing Front Side (Pass 1)…');
    _errorMessage = null;
    try {
      final tempDir = await getTemporaryDirectory();
      final outPath =
          '${tempDir.path}${Platform.pathSeparator}flipprint_pass1_${DateTime.now().millisecondsSinceEpoch}.pdf';
      await _bridge.buildPassPdf(
        sourcePath: doc.filePath,
        outputPath: outPath,
        pages: plan.pass1Pages,
      );

      final cleanTitle = _stripPdfExtension(doc.displayName);
      final jobName = plan.isSinglePage
          ? cleanTitle
          : '$cleanTitle (Pass 1 - Front)';

      _setBusy(false);
      await _bridge.printPdf(pdfPath: outPath, jobName: jobName);

      _stage = plan.needsPass2
          ? PrintPassStage.waitingToFlip
          : PrintPassStage.completed;
      notifyListeners();
    } catch (e) {
      _errorMessage = 'Could not print Pass 1: $e';
      _setBusy(false);
    }
  }

  Future<void> printPass2() async {
    final doc = _document;
    final plan = _currentPlan;
    if (doc == null || plan == null || !plan.needsPass2) return;

    _setBusy(true, 'Preparing Back Side (Pass 2)…');
    _errorMessage = null;
    try {
      final tempDir = await getTemporaryDirectory();
      final outPath =
          '${tempDir.path}${Platform.pathSeparator}flipprint_pass2_${DateTime.now().millisecondsSinceEpoch}.pdf';
      await _bridge.buildPassPdf(
        sourcePath: doc.filePath,
        outputPath: outPath,
        pages: plan.pass2Pages,
      );

      final cleanTitle = _stripPdfExtension(doc.displayName);
      final jobName = '$cleanTitle (Pass 2 - Back)';

      _setBusy(false);
      await _bridge.printPdf(pdfPath: outPath, jobName: jobName);

      _stage = PrintPassStage.completed;
      notifyListeners();
    } catch (e) {
      _errorMessage = 'Could not print Pass 2: $e';
      _setBusy(false);
    }
  }

  void resetStageToPass1() {
    _stage = PrintPassStage.readyForPass1;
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

  Future<void> openSystemPrintSettings() => _bridge.openSystemPrintSettings();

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
