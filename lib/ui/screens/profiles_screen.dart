import 'package:material_ui/material_ui.dart';

import '../../core/models/printer_profile.dart';
import '../../state/app_controller.dart';
import 'calibration_wizard_screen.dart';

class ProfilesScreen extends StatelessWidget {
  const ProfilesScreen({
    super.key,
    required this.controller,
  });

  final FlipPrintController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final profiles = controller.profiles;
        final activeId = controller.activeProfile.id;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Printer Profiles'),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // CTA Card for 2-sheet calibration
              Card(
                color: scheme.primaryContainer.withValues(alpha: 0.45),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.auto_fix_high, color: scheme.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Not sure which profile fits your printer?',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Run our 2-sheet Calibration Wizard once — it tests your exact paper tray and saves a guaranteed alignment profile.',
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => CalibrationWizardScreen(
                                controller: controller,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.tune),
                        label: const Text('Run 2-Sheet Calibration Wizard'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Saved & Preset Profiles',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  TextButton.icon(
                    onPressed: () => _openManualProfileDialog(context),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Manual'),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              for (final profile in profiles) ...[
                _ProfileTile(
                  profile: profile,
                  isSelected: profile.id == activeId,
                  onSelect: () => controller.selectProfile(profile.id),
                  onDelete: profile.isPreset
                      ? null
                      : () => controller.deleteCustomProfile(profile.id),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _openManualProfileDialog(BuildContext context) async {
    final nameCtrl = TextEditingController(text: 'Custom Printer');
    var reversePass1 = false;
    var reversePass2 = true;
    var rotatePass2 = false;
    var padOdd = true;

    final created = await showDialog<PrinterProfile>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            return AlertDialog(
              title: const Text('New Custom Profile'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Profile Name',
                      ),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Reverse Pass 2 order'),
                      subtitle: const Text('Most face-up inkjets need this ON'),
                      value: reversePass2,
                      onChanged: (v) => setState(() => reversePass2 = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Rotate Pass 2 by 180°'),
                      subtitle:
                          const Text('Enable if back side prints upside-down'),
                      value: rotatePass2,
                      onChanged: (v) => setState(() => rotatePass2 = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Reverse Pass 1 order'),
                      subtitle: const Text('Print front pages back-to-front'),
                      value: reversePass1,
                      onChanged: (v) => setState(() => reversePass1 = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Auto-pad odd page with Blank'),
                      subtitle: const Text(
                        'Lets you put the entire stack back without removing the last sheet',
                      ),
                      value: padOdd,
                      onChanged: (v) => setState(() => padOdd = v),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final profile = PrinterProfile(
                      id: 'manual_${DateTime.now().millisecondsSinceEpoch}',
                      name: nameCtrl.text.trim().isEmpty
                          ? 'Custom Printer'
                          : nameCtrl.text.trim(),
                      description:
                          'Custom (${reversePass2 ? "Reverse" : "Same"} Pass 2'
                          '${rotatePass2 ? ", 180° rotate" : ""})',
                      reversePass1: reversePass1,
                      reversePass2: reversePass2,
                      rotatePass2ForLongEdge: rotatePass2,
                      padOddPageWithBlank: padOdd,
                      reinsertHeadline: 'Flip stack over & reload tray',
                      reinsertSteps: const [
                        'Take the entire printed stack from the output tray.',
                        'Flip the stack over without shuffling the sheets.',
                        'Place it back in the paper tray and tap Print Back Side.',
                      ],
                    );
                    Navigator.of(ctx).pop(profile);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    nameCtrl.dispose();
    if (created != null) {
      await controller.saveCustomProfile(created);
    }
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({
    required this.profile,
    required this.isSelected,
    required this.onSelect,
    this.onDelete,
  });

  final PrinterProfile profile;
  final bool isSelected;
  final VoidCallback onSelect;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isSelected
              ? scheme.primary
              : scheme.outlineVariant.withValues(alpha: 0.6),
          width: isSelected ? 2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onSelect,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isSelected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                color: isSelected ? scheme.primary : scheme.outline,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            profile.name,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (profile.isCalibrated)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              'Calibrated',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSecondaryContainer,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      profile.description,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _SpecChip(
                          profile.reversePass2
                              ? 'Pass 2: Reversed'
                              : 'Pass 2: Same order',
                        ),
                        _SpecChip(
                          profile.rotatePass2ForLongEdge
                              ? 'Back: Rotate 180°'
                              : 'Back: Upright',
                        ),
                        if (profile.padOddPageWithBlank)
                          const _SpecChip('Auto Blank Pad'),
                      ],
                    ),
                  ],
                ),
              ),
              if (onDelete != null)
                IconButton(
                  tooltip: 'Delete profile',
                  onPressed: onDelete,
                  icon: Icon(Icons.delete_outline, color: scheme.error),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SpecChip extends StatelessWidget {
  const _SpecChip(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
