import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Smooth, tactile 3D animated sheet-flip visual showing a printed front sheet
/// turning over cleanly to reveal its blank back side ready for Pass 2.
class AnimatedPaperFlip extends StatefulWidget {
  const AnimatedPaperFlip({
    super.key,
    this.frontLabel = '1',
    this.backLabel = '2',
    this.verticalFlip = false,
    this.rotateBack180 = false,
    this.compact = false,
  });

  final String frontLabel;
  final String backLabel;
  final bool verticalFlip;
  final bool rotateBack180;
  final bool compact;

  @override
  State<AnimatedPaperFlip> createState() => _AnimatedPaperFlipState();
}

class _AnimatedPaperFlipState extends State<AnimatedPaperFlip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final sheetW = widget.compact ? 74.0 : 92.0;
    final sheetH = widget.compact ? 96.0 : 118.0;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        // Hold smoothly at start (front) and end (back) so user can read both sides.
        final raw = reducedMotion ? 0.2 : _controller.value;
        final t = Curves.easeInOutCubic.transform(
          ((raw - 0.18) / 0.64).clamp(0.0, 1.0),
        );
        final angle = t * math.pi;
        final showingBack = angle > (math.pi / 2);

        final transform = Matrix4.identity()..setEntry(3, 2, 0.0018);
        if (widget.verticalFlip) {
          transform.rotateX(angle);
        } else {
          transform.rotateY(angle);
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: sheetH + 18,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Subtle tray shadow stack behind flipping sheet
                  Transform.translate(
                    offset: const Offset(6, 7),
                    child: Container(
                      width: sheetW,
                      height: sheetH,
                      decoration: BoxDecoration(
                        color: scheme.outlineVariant.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  Transform(
                    alignment: Alignment.center,
                    transform: transform,
                    child: showingBack
                        ? Transform(
                            alignment: Alignment.center,
                            transform: widget.verticalFlip
                                ? (Matrix4.identity()..rotateX(math.pi))
                                : (Matrix4.identity()..rotateY(math.pi)),
                            child: _SheetFace(
                              width: sheetW,
                              height: sheetH,
                              isBack: true,
                              label: widget.backLabel,
                              rotate180: widget.rotateBack180,
                              compact: widget.compact,
                            ),
                          )
                        : _SheetFace(
                            width: sheetW,
                            height: sheetH,
                            isBack: false,
                            label: widget.frontLabel,
                            rotate180: false,
                            compact: widget.compact,
                          ),
                  ),
                ],
              ),
            ),
            if (!widget.compact) ...[
              const SizedBox(height: 6),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Container(
                  key: ValueKey(showingBack),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: (showingBack
                            ? scheme.secondaryContainer
                            : scheme.primaryContainer)
                        .withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        showingBack ? Icons.flip_to_back : Icons.flip_to_front,
                        size: 14,
                        color: showingBack
                            ? scheme.onSecondaryContainer
                            : scheme.onPrimaryContainer,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        showingBack
                            ? (widget.rotateBack180
                                ? 'Back Side (Auto-rotated 180°)'
                                : 'Back Side ready to print')
                            : 'Front Side printed',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: showingBack
                              ? scheme.onSecondaryContainer
                              : scheme.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _SheetFace extends StatelessWidget {
  const _SheetFace({
    required this.width,
    required this.height,
    required this.isBack,
    required this.label,
    required this.rotate180,
    required this.compact,
  });

  final double width;
  final double height;
  final bool isBack;
  final String label;
  final bool rotate180;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = isBack ? scheme.secondary : scheme.primary;

    return Container(
      width: width,
      height: height,
      padding: EdgeInsets.all(compact ? 8 : 11),
      decoration: BoxDecoration(
        color: isBack
            ? Color.alphaBlend(
                scheme.secondaryContainer.withValues(alpha: 0.35),
                scheme.surface,
              )
            : scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent, width: 2),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.16),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Transform.rotate(
        angle: rotate180 ? math.pi : 0,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      isBack ? 'BACK' : 'FRONT',
                      style: TextStyle(
                        fontSize: compact ? 8 : 9,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        color: accent,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.arrow_upward_rounded,
                  size: compact ? 10 : 12,
                  color: accent,
                ),
              ],
            ),
            const SizedBox(height: 6),
            _line(accent, 0.85, compact),
            const SizedBox(height: 4),
            _line(accent, 0.65, compact),
            if (!compact) ...[
              const SizedBox(height: 4),
              _line(accent, 0.45, compact),
            ],
            const Spacer(),
            Align(
              alignment: Alignment.bottomRight,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: compact ? 16 : 22,
                  fontWeight: FontWeight.w900,
                  height: 1,
                  color: accent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _line(Color color, double factor, bool compact) {
    return FractionallySizedBox(
      widthFactor: factor,
      child: Container(
        height: compact ? 2.5 : 3.2,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.28),
          borderRadius: BorderRadius.circular(99),
        ),
      ),
    );
  }
}
