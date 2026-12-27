import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

/// 分层触感震动反馈：让不同强度的操作拥有清晰的物理边界感。
///
/// 全部静默吞掉平台通道异常，避免在桌面/测试环境中报错。
abstract final class AppHaptics {
  /// 轻点刻度：周次箭头、星期/周次格、色板、开关与分段切换。
  static void tap() {
    unawaited(HapticFeedback.selectionClick().catchError((_) {}));
  }

  /// 轻量按压：点击课程卡片、悬浮按钮或打开弹层。
  static void cardPress() {
    unawaited(HapticFeedback.lightImpact().catchError((_) {}));
  }

  /// 长按顿挫：长按课程直达编辑、长按空白格快捷加课、长按 FAB 快捷菜单。
  static void longPress() {
    unawaited(HapticFeedback.mediumImpact().catchError((_) {}));
  }

  /// 翻页刻度：左右滑动跨周切换页面时的轻微卡点反馈。
  static void pageSnap() {
    unawaited(HapticFeedback.selectionClick().catchError((_) {}));
  }

  /// 成功确认：保存课程、切换学期、导入完成。
  static void confirm() {
    unawaited(HapticFeedback.mediumImpact().catchError((_) {}));
  }

  /// 警示顿挫：删除课程/学期、表单校验失败或越界提醒。
  static void warning() {
    unawaited(HapticFeedback.heavyImpact().catchError((_) {}));
  }
}

/// 果冻弹性按压容器：通过 [Listener] 感知按下/松开，不抢占子组件的手势竞技场，
/// 可安全包裹 InkWell、卡片、按钮与滚动列表项。
class TactileBounce extends StatefulWidget {
  final Widget child;
  final double pressedScale;
  final bool enabled;

  const TactileBounce({
    super.key,
    required this.child,
    this.pressedScale = 0.955,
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
        // 发生拖拽滚动时立刻回弹，不干扰滑动手感。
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
            ? const Duration(milliseconds: 90)
            : const Duration(milliseconds: 260),
        curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

/// 错峰入场动画：轻微上浮 + 缩放 + 淡入，自动尊重系统「减少动态效果」设置。
///
/// 全程使用有限时长的 [TweenAnimationBuilder]，不产生常驻 Ticker，
/// 兼顾丝滑视觉与测试稳定性。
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
    this.stepDelay = const Duration(milliseconds: 28),
    this.duration = const Duration(milliseconds: 300),
    this.offsetY = 14,
    this.beginScale = 0.95,
    this.curve = Curves.easeOutCubic,
  });

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    final delayMs = math.min(index * stepDelay.inMilliseconds, 260);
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

/// 从基础强调色推导和谐的邻近色相渐变，让卡片、横幅和轨道更有层次感。
LinearGradient harmonizedAccentGradient(
  Color base, {
  Brightness brightness = Brightness.light,
  AlignmentGeometry begin = Alignment.topLeft,
  AlignmentGeometry end = Alignment.bottomRight,
  double hueShift = 16,
}) {
  final hsl = HSLColor.fromColor(base);
  final isDark = brightness == Brightness.dark;
  final startColor = hsl
      .withLightness(
        (hsl.lightness + (isDark ? 0.04 : 0.03)).clamp(0.25, 0.78),
      )
      .toColor();
  final endColor = hsl
      .withHue((hsl.hue + hueShift) % 360)
      .withSaturation((hsl.saturation + 0.06).clamp(0.0, 1.0))
      .withLightness(
        (hsl.lightness + (isDark ? -0.04 : -0.05)).clamp(0.22, 0.72),
      )
      .toColor();
  return LinearGradient(
    begin: begin,
    end: end,
    colors: [startColor, endColor],
  );
}

/// 页面转场风格。
enum FluidTransitionStyle {
  /// 水平共享轴轻滑 + 微缩放（适合设置、学期、导入等层级深入页面）。
  sharedAxisHorizontal,

  /// 底部轻盈抬升 + 缩放淡入（适合新建/编辑课程页）。
  modalLift,
}

/// 为 GoRouter 构建带有流体过渡的自定义路由页。
CustomTransitionPage<T> buildFluidRoutePage<T>({
  required LocalKey key,
  required Widget child,
  FluidTransitionStyle style = FluidTransitionStyle.sharedAxisHorizontal,
}) {
  return CustomTransitionPage<T>(
    key: key,
    child: child,
    transitionDuration: const Duration(milliseconds: 300),
    reverseTransitionDuration: const Duration(milliseconds: 240),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (MediaQuery.disableAnimationsOf(context)) {
        return child;
      }
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutQuart,
        reverseCurve: Curves.easeInCubic,
      );
      final fade = CurvedAnimation(
        parent: animation,
        curve: const Interval(0.0, 0.72, curve: Curves.easeOut),
      );

      switch (style) {
        case FluidTransitionStyle.modalLift:
          final slide = Tween<Offset>(
            begin: const Offset(0, 0.075),
            end: Offset.zero,
          ).animate(curved);
          final scale = Tween<double>(begin: 0.965, end: 1.0).animate(curved);
          return FadeTransition(
            opacity: fade,
            child: SlideTransition(
              position: slide,
              child: ScaleTransition(scale: scale, child: child),
            ),
          );
        case FluidTransitionStyle.sharedAxisHorizontal:
          final slide = Tween<Offset>(
            begin: const Offset(0.11, 0),
            end: Offset.zero,
          ).animate(curved);
          final scale = Tween<double>(begin: 0.985, end: 1.0).animate(curved);
          return FadeTransition(
            opacity: fade,
            child: SlideTransition(
              position: slide,
              child: ScaleTransition(scale: scale, child: child),
            ),
          );
      }
    },
  );
}
