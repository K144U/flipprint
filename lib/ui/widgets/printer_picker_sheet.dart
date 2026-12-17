import 'package:material_ui/material_ui.dart';

import '../../state/app_controller.dart';
import '../screens/calibration_wizard_screen.dart';
import '../screens/profiles_screen.dart';

/// Instant 1-tap bottom sheet for switching printers or launching calibration
/// without navigating away from the current document.
Future<void> showPrinterPickerSheet(
  BuildContext context,
  FlipPrintController controller,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetCtx) {
      return ListenableBuilder(
        listenable: controller,
        builder: (ctx, _) {
          final scheme = Theme.of(ctx).colorScheme;
          final activeId = controller.activeProfile.id;

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Choose Your Printer',
                        style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () {
                          Navigator.of(sheetCtx).pop();
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  ProfilesScreen(controller: controller),
                            ),
                          );
                        },
                        child: const Text('Manage'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Pick a preset or run the 2-sheet calibration once for exact alignment.',
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 14),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: controller.profiles.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) {
                        final p = controller.profiles[idx];
                        final selected = p.id == activeId;
                        return InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () async {
                            await controller.selectProfile(p.id);
                            if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: selected
                                  ? scheme.primaryContainer
                                      .withValues(alpha: 0.6)
                                  : scheme.surfaceContainerHighest
                                      .withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: selected
                                    ? scheme.primary
                                    : scheme.outlineVariant
                                        .withValues(alpha: 0.5),
                                width: selected ? 1.8 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  p.isCalibrated
                                      ? Icons.verified_rounded
                                      : Icons.print_rounded,
                                  color: p.isCalibrated
                                      ? scheme.secondary
                                      : scheme.primary,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        p.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 15,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        p.description,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(ctx)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (selected)
                                  Icon(
                                    Icons.check_circle_rounded,
                                    color: scheme.primary,
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.of(sheetCtx).pop();
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              CalibrationWizardScreen(controller: controller),
                        ),
                      );
                    },
                    icon: const Icon(Icons.tune_rounded),
                    label: const Text('Calibrate New Printer (2 sheets)'),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
