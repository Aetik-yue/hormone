import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

/// 克制的分层触感反馈：用扎实的物理微震替代花哨动画噪声。
abstract final class AppHaptics {
  static void tap() {
    unawaited(HapticFeedback.selectionClick().catchError((_) {}));
  }

  static void cardPress() {
    unawaited(HapticFeedback.lightImpact().catchError((_) {}));
  }

  static void longPress() {
    unawaited(HapticFeedback.mediumImpact().catchError((_) {}));
  }

  static void pageSnap() {
    unawaited(HapticFeedback.selectionClick().catchError((_) {}));
  }

  static void confirm() {
    unawaited(HapticFeedback.mediumImpact().catchError((_) {}));
  }

  static void warning() {
    unawaited(HapticFeedback.heavyImpact().catchError((_) {}));
  }
}

/// 极简纸面按压反馈：按下时微收 2%，松手后干脆阻尼复位，无夸张果冻回弹。
class TactileBounce extends StatefulWidget {
  final Widget child;
  final double pressedScale;
  final bool enabled;

  const TactileBounce({
    super.key,
    required this.child,
    this.pressedScale = 0.98,
    this.enabled = true,
  });

  @override
  State<TactileBounce> createState() => _TactileBounceState();
}

class _TactileBounceState extends State<TactileBounce> {
  bool _pressed = false;
  int? _pointerId;
  Offset? _downPosition;

  void _release() {
    if (_pressed) {
      setState(() => _pressed = false);
    }
    _pointerId = null;
    _downPosition = null;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        _pointerId = event.pointer;
        _downPosition = event.position;
        if (!_pressed) setState(() => _pressed = true);
      },
      onPointerMove: (event) {
        if (event.pointer != _pointerId || _downPosition == null) return;
        if ((event.position - _downPosition!).distance > 8) {
          _release();
        }
      },
      onPointerUp: (event) {
        if (event.pointer == _pointerId) _release();
      },
      onPointerCancel: (event) {
        if (event.pointer == _pointerId) _release();
      },
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: _pressed
            ? const Duration(milliseconds: 70)
            : const Duration(milliseconds: 170),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// 轻柔克制的错峰微显入场（仅小幅上移与淡入，几乎无存在感却保持丝滑）。
class StaggeredEntrance extends StatelessWidget {
  final Widget child;
  final int index;
  final Duration stepDelay;
  final Duration duration;
  final double offsetY;
  final double beginScale;
  final Curve curve;

  const StaggeredEntrance({
    super.key,
    required this.child,
    this.index = 0,
    this.stepDelay = const Duration(milliseconds: 18),
    this.duration = const Duration(milliseconds: 210),
    this.offsetY = 6,
    this.beginScale = 0.99,
    this.curve = Curves.easeOutCubic,
  });

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    final delayMs = math.min(index * stepDelay.inMilliseconds, 140);
    final totalMs = delayMs + duration.inMilliseconds;
    final startFraction = totalMs == 0 ? 0.0 : delayMs / totalMs;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: totalMs),
      curve: Curves.linear,
      child: child,
      builder: (context, rawT, child) {
        final localT = rawT <= startFraction
            ? 0.0
            : ((rawT - startFraction) / (1 - startFraction)).clamp(0.0, 1.0);
        final eased = curve.transform(localT);
        final opacity = localT.clamp(0.0, 1.0);
        final scale = beginScale + (1 - beginScale) * eased;
        final dy = offsetY * (1 - eased);
        return Opacity(
          opacity: opacity,
          child: Transform.translate(
            offset: Offset(0, dy),
            child: Transform.scale(
              scale: scale,
              alignment: Alignment.center,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// 将任意课程色（包括旧版本遗留的高饱和亮色）柔化调和为莫兰迪手账淡彩，
/// 保证在素纸浅色与哑光墨石深色主题中都不刺眼、不跳戏。
Color harmonizeCourseAccent(Color raw, Brightness brightness) {
  final hsl = HSLColor.fromColor(raw);
  final isDark = brightness == Brightness.dark;
  final maxSat = isDark ? 0.42 : 0.36;
  final minSat = hsl.saturation < 0.08 ? hsl.saturation : 0.22;
  final sat = hsl.saturation.clamp(minSat, maxSat);
  final lightness = isDark
      ? hsl.lightness.clamp(0.56, 0.68)
      : hsl.lightness.clamp(0.42, 0.54);
  return hsl.withSaturation(sat).withLightness(lightness).toColor();
}

/// 页面转场风格。
enum FluidTransitionStyle {
  /// 干脆的水平轻滑与淡入。
  sharedAxisHorizontal,

  /// 编辑页底部轻盈上滑淡入。
  modalLift,
}

/// 为 GoRouter 构建克制顺滑的自定义转场页。
CustomTransitionPage<T> buildFluidRoutePage<T>({
  required LocalKey key,
  required Widget child,
  FluidTransitionStyle style = FluidTransitionStyle.sharedAxisHorizontal,
}) {
  return CustomTransitionPage<T>(
    key: key,
    child: child,
    transitionDuration: const Duration(milliseconds: 240),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (MediaQuery.disableAnimationsOf(context)) {
        return child;
      }
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      final fade = CurvedAnimation(
        parent: animation,
        curve: const Interval(0.0, 0.78, curve: Curves.easeOut),
      );

      switch (style) {
        case FluidTransitionStyle.modalLift:
          final slide = Tween<Offset>(
            begin: const Offset(0, 0.05),
            end: Offset.zero,
          ).animate(curved);
          return FadeTransition(
            opacity: fade,
            child: SlideTransition(position: slide, child: child),
          );
        case FluidTransitionStyle.sharedAxisHorizontal:
          final slide = Tween<Offset>(
            begin: const Offset(0.06, 0),
            end: Offset.zero,
          ).animate(curved);
          return FadeTransition(
            opacity: fade,
            child: SlideTransition(position: slide, child: child),
          );
      }
    },
  );
}
