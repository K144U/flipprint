import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/print_checkpoint.dart';

/// Persists the active [PrintCheckpoint] and stores a protected copy of the
/// active PDF inside Application Support storage so Android/iOS cache sweeps
/// or app restarts cannot lose an in-progress 2-sided print job.
class CheckpointRepository {
  static const _activeCheckpointKey = 'flipprint_active_checkpoint_v1';

  Future<String> persistActiveJobPdf(String sourcePath) async {
    final supportDir = await getApplicationSupportDirectory();
    final jobDir = Directory('${supportDir.path}${Platform.pathSeparator}active_job');
    if (!await jobDir.exists()) {
      await jobDir.create(recursive: true);
    }

    final targetPath =
        '${jobDir.path}${Platform.pathSeparator}active_document.pdf';
    if (File(sourcePath).absolute.path == File(targetPath).absolute.path) {
      return targetPath;
    }

    await File(sourcePath).copy(targetPath);
    return targetPath;
  }

  Future<void> saveCheckpoint(PrintCheckpoint checkpoint) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_activeCheckpointKey, checkpoint.encode());
  }

  Future<PrintCheckpoint?> loadActiveCheckpoint() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_activeCheckpointKey);
    final checkpoint = PrintCheckpoint.tryDecode(raw);
    if (checkpoint == null) return null;

    // Verify persisted PDF still exists on disk before offering resume.
    if (!await File(checkpoint.pdfPath).exists()) {
      await clearCheckpoint();
      return null;
    }
    return checkpoint;
  }

  Future<void> clearCheckpoint() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_activeCheckpointKey);
  }
}
