import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/app_controller.dart';
import '../widgets/animated_paper_flip.dart';
import '../widgets/printer_picker_sheet.dart';
import 'calibration_wizard_screen.dart';
import 'duplex_job_view.dart';
import 'profiles_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.controller,
  });

  final FlipPrintController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isAndroid = !kIsWeb && Platform.isAndroid;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final hasDoc = controller.document != null;
        final profile = controller.activeProfile;

        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.auto_stories_rounded,
                    color: scheme.onPrimary,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                const Text('FlipPrint'),
              ],
            ),
            actions: [
              // 1-tap Printer Profile pill right in the header
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: ActionChip(
                  onPressed: () => showPrinterPickerSheet(context, controller),
                  avatar: Icon(
                    profile.isCalibrated
                        ? Icons.verified_rounded
                        : Icons.print_rounded,
                    size: 16,
                    color: profile.isCalibrated
                        ? scheme.secondary
                        : scheme.primary,
                  ),
                  label: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 135),
                    child: Text(
                      profile.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  side: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.7),
                  ),
                  backgroundColor: scheme.surface,
                ),
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                if (controller.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Card(
                      color: scheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              color: scheme.onErrorContainer,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                controller.errorMessage!,
                                style: TextStyle(
                                  color: scheme.onErrorContainer,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: controller.clearError,
                              icon: Icon(
                                Icons.close_rounded,
                                color: scheme.onErrorContainer,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: hasDoc
                      ? DuplexJobView(controller: controller)
                      : _buildCleanHome(context, scheme, isAndroid),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCleanHome(
    BuildContext context,
    ColorScheme scheme,
    bool isAndroid,
  ) {
    final profile = controller.activeProfile;
    final checkpoint = controller.savedCheckpoint;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        children: [
          // Prominent Checkpoint Resume Card whenever an unfinished print exists!
          if (checkpoint != null && checkpoint.isResumable) ...[
            Card(
              color: scheme.secondaryContainer.withValues(alpha: 0.65),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.bookmark_added_rounded,
                          color: scheme.onSecondaryContainer,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Resume Saved Checkpoint',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: scheme.onSecondaryContainer,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Discard checkpoint',
                          onPressed: controller.discardSavedCheckpoint,
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: scheme.onSecondaryContainer,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      checkpoint.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: scheme.onSecondaryContainer,
                      ),
                    ),
                    Text(
                      checkpoint.statusHeadline,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSecondaryContainer.withValues(alpha: 0.85),
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        backgroundColor: scheme.secondary,
                        foregroundColor: scheme.onSecondary,
                      ),
                      onPressed: controller.isBusy
                          ? null
                          : controller.resumeFromSavedCheckpoint,
                      icon: const Icon(Icons.play_arrow_rounded, size: 20),
                      label: const Text('Resume Where You Left Off'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],

          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Tactile animated 3D sheet preview
                    const AnimatedPaperFlip(compact: true),
                    const SizedBox(height: 18),
                    Text(
                      'Print both sides\non any printer',
                      textAlign: TextAlign.center,
                      style:
                          Theme.of(context).textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                height: 1.15,
                                letterSpacing: -0.5,
                              ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Pick a PDF or share one from WhatsApp & Drive.\nFlipPrint handles the page order, blanks & flip.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.4,
                          ),
                    ),
                    const SizedBox(height: 26),

                    // Primary CTA
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: controller.isBusy
                            ? null
                            : controller.pickPdfFromDevice,
                        icon: controller.isBusy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.picture_as_pdf_rounded),
                        label: Text(
                          controller.isBusy
                              ? (controller.busyMessage ?? 'Opening PDF…')
                              : 'Select a PDF to Print',
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: controller.isBusy
                            ? null
                            : controller.pickPhotosToPrint,
                        icon: const Icon(Icons.photo_library_outlined, size: 19),
                        label: const Text('Print Photos 2-Sided'),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 2-tile quick setup grid
                    Row(
                      children: [
                        Expanded(
                          child: _QuickTile(
                            icon: Icons.tune_rounded,
                            iconColor: scheme.secondary,
                            title: 'Calibrate',
                            subtitle: profile.isCalibrated
                                ? 'Calibrated ✓'
                                : '2-sheet test',
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => CalibrationWizardScreen(
                                    controller: controller,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: isAndroid
                              ? _QuickTile(
                                  icon: Icons.print_rounded,
                                  iconColor: scheme.primary,
                                  title: 'Print Menu',
                                  subtitle: 'Enable in Drive',
                                  onTap: controller.openSystemPrintSettings,
                                )
                              : _QuickTile(
                                  icon: Icons.layers_rounded,
                                  iconColor: scheme.primary,
                                  title: 'Printers',
                                  subtitle: 'Presets & custom',
                                  onTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => ProfilesScreen(
                                          controller: controller,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Quiet bottom tip pill
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.bolt_rounded,
                  size: 18,
                  color: scheme.secondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isAndroid
                        ? 'Tip: In WhatsApp or Drive, tap Share → FlipPrint, or Print → FlipPrint.'
                        : 'Tip: In WhatsApp, Files, or Drive, tap Share → FlipPrint.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
