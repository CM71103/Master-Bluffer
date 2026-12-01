import 'dart:async';
import 'package:flutter/material.dart';
import '../theme.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();
    _timer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) Navigator.pushReplacementNamed(context, '/auth');
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return Scaffold(
      backgroundColor: T.bg,
      body: AppBackdrop(
        glowAt: Alignment.center,
        child: Center(
          child: FadeTransition(
            opacity: CurvedAnimation(parent: _anim, curve: Curves.easeOut),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: T.accent,
                    borderRadius: BorderRadius.circular(R.sm),
                  ),
                  child: const Text(
                    'B',
                    style: TextStyle(
                      color: T.onAccent,
                      fontWeight: FontWeight.w900,
                      fontSize: 34,
                      height: 1.1,
                    ),
                  ),
                ),
                const SizedBox(height: S.xl),
                const Text(
                  'BLUFF MASTER',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 4.2,
                    color: T.heading,
                  ),
                ),
                const SizedBox(height: S.lg),
                if (!reduceMotion)
                  _RevealLine(animation: _anim)
                else
                  const SizedBox(width: 96, height: 2),
                const SizedBox(height: S.xl),
                Text('One word each. One bluff.', style: Type.caption),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The single signature moment: a gold rule draws itself under the wordmark.
class _RevealLine extends StatelessWidget {
  final Animation<double> animation;
  const _RevealLine({required this.animation});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) => Container(
        width: 96 * Curves.easeOutCubic.transform(animation.value),
        height: 2,
        decoration: BoxDecoration(
          color: T.accent,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}
