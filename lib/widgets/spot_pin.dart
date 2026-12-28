import 'package:flutter/material.dart';

import '../core/spot_visuals.dart';
import '../models/spot_model.dart';
import '../ui/ui_tokens.dart';

/// Gol badge: andar category ka icon, bahar status/freshness ka rang.
class SpotIconBadge extends StatelessWidget {
  const SpotIconBadge({
    super.key,
    required this.spot,
    this.size = 40,
    this.ring = 3,
    this.shadow = false,
  });

  final SpotModel spot;
  final double size;
  final double ring;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: spotColor(spot), width: ring),
        boxShadow: shadow
            ? <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Icon(
        categoryIcon(spot.category),
        size: size * 0.48,
        color: Ui.ink,
      ),
    );
  }
}

/// Map par spot ka pin.
class SpotPin extends StatelessWidget {
  const SpotPin({super.key, required this.spot, required this.selected});

  final SpotModel spot;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SpotIconBadge(
        spot: spot,
        size: selected ? 50 : 40,
        ring: selected ? 4 : 3,
        shadow: true,
      ),
    );
  }
}
