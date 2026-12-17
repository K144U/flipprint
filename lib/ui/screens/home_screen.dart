import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/app_controller.dart';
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
        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                Icon(Icons.auto_stories_rounded, color: scheme.primary),
                const SizedBox(width: 10),
                const Text(
                  'FlipPrint',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Printer Profiles',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ProfilesScreen(controller: controller),
                    ),
                  );
                },
                icon: const Icon(Icons.print_outlined),
              ),
              IconButton(
                tooltip: 'Calibrate Printer',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          CalibrationWizardScreen(controller: controller),
                    ),
                  );
                },
                icon: const Icon(Icons.tune),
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
                            Icon(Icons.error_outline,
                                color: scheme.onErrorContainer),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                controller.errorMessage!,
                                style: TextStyle(
                                  color: scheme.onErrorContainer,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: controller.clearError,
                              icon: Icon(Icons.close,
                                  color: scheme.onErrorContainer),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: controller.document != null
                      ? DuplexJobView(controller: controller)
                      : _buildEmptyHome(context, scheme, isAndroid),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyHome(
    BuildContext context,
    ColorScheme scheme,
    bool isAndroid,
  ) {
    final profile = controller.activeProfile;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        // Hero Action Card
        Card(
          color: scheme.primaryContainer.withValues(alpha: 0.38),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.flip_to_front_rounded,
                    color: scheme.onPrimary,
                    size: 28,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Perfect 2-Sided Printing on Any Printer',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  'FlipPrint splits any PDF into Front & Back passes with exact page ordering, blank-sheet padding, and 180° rotation — 100% offline and lossless.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed:
                      controller.isBusy ? null : controller.pickPdfFromDevice,
                  icon: controller.isBusy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.upload_file),
                  label: Text(
                    controller.isBusy
                        ? (controller.busyMessage ?? 'Opening PDF…')
                        : 'Select a PDF to Print',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Active Printer Profile Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Active Printer Profile',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                ProfilesScreen(controller: controller),
                          ),
                        );
                      },
                      child: const Text('Change'),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      profile.isCalibrated
                          ? Icons.verified
                          : Icons.print_outlined,
                      color: profile.isCalibrated
                          ? scheme.secondary
                          : scheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            profile.description,
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            CalibrationWizardScreen(controller: controller),
                      ),
                    );
                  },
                  icon: const Icon(Icons.tune, size: 18),
                  label: const Text('Calibrate My Printer (2 sheets)'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Direct Print Integration Card (WhatsApp, Drive, Print Menu)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.share_outlined, color: scheme.primary),
                    const SizedBox(width: 10),
                    Text(
                      'Print Directly From Any App',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const _IntegrationRow(
                  number: '1',
                  title: 'Share or Open With',
                  detail:
                      'Open a PDF in WhatsApp, Google Drive, Gmail, or Files and tap Share / Open With → FlipPrint.',
                ),
                if (isAndroid) ...[
                  const SizedBox(height: 10),
                  const _IntegrationRow(
                    number: '2',
                    title: 'Android Print Menu (Virtual Printer)',
                    detail:
                        'Enable "FlipPrint (Manual Duplex)" once in Android Print Settings so you can tap Print directly inside Drive or Chrome.',
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: controller.openSystemPrintSettings,
                    icon: const Icon(Icons.settings_outlined, size: 18),
                    label: const Text('Open Android Print Settings'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _IntegrationRow extends StatelessWidget {
  const _IntegrationRow({
    required this.number,
    required this.title,
    required this.detail,
  });

  final String number;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: scheme.primaryContainer,
          child: Text(
            number,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: scheme.onPrimaryContainer,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(
                detail,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
