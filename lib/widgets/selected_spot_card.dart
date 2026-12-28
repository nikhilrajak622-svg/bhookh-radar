import 'package:flutter/material.dart';

import '../core/spot_visuals.dart';
import '../models/spot_model.dart';
import '../ui/glass.dart';
import '../ui/ui_tokens.dart';
import 'spot_pin.dart';

/// Map par spot tap karne par neeche aane wala glass card.
class SelectedSpotCard extends StatelessWidget {
  const SelectedSpotCard({
    super.key,
    required this.spot,
    required this.categoryLabel,
    required this.statusLabel,
    required this.infoLine,
    required this.detailsLabel,
    required this.routeLabel,
    required this.onClose,
    required this.onDetails,
    required this.onRoute,
  });

  final SpotModel spot;
  final String categoryLabel;
  final String statusLabel;
  final String infoLine;
  final String detailsLabel;
  final String routeLabel;
  final VoidCallback onClose;
  final VoidCallback onDetails;
  final VoidCallback onRoute;

  @override
  Widget build(BuildContext context) {
    final Color color = spotColor(spot);
    return Glass(
      radius: 26,
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              SpotIconBadge(spot: spot, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      spot.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      categoryLabel,
                      style:
                          const TextStyle(fontSize: 12, color: Colors.white70),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onClose,
                icon: const Icon(Icons.close),
                color: Colors.white,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: color),
                ),
                child: Text(
                  statusLabel,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  infoLine,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton(
                  onPressed: onDetails,
                  style: FilledButton.styleFrom(
                    backgroundColor: Ui.accent,
                    foregroundColor: Ui.ink,
                  ),
                  child: Text(detailsLabel),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onRoute,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white54),
                  ),
                  icon: const Icon(Icons.directions, size: 18),
                  label: Text(routeLabel),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
