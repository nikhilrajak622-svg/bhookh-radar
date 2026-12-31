import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/i18n/lang_controller.dart';
import '../ui/glass.dart';
import '../ui/ui_tokens.dart';

/// Neeche pill nav: Explore | Add (ya Back) | Profile.
/// Beech ka button + hai; spot chuna ho ya Profile khuli ho to wahi button x (back) ban jaata hai.
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.explore,
    required this.profile,
    required this.selection,
    required this.onAddSpotTap,
  });

  final Widget explore;
  final Widget profile;

  /// Map par chune hue spot ki id (null = kuch nahi chuna)
  final ValueNotifier<String?> selection;
  final VoidCallback onAddSpotTap;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  void _onCenterTap() {
    if (widget.selection.value != null) {
      widget.selection.value = null; // chuna hua spot band
    } else if (_tab == 1) {
      setState(() => _tab = 0); // Profile se wapas Explore
    } else {
      widget.onAddSpotTap();
    }
  }

  @override
  Widget build(BuildContext context) {
    final LangController lang = LangScope.of(context);
    final double bottom = MediaQuery.paddingOf(context).bottom;
    final double side = math.max(
      28.0,
      (MediaQuery.sizeOf(context).width - Ui.maxNavWidth) / 2,
    );

    return Scaffold(
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            child: IndexedStack(
              index: _tab,
              children: <Widget>[
                widget.explore,
                // Profile har baar naya banta hai, to stats taaza load hote hain
                _tab == 1 ? widget.profile : const SizedBox.shrink(),
              ],
            ),
          ),
          Positioned(
            left: side,
            right: side,
            bottom: 12 + bottom,
            child: ValueListenableBuilder<String?>(
              valueListenable: widget.selection,
              builder: (BuildContext context, String? selected, _) {
                final bool showBack = selected != null || _tab == 1;
                return Glass(
                  radius: 34,
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: <Widget>[
                      _NavItem(
                        icon: Icons.map_outlined,
                        label: lang.t('nav.explore'),
                        active: _tab == 0,
                        onTap: () => setState(() => _tab = 0),
                      ),
                      GlassIconButton(
                        size: 52,
                        onTap: _onCenterTap,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          transitionBuilder:
                              (Widget child, Animation<double> anim) {
                            return RotationTransition(
                              turns: Tween<double>(begin: 0.75, end: 1)
                                  .animate(anim),
                              child:
                                  FadeTransition(opacity: anim, child: child),
                            );
                          },
                          child: Icon(
                            showBack ? Icons.close : Icons.add,
                            key: ValueKey<bool>(showBack),
                            size: 28,
                          ),
                        ),
                      ),
                      _NavItem(
                        icon: Icons.person_outline,
                        label: lang.t('nav.profile'),
                        active: _tab == 1,
                        onTap: () => setState(() => _tab = 1),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color fg = active ? Ui.ink : Colors.white;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding:
            EdgeInsets.symmetric(horizontal: active ? 16 : 14, vertical: 12),
        decoration: active
            ? glassDecoration(GlassLevel.top, 26, selected: true)
            : BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                color: Colors.transparent,
              ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, color: fg, size: 22),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: active
                  ? Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Text(
                        label,
                        style: TextStyle(
                          color: fg,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}
