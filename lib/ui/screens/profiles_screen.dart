import 'package:material_ui/material_ui.dart';

import '../../core/data/community_printers.dart';
import '../../core/engine/profile_qr_codec.dart';
import '../../core/models/printer_profile.dart';
import '../../state/app_controller.dart';
import '../widgets/qr_code_view.dart';
import 'calibration_wizard_screen.dart';
import 'profile_qr_scanner_screen.dart';

class ProfilesScreen extends StatefulWidget {
  const ProfilesScreen({
    super.key,
    required this.controller,
  });

  final FlipPrintController controller;

  @override
  State<ProfilesScreen> createState() => _ProfilesScreenState();
}

class _ProfilesScreenState extends State<ProfilesScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _scanProfileQr() async {
    final imported = await Navigator.of(context).push<PrinterProfile>(
      MaterialPageRoute(
        builder: (_) => const ProfileQrScannerScreen(),
      ),
    );
    if (!mounted || imported == null) return;
    await widget.controller.saveCustomProfile(imported);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Imported "${imported.name}" via QR!')),
    );
  }

  void _showShareQrDialog(PrinterProfile profile) {
    final payload = ProfileQrCodec.encode(profile);
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(
            'Share "${profile.name}"',
            textAlign: TextAlign.center,
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              QrCodeView(data: payload, size: 220),
              const SizedBox(height: 14),
              Text(
                'Scan this code from FlipPrint on another phone (Printers → Scan QR) to copy these exact duplex settings offline.',
                textAlign: TextAlign.center,
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Done'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final communityResults = CommunityPrinters.search(_searchQuery);

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final profiles = widget.controller.profiles;
        final activeId = widget.controller.activeProfile.id;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Printer Profiles'),
            actions: [
              IconButton(
                tooltip: 'Import Printer QR',
                onPressed: _scanProfileQr,
                icon: const Icon(Icons.qr_code_scanner_rounded),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // CTA Card for 2-sheet calibration + QR Import
              Card(
                color: scheme.primaryContainer.withValues(alpha: 0.42),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.auto_fix_high_rounded,
                              color: scheme.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Set up your printer in 30 seconds',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Run the 2-sheet Calibration Wizard with camera recognition, or scan a teammate\'s QR profile.',
                        style: TextStyle(fontSize: 13),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: FilledButton.icon(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => CalibrationWizardScreen(
                                      controller: widget.controller,
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.tune_rounded),
                              label: const Text('Calibrate'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _scanProfileQr,
                              icon: const Icon(Icons.qr_code_scanner_rounded,
                                  size: 18),
                              label: const Text('Scan QR'),
                            ),
                          ),
                        ],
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
                    'Your Printers & Presets',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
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
                  onSelect: () => widget.controller.selectProfile(profile.id),
                  onShareQr: () => _showShareQrDialog(profile),
                  onDelete: profile.isPreset
                      ? null
                      : () => widget.controller.deleteCustomProfile(profile.id),
                ),
                const SizedBox(height: 10),
              ],

              const SizedBox(height: 18),

              // Community Offline Printer Directory
              Text(
                'Community Printer Directory (Offline)',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _searchQuery = v),
                decoration: InputDecoration(
                  hintText: 'Search HP, Epson L3250, Canon G3010, Brother…',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 10),

              if (communityResults.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    'No matching model in offline list — run the 2-sheet Calibration Wizard above to support ANY printer!',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                )
              else
                for (final entry in communityResults.take(12)) ...[
                  Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: entry.isInkjet
                            ? scheme.secondaryContainer
                            : scheme.primaryContainer,
                        child: Icon(
                          entry.isInkjet
                              ? Icons.water_drop_outlined
                              : Icons.print_rounded,
                          size: 18,
                          color: entry.isInkjet
                              ? scheme.onSecondaryContainer
                              : scheme.onPrimaryContainer,
                        ),
                      ),
                      title: Text(
                        entry.fullName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        entry.profile.description,
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(68, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        onPressed: () async {
                          await widget.controller
                              .saveCustomProfile(entry.profile);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Selected "${entry.fullName}"!'),
                            ),
                          );
                        },
                        child: const Text('Use'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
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
      await widget.controller.saveCustomProfile(created);
    }
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({
    required this.profile,
    required this.isSelected,
    required this.onSelect,
    required this.onShareQr,
    this.onDelete,
  });

  final PrinterProfile profile;
  final bool isSelected;
  final VoidCallback onSelect;
  final VoidCallback onShareQr;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isSelected
              ? scheme.primary
              : scheme.outlineVariant.withValues(alpha: 0.6),
          width: isSelected ? 2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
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
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Share Profile QR',
                    visualDensity: VisualDensity.compact,
                    onPressed: onShareQr,
                    icon: Icon(Icons.qr_code_2_rounded, color: scheme.primary),
                  ),
                  if (onDelete != null)
                    IconButton(
                      tooltip: 'Delete profile',
                      visualDensity: VisualDensity.compact,
                      onPressed: onDelete,
                      icon: Icon(Icons.delete_outline, color: scheme.error),
                    ),
                ],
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
