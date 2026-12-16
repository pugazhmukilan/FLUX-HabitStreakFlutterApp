import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

const _habitCompleteWidthFactor = 0.72;
const _habitCompleteHeightFactor = 0.42;
const _habitCompleteBottomOffsetFactor = 0.0;
const _habitCompleteHorizontalOffsetFactor = -0.0164;

class HabitCelebration {
  static void show(BuildContext context) {
    final overlay = Overlay.of(context);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _HabitCelebrationOverlay(
        onComplete: () {
          entry.remove();
          entry.dispose();
        },
      ),
    );
    overlay.insert(entry);
  }
}

class _HabitCelebrationOverlay extends StatefulWidget {
  const _HabitCelebrationOverlay({required this.onComplete});

  final VoidCallback onComplete;

  @override
  State<_HabitCelebrationOverlay> createState() =>
      _HabitCelebrationOverlayState();
}

class _HabitCelebrationOverlayState extends State<_HabitCelebrationOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  void _play(LottieComposition composition) {
    if (_started) {
      return;
    }
    _started = true;
    _controller.duration = composition.duration;
    _controller.forward().whenComplete(widget.onComplete);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final animationWidth = screenSize.width * _habitCompleteWidthFactor;
    final animationHeight = screenSize.height * _habitCompleteHeightFactor;
    return Positioned(
      left:
          (screenSize.width - animationWidth) / 2 +
          screenSize.width * _habitCompleteHorizontalOffsetFactor,
      bottom: screenSize.height * _habitCompleteBottomOffsetFactor,
      width: animationWidth,
      height: animationHeight,
      child: IgnorePointer(
        child: Lottie.asset(
          'assets/animation/habit_complete.json',
          controller: _controller,
          fit: BoxFit.contain,
          alignment: Alignment.bottomCenter,
          onLoaded: _play,
        ),
      ),
    );
  }
}
