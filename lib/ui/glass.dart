import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import 'ui_tokens.dart';

/// base = neeche ki parat (halka glass: cards, sheet, header)
/// top  = upar ki parat (gehra glass: buttons, chips, active items)
enum GlassLevel { base, top }

double _sigma(GlassLevel level) => level == GlassLevel.top ? 26 : 12;

BoxDecoration glassDecoration(
  GlassLevel level,
  double radius, {
  bool selected = false,
}) {
  final BorderRadius br = BorderRadius.circular(radius);
  if (level == GlassLevel.base) {
    return BoxDecoration(
      color: const Color(0x8C121820),
      borderRadius: br,
      border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
    );
  }
  if (selected) {
    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          Colors.white.withValues(alpha: 0.88),
          Colors.white.withValues(alpha: 0.64),
        ],
      ),
      borderRadius: br,
      border: Border.all(color: Colors.white.withValues(alpha: 0.95)),
    );
  }
  return BoxDecoration(
    gradient: const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: <Color>[Color(0xD02B3440), Color(0xB5171D26)],
    ),
    borderRadius: br,
    border: Border.all(color: Colors.white.withValues(alpha: 0.36)),
  );
}

/// Dabane par halka sa chhota hone wala wrapper (smooth feel).
class _Pressable extends StatefulWidget {
  const _Pressable({required this.child, required this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.onTap != null;
    return AnimatedScale(
      scale: _down ? 0.95 : 1.0,
      duration: const Duration(milliseconds: 90),
      curve: Curves.easeOut,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTapCancel: enabled ? () => setState(() => _down = false) : null,
        onTap: widget.onTap,
        child: widget.child,
      ),
    );
  }
}

/// Frosted-glass container (neeche ki parat, ~50% glass).
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.radius = 20,
    this.level = GlassLevel.base,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final GlassLevel level;

  @override
  Widget build(BuildContext context) {
    final double s = _sigma(level);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: s, sigmaY: s),
        child: Container(
          padding: padding,
          decoration: glassDecoration(level, radius),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Colors.white),
            child: IconTheme.merge(
              data: const IconThemeData(color: Colors.white),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Chhota upar-ki-parat glass label (tap ka kaam parent karta hai, jaise PopupMenuButton).
class GlassPill extends StatelessWidget {
  const GlassPill({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    this.radius = 18,
    this.selected = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final Color fg = selected ? Ui.ink : Colors.white;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: Container(
          padding: padding,
          decoration:
              glassDecoration(GlassLevel.top, radius, selected: selected),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: fg, fontWeight: FontWeight.w700),
            child: IconTheme.merge(
              data: IconThemeData(color: fg),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Gol glass button (icon wala).
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.child,
    required this.onTap,
    this.size = 44,
    this.selected = false,
    this.tooltip,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double size;
  final bool selected;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final Color fg = selected ? Ui.ink : Colors.white;
    Widget button = AnimatedOpacity(
      opacity: onTap == null ? 0.5 : 1,
      duration: const Duration(milliseconds: 150),
      child: _Pressable(
        onTap: onTap,
        child: ClipOval(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: glassDecoration(
                GlassLevel.top,
                size / 2,
                selected: selected,
              ),
              child: IconTheme.merge(
                data: IconThemeData(color: fg),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
    if (tooltip != null) {
      button = Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

/// Glass button (upar ki parat, 100% glass). Hare/lime button ki jagah.
class GlassButton extends StatelessWidget {
  const GlassButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
    this.selected = false,
    this.destructive = false,
    this.dense = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool busy;
  final bool selected;
  final bool destructive;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null && !busy;
    final Color fg = selected
        ? Ui.ink
        : (destructive ? const Color(0xFFFFB4AB) : Colors.white);
    return AnimatedOpacity(
      opacity: enabled ? 1 : 0.5,
      duration: const Duration(milliseconds: 150),
      child: _Pressable(
        onTap: enabled ? onPressed : null,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              padding: EdgeInsets.symmetric(
                horizontal: dense ? 10 : 18,
                vertical: dense ? 11 : 14,
              ),
              decoration:
                  glassDecoration(GlassLevel.top, 26, selected: selected),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (busy)
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: fg,
                      ),
                    )
                  else if (icon != null)
                    Icon(icon, size: 18, color: fg),
                  if (busy || icon != null) const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Glass toggle chip (filters aur tags ke liye).
class GlassChip extends StatelessWidget {
  const GlassChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final Color fg = selected ? Ui.ink : Colors.white;
    return AnimatedOpacity(
      opacity: onTap == null ? 0.5 : 1,
      duration: const Duration(milliseconds: 150),
      child: _Pressable(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration:
                  glassDecoration(GlassLevel.top, 22, selected: selected),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (icon != null) ...<Widget>[
                    Icon(icon, size: 16, color: fg),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      color: fg,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Blob extends StatelessWidget {
  const _Blob({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: <Color>[
              color.withValues(alpha: 0.45),
              color.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }
}

/// Map ke bahar ke pages ka peeche ka rang: gehra gradient + halke rangeen dhabbe,
/// taaki glass ke peeche blur karne ko kuch ho.
class GlassBackdrop extends StatelessWidget {
  const GlassBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[Color(0xFF1B2430), Color(0xFF0E131A)],
            ),
          ),
        ),
        const Positioned(
          top: -90,
          left: -70,
          child: _Blob(color: Color(0xFF4C6FFF), size: 300),
        ),
        const Positioned(
          top: 260,
          right: -100,
          child: _Blob(color: Color(0xFF8A5CFF), size: 320),
        ),
        const Positioned(
          bottom: -70,
          left: 10,
          child: _Blob(color: Color(0xFFFFB35C), size: 280),
        ),
        child,
      ],
    );
  }
}

/// Glass page: peeche ka backdrop, upar glass bar (back button + title), neeche scroll hone wala content.
/// Badi screen par content beech mein ek theek chaudai tak simit rehta hai.
class GlassPage extends StatelessWidget {
  const GlassPage({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final double side = math.max(
      16.0,
      (MediaQuery.sizeOf(context).width - Ui.maxContentWidth) / 2,
    );
    return Scaffold(
      body: GlassBackdrop(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: EdgeInsets.fromLTRB(side - 4, 8, side - 4, 4),
                child: Glass(
                  radius: 30,
                  padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
                  child: Row(
                    children: <Widget>[
                      GlassIconButton(
                        onTap: () => Navigator.of(context).maybePop(),
                        child: const Icon(Icons.arrow_back, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(side, 8, side, 28),
                  children: children,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
