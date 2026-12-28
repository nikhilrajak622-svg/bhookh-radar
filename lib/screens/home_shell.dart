import 'package:flutter/material.dart';

import '../core/i18n/lang_controller.dart';
import '../ui/glass.dart';
import '../ui/ui_tokens.dart';

/// Neeche pill-shaped nav: Explore | Add | Profile.
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.explore,
    required this.profile,
    required this.onAddSpotTap,
  });

  final Widget explore;
  final Widget profile;
  final VoidCallback onAddSpotTap;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final LangController lang = LangScope.of(context);
    final double bottom = MediaQuery.paddingOf(context).bottom;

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
            left: 28,
            right: 28,
            bottom: 12 + bottom,
            child: Glass(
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
                  Material(
                    color: Ui.accent,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: widget.onAddSpotTap,
                      child: const SizedBox(
                        width: 52,
                        height: 52,
                        child: Icon(Icons.add, color: Ui.ink, size: 28),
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
    return Material(
      color: active ? Ui.accent : Colors.transparent,
      borderRadius: BorderRadius.circular(26),
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: onTap,
        child: Padding(
          padding:
              EdgeInsets.symmetric(horizontal: active ? 16 : 14, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, color: fg, size: 22),
              if (active) ...<Widget>[
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    color: fg,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
