import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../theme/app_colors.dart';

/// Skeleton placeholder shown while habits and tasks are loading (Master Plan Section 08).
class DashboardLoadingSkeleton extends StatelessWidget {
  const DashboardLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final width = MediaQuery.of(context).size.width;
    final isMobile = width < 800;

    Widget box({
      double? width,
      required double height,
      double radius = 16,
      bool showValue = true,
    }) {
      Widget w = Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: c.border),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment:
              showValue ? MainAxisAlignment.start : MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 12,
              decoration: BoxDecoration(
                color: c.subtleFill,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            if (showValue) ...[
              const SizedBox(height: 12),
              Container(
                width: 140,
                height: 20,
                decoration: BoxDecoration(
                  color: c.subtleFill,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ],
          ],
        ),
      );
      if (!reduceMotion) {
        w = w
            .animate(onPlay: (ctrl) => ctrl.repeat(reverse: true))
            .fade(begin: 0.55, end: 1.0, duration: 900.ms);
      }
      return w;
    }

    return Semantics(
      label: 'Loading dashboard data',
      child: SingleChildScrollView(
        padding: EdgeInsets.all(isMobile ? 16 : 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            box(height: 54, radius: 14, showValue: false),
            const SizedBox(height: 18),
            if (isMobile)
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1.25,
                children: List.generate(4, (_) => box(height: 120)),
              )
            else
              Row(
                children: List.generate(
                  4,
                  (i) => Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: i == 3 ? 0 : 16),
                      child: box(height: 144),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 24),
            if (isMobile) ...[
              box(height: 240),
              const SizedBox(height: 16),
              box(height: 220),
            ] else
              Row(
                children: [
                  Expanded(flex: 5, child: box(height: 260)),
                  const SizedBox(width: 16),
                  Expanded(flex: 3, child: box(height: 260)),
                  const SizedBox(width: 16),
                  Expanded(flex: 4, child: box(height: 260)),
                ],
              ),
            const SizedBox(height: 24),
            box(height: 180),
            const SizedBox(height: 16),
            box(height: 200),
          ],
        ),
      ),
    );
  }
}
