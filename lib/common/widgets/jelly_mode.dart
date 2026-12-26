
import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/liquid_glass.dart';
import 'package:PiliPlus/common/widgets/scroll_behavior.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/physics.dart' show SpringSimulation;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 全局果冻模式（Jelly Mode）：让整个界面变得 QQ 弹弹。
/// 包含：
/// 1. 圆润饱满的果冻主题（大圆角、果冻柔光边框、胶囊按钮）
/// 2. 全局弹性果冻滚动物理（Bouncing + 拉伸回弹）
/// 3. 全局触控按压挤压回弹（volume-preserving squash & stretch）与果冻涟漪
/// 4. 弹性果冻页面转场动画
/// 5. 导航栏/侧边栏切换时的独立果冻弹跳
abstract final class JellyMode {
  static const String storageKey = 'jellyMode';

  static final RxBool enabled = RxBool(
    GStorage.setting.get(storageKey, defaultValue: false) as bool,
  );

  static bool get isEnabled => enabled.value;

  static void setEnabled(bool value) {
    enabled.value = value;
    GStorage.setting.put(storageKey, value);
  }

  /// 在原有 [ThemeData] 上叠加果冻圆润外观与弹性页面转场，
  /// 可独立使用，也可与液态玻璃模式同时开启。
  static ThemeData applyToTheme(ThemeData theme) {
    if (!enabled.value) return theme;
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isGlass = LiquidGlass.isEnabled;

    final jellyBorder = isDark
        ? cs.primary.withValues(alpha: 0.24)
        : cs.primary.withValues(alpha: 0.18);

    final cardColor = isGlass
        ? theme.cardTheme.color
        : (isDark
              ? Color.alphaBlend(
                  cs.primary.withValues(alpha: 0.08),
                  cs.surfaceContainerHigh,
                )
              : Color.alphaBlend(
                  cs.primary.withValues(alpha: 0.05),
                  Colors.white,
                ));

    return theme.copyWith(
      cardTheme: theme.cardTheme.copyWith(
        color: cardColor,
        elevation: isGlass ? 0 : 2,
        shadowColor: cs.primary.withValues(alpha: isDark ? 0.22 : 0.14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: jellyBorder, width: 1.0),
        ),
      ),
      dialogTheme: theme.dialogTheme.copyWith(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: jellyBorder, width: 1.1),
        ),
      ),
      bottomSheetTheme: theme.bottomSheetTheme.copyWith(
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          side: BorderSide(color: jellyBorder, width: 1.0),
        ),
      ),
      popupMenuTheme: theme.popupMenuTheme.copyWith(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: jellyBorder, width: 1.0),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const StadiumBorder(),
          shadowColor: Colors.transparent,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: const StadiumBorder(),
        ),
      ),
      chipTheme: theme.chipTheme.copyWith(
        shape: const StadiumBorder(),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: JellyPageTransitionsBuilder(),
          TargetPlatform.iOS: JellyPageTransitionsBuilder(),
          TargetPlatform.windows: JellyPageTransitionsBuilder(),
          TargetPlatform.macOS: JellyPageTransitionsBuilder(),
          TargetPlatform.linux: JellyPageTransitionsBuilder(),
        },
      ),
    );
  }
}

/// 果冻弹性页面转场：入场带有 Q 弹过冲缩放与轻微挤压拉伸，退场干脆利落。
class JellyPageTransitionsBuilder extends PageTransitionsBuilder {
  const JellyPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final fadeAnim = animation.drive(
      CurveTween(curve: const Interval(0.0, 0.65, curve: Curves.easeOut)),
    );
    return FadeTransition(
      opacity: fadeAnim,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, child) {
          final t = animation.value.clamp(0.0, 1.0);
          if (t >= 0.999) return child!;
          final isReverse = animation.status == AnimationStatus.reverse;
          if (isReverse) {
            final curveT = Curves.easeInCubic.transform(t);
            return Transform.scale(
              scale: 0.94 + 0.06 * curveT,
              filterQuality: FilterQuality.low,
              child: child,
            );
          }

          // 入场：先微微压扁再弹起过冲，最后 Q 弹回稳
          final overshoot = Curves.easeOutBack.transform(t);
          final wobble = math.sin(t * math.pi * 2.5) * (1.0 - t) * 0.032;
          final scaleX = (0.90 + 0.10 * overshoot) + wobble;
          final scaleY = (0.90 + 0.10 * overshoot) - wobble * 0.85;

          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(scaleX, scaleY, 1.0),
            filterQuality: FilterQuality.low,
            child: child,
          );
        },
        child: RepaintBoundary(child: child),
      ),
    );
  }
}

/// 果冻物理滚动：更大的弹性回弹幅度与软弹弹簧阻尼。
class JellyScrollPhysics extends BouncingScrollPhysics {
  const JellyScrollPhysics({super.parent});

  @override
  JellyScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return JellyScrollPhysics(parent: buildParent(ancestor));
  }

  @override
  SpringDescription get spring => const SpringDescription(
    mass: 0.72,
    stiffness: 165.0,
    damping: 13.5,
  );

  @override
  double frictionFactor(double overscrollFraction) {
    // 拉动越界时比默认更柔软有弹性
    return 0.62 * math.pow(1 - overscrollFraction, 2);
  }
}

/// 全局果冻滚动配置：自动让所有列表/网格/评论区获得 Q 弹滚动手感。
class JellyScrollBehavior extends CustomScrollBehavior {
  const JellyScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const JellyScrollPhysics(parent: AlwaysScrollableScrollPhysics());
  }
}

/// 全局果冻交互层：挂载在 App 根节点。
/// 关闭时零开销；开启后提供全局果冻滚动物理 + 触控按压挤压回弹 + 果冻水波纹。
class JellyAppWrapper extends StatefulWidget {
  const JellyAppWrapper({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  State<JellyAppWrapper> createState() => _JellyAppWrapperState();
}

class _JellyAppWrapperState extends State<JellyAppWrapper>
    with TickerProviderStateMixin {
  late final AnimationController _bounceCtrl;
  late final AnimationController _rippleCtrl;

  Offset? _downPos;
  Offset _ripplePos = Offset.zero;
  Alignment _pivot = Alignment.center;
  bool _isDragging = false;

  static const _jellySpring = SpringDescription(
    mass: 1.0,
    stiffness: 360.0,
    damping: 10.0,
  );

  @override
  void initState() {
    super.initState();
    _bounceCtrl = AnimationController.unbounded(vsync: this, value: 0.0);
    _rippleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
    );
  }

  @override
  void dispose() {
    _bounceCtrl.dispose();
    _rippleCtrl.dispose();
    super.dispose();
  }

  void _updatePivot(Offset globalPos) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      _pivot = Alignment.center;
      return;
    }
    final size = box.size;
    if (size.width <= 0 || size.height <= 0) {
      _pivot = Alignment.center;
      return;
    }
    final local = box.globalToLocal(globalPos);
    final ax = ((local.dx / size.width) * 2.0 - 1.0).clamp(-0.85, 0.85);
    final ay = ((local.dy / size.height) * 2.0 - 1.0).clamp(-0.85, 0.85);
    _pivot = Alignment(ax, ay);
    _ripplePos = local;
  }

  void _onPointerDown(PointerDownEvent event) {
    _downPos = event.position;
    _isDragging = false;
    _updatePivot(event.position);
    // 轻柔按压下陷
    _bounceCtrl.animateTo(
      1.0,
      duration: const Duration(milliseconds: 90),
      curve: Curves.easeOut,
    );
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (_downPos != null && !_isDragging) {
      if ((event.position - _downPos!).distance > 14.0) {
        _isDragging = true;
        // 拖动/滑动时平缓复位，不干扰列表滚动
        _bounceCtrl.animateTo(
          0.0,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
        );
      }
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    final wasDragging = _isDragging;
    _downPos = null;
    _isDragging = false;
    if (wasDragging) {
      _bounceCtrl.animateTo(
        0.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
      );
      return;
    }
    // 抬手瞬间释放弹簧，产生 QQ 弹弹的过冲回弹 + 果冻涟漪
    _rippleCtrl.forward(from: 0.0);
    final sim = SpringSimulation(_jellySpring, _bounceCtrl.value, 0.0, -5.6);
    _bounceCtrl.animateWith(sim);
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _downPos = null;
    _isDragging = false;
    _bounceCtrl.animateTo(
      0.0,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (!JellyMode.enabled.value) {
        return widget.child;
      }
      final cs = ColorScheme.of(context);
      return ScrollConfiguration(
        behavior: const JellyScrollBehavior(),
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _onPointerDown,
          onPointerMove: _onPointerMove,
          onPointerUp: _onPointerUp,
          onPointerCancel: _onPointerCancel,
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              AnimatedBuilder(
                animation: _bounceCtrl,
                builder: (context, child) {
                  final v = _bounceCtrl.value.clamp(-1.6, 1.6);
                  if (v.abs() < 0.0005) return child!;
                  // 体积守恒挤压拉伸：按下时微微变宽变矮，回弹时反向拉高再震荡回稳
                  final scaleX = 1.0 + v * 0.011;
                  final scaleY = 1.0 - v * 0.013;
                  return Transform(
                    alignment: _pivot,
                    transform: Matrix4.diagonal3Values(scaleX, scaleY, 1.0),
                    filterQuality: FilterQuality.low,
                    child: child,
                  );
                },
                child: RepaintBoundary(child: widget.child),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: _rippleCtrl,
                      builder: (context, _) {
                        if (!_rippleCtrl.isAnimating &&
                            _rippleCtrl.value == 0.0) {
                          return const SizedBox.shrink();
                        }
                        return CustomPaint(
                          willChange: true,
                          painter: _JellyRipplePainter(
                            center: _ripplePos,
                            progress: _rippleCtrl.value,
                            color: cs.primary,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}

class _JellyRipplePainter extends CustomPainter {
  const _JellyRipplePainter({
    required this.center,
    required this.progress,
    required this.color,
  });

  final Offset center;
  final double progress;
  final Color color;

  static final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
  static final Paint _strokePaint = Paint()..style = PaintingStyle.stroke;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.0 || progress >= 1.0) return;
    final t = Curves.easeOutCubic.transform(progress);
    final fade = (1.0 - progress).clamp(0.0, 1.0);
    final radius = 12.0 + t * 52.0;

    // 轻微椭圆抖动，像果冻液滴弹开
    final wobble = math.sin(progress * math.pi * 3.0) * fade * 0.14;
    final rx = radius * (1.0 + wobble);
    final ry = radius * (1.0 - wobble);

    final rect = Rect.fromCenter(
      center: center,
      width: rx * 2,
      height: ry * 2,
    );

    _fillPaint.color = color.withValues(alpha: 0.16 * fade);
    canvas.drawOval(rect, _fillPaint);

    _strokePaint
      ..color = color.withValues(alpha: 0.38 * fade)
      ..strokeWidth = 2.0 * (1.0 - t * 0.5);
    canvas.drawOval(rect, _strokePaint);
  }

  @override
  bool shouldRepaint(_JellyRipplePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.center != center ||
        oldDelegate.color != color;
  }
}

/// 导航栏/悬浮胶囊专用果冻弹跳容器：切换 Tab 或点击时触发明显的 duang~ 弹性变形。
class JellyBounceBox extends StatefulWidget {
  const JellyBounceBox({
    super.key,
    required this.child,
    this.triggerValue,
    this.borderRadius,
    this.decorateSurface = false,
  });

  final Widget child;
  final Object? triggerValue;
  final BorderRadius? borderRadius;
  final bool decorateSurface;

  @override
  State<JellyBounceBox> createState() => _JellyBounceBoxState();
}

class _JellyBounceBoxState extends State<JellyBounceBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  static const _spring = SpringDescription(
    mass: 1.0,
    stiffness: 300.0,
    damping: 9.0,
  );

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController.unbounded(vsync: this, value: 0.0);
  }

  @override
  void didUpdateWidget(covariant JellyBounceBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.triggerValue != widget.triggerValue) {
      _fireBounce();
    }
  }

  void _fireBounce() {
    final sim = SpringSimulation(_spring, 1.0, 0.0, -4.5);
    _ctrl.animateWith(sim);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget content = widget.child;
    if (widget.decorateSurface) {
      final cs = ColorScheme.of(context);
      final isDark = cs.brightness == Brightness.dark;
      final radius =
          widget.borderRadius ??
          const BorderRadius.vertical(top: Radius.circular(26));
      content = ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            color: isDark
                ? Color.alphaBlend(
                    cs.primary.withValues(alpha: 0.12),
                    cs.surfaceContainerHigh,
                  )
                : Color.alphaBlend(
                    cs.primary.withValues(alpha: 0.07),
                    Colors.white,
                  ),
            border: Border.all(
              color: cs.primary.withValues(alpha: isDark ? 0.25 : 0.18),
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: cs.primary.withValues(alpha: isDark ? 0.20 : 0.12),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: content,
        ),
      );
    }

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        final v = _ctrl.value.clamp(-1.5, 1.5);
        if (v.abs() < 0.0005) return child!;
        final scaleX = 1.0 + v * 0.048;
        final scaleY = 1.0 - v * 0.062;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.diagonal3Values(scaleX, scaleY, 1.0),
          filterQuality: FilterQuality.low,
          child: child,
        );
      },
      child: RepaintBoundary(child: content),
    );
  }
}
