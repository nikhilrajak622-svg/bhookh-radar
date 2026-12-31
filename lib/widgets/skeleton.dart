import 'package:flutter/material.dart';

/// Spots load hote waqt halka chamakta placeholder list.
class SpotSkeletonList extends StatefulWidget {
  const SpotSkeletonList({super.key, this.count = 4});

  final int count;

  @override
  State<SpotSkeletonList> createState() => _SpotSkeletonListState();
}

class _SpotSkeletonListState extends State<SpotSkeletonList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _bar({double? width, required double height, bool circle = false}) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.9),
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(8),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, Widget? _) {
        final double opacity =
            0.10 + 0.14 * Curves.easeInOut.transform(_controller.value);
        return Opacity(
          opacity: opacity / 0.24,
          child: Column(
            children: List<Widget>.generate(widget.count, (int i) {
              return Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: <Widget>[
                    _bar(width: 42, height: 42, circle: true),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          FractionallySizedBox(
                            widthFactor: 0.6,
                            child: _bar(height: 14),
                          ),
                          const SizedBox(height: 8),
                          FractionallySizedBox(
                            widthFactor: 0.85,
                            child: _bar(height: 10),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        );
      },
    );
  }
}
