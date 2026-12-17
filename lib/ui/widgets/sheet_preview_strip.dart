import 'package:material_ui/material_ui.dart';

import '../../core/engine/imposition_planner.dart';

/// Tactile horizontal strip showing every physical sheet (Front + Back) for
/// Normal 1-Up, 2-Up (4 pages/sheet), and Folded Booklet imposition!
class SheetPreviewStrip extends StatelessWidget {
  const SheetPreviewStrip({
    super.key,
    required this.plan,
    required this.highlightBack,
  });

  final ImposedDuplexPlan plan;
  final bool highlightBack;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final visibleSheets = plan.sheets.take(20).toList();
    final remaining = plan.sheets.length - visibleSheets.length;
    final cardWidth = plan.mode == ImpositionMode.normal ? 126.0 : 154.0;

    return SizedBox(
      height: 112,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: visibleSheets.length + (remaining > 0 ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          if (index >= visibleSheets.length) {
            return Container(
              width: 96,
              alignment: Alignment.center,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: Text(
                '+$remaining more\nsheets',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            );
          }

          final sheet = visibleSheets[index];
          final frontText = sheet.front.isTwoPageSide
              ? sheet.front.displayLabel
              : 'P${sheet.front.leftSourceIndex! + 1}';
          final backText = sheet.back.isCompletelyBlank
              ? 'Blank'
              : (sheet.back.isTwoPageSide
                  ? sheet.back.displayLabel
                  : 'P${sheet.back.leftSourceIndex! + 1}');

          return Container(
            width: cardWidth,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.65),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  plan.mode == ImpositionMode.booklet
                      ? 'Sheet ${sheet.sheetNumber} (Fold)'
                      : 'Sheet ${sheet.sheetNumber}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: _MiniPagePill(
                          tag: 'Front',
                          value: frontText,
                          highlighted: !highlightBack,
                          isBlank: false,
                          accent: scheme.primary,
                          container: scheme.primaryContainer,
                          onContainer: scheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _MiniPagePill(
                          tag: 'Back',
                          value: backText,
                          highlighted: highlightBack,
                          isBlank: sheet.back.isCompletelyBlank,
                          accent: scheme.secondary,
                          container: scheme.secondaryContainer,
                          onContainer: scheme.onSecondaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MiniPagePill extends StatelessWidget {
  const _MiniPagePill({
    required this.tag,
    required this.value,
    required this.highlighted,
    required this.isBlank,
    required this.accent,
    required this.container,
    required this.onContainer,
  });

  final String tag;
  final String value;
  final bool highlighted;
  final bool isBlank;
  final Color accent;
  final Color container;
  final Color onContainer;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      decoration: BoxDecoration(
        color: highlighted && !isBlank
            ? container
            : scheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlighted && !isBlank
              ? accent
              : scheme.outlineVariant.withValues(alpha: 0.4),
          width: highlighted && !isBlank ? 1.5 : 1,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            tag,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: highlighted && !isBlank
                  ? onContainer
                  : scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: isBlank ? 11 : 13.5,
                fontWeight: FontWeight.w800,
                color: isBlank
                    ? scheme.onSurfaceVariant
                    : (highlighted ? onContainer : scheme.onSurface),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
