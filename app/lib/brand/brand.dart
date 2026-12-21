import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/rules.dart';
import '../screens/style.dart';
import '../state/state.dart';
import 'colours.g.dart';

/// Colours and files of a variant. Everything comes from branding/kit through branding/build_assets.py.
extension BrandTheme on BrandVariant {
  Color get background => Color(brandColours[name]!.$1);

  /// The lines and the wordmark, everything that is written on the background, and the accent of notifications.
  Color get line => Color(brandColours[name]!.$2);
  String get mark => 'assets/brand/mark_$name.svg';
  String get lockup => 'assets/brand/lockup_$name.svg';
  String get notificationIcon => 'ic_stat_$name';
}

/// Read before the first frame, so that the start screen does not show up empty.
Future<void> loadLogo(BrandVariant v) async {
  for (final file in [v.lockup, v.mark, wordmark]) {
    final loader = SvgAssetLoader(file);
    await svg.cache.putIfAbsent(loader.cacheKey(null), () => loader.loadBytes(null));
  }
}

const wordmark = 'assets/brand/wordmark.svg';

/// Today's mark on its own colour, next to the name. The kit's cream and gold lines are too pale for a light screen without it.
class BrandTitle extends ConsumerWidget {
  const BrandTitle({super.key, this.first});
  final BrandVariant? first;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(brandProvider).value ?? first;
    if (v == null) return const SizedBox();
    return Semantics(
        label: 'NextFit', header: true, excludeSemantics: true,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Change(
              child: Container(
                  key: ValueKey(v), width: 40, height: 40, padding: const EdgeInsets.all(3), decoration: BoxDecoration(color: v.background, borderRadius: BorderRadius.circular(12)),
                  child: SvgPicture.asset(v.mark))),
          const SizedBox(width: 10),
          SvgPicture.asset(wordmark, height: 22, colorFilter: ColorFilter.mode(Theme.of(context).colorScheme.onSurface, BlendMode.srcIn)),
        ]));
  }
}

/// Today's logo for 0.6 seconds after a start, on top of the app that is loading behind it. Not shown when animations are off.
class BrandIntro extends ConsumerStatefulWidget {
  const BrandIntro({super.key, this.first, required this.child});
  final BrandVariant? first;
  final Widget child;
  @override
  ConsumerState<BrandIntro> createState() => _BrandIntroState();
}

class _BrandIntroState extends ConsumerState<BrandIntro> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
  bool over = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (over || a.isAnimating) return;
    if (still(context)) {
      over = true;
    } else {
      a.forward().whenComplete(() => mounted ? setState(() => over = true) : null);
    }
  }

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = ref.watch(brandProvider).value ?? widget.first;
    return Stack(fit: StackFit.expand, children: [
      widget.child,
      if (!over)
        IgnorePointer(
            child: FadeTransition(
                opacity: Tween(begin: 1.0, end: 0.0).animate(CurvedAnimation(parent: a, curve: const Interval(0.65, 1))),
                child: ColoredBox(
                    color: (v ?? BrandVariant.dayoff).background,
                    child: v == null
                        ? null
                        : Center(
                            child: ScaleTransition(
                                scale: Tween(begin: 0.94, end: 1.0).animate(CurvedAnimation(parent: a, curve: const Interval(0, 0.6, curve: Curves.easeOutCubic))),
                                child: SvgPicture.asset(v.lockup, width: 320, semanticsLabel: 'NextFit')))))),
    ]);
  }
}
