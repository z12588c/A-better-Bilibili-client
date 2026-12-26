
import 'dart:ui';

import 'package:PiliPlus/utils/storage.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 全局液态玻璃（Liquid Glass）外观控制与通用组件。
/// 默认关闭；开启后通过 [Get.updateMyAppTheme] 实时全局生效，不破坏任何原外观逻辑。
abstract final class LiquidGlass {
  static const String storageKey = 'liquidGlass';

  static final RxBool enabled = RxBool(
    GStorage.setting.get(storageKey, defaultValue: false) as bool,
  );

  static bool get isEnabled => enabled.value;

  static void setEnabled(bool value) {
    enabled.value = value;
    GStorage.setting.put(storageKey, value);
  }

  /// 在原有 [ThemeData] 基础上叠加液态玻璃材质配色与高光边框，
  /// 列表卡片采用轻量半透明高光材质以保证 120Hz 滚动流畅。
  static ThemeData applyToTheme(ThemeData theme) {
    if (!enabled.value) return theme;
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    // 独立二级页面使用不透明的环境光底色，避免路由压栈透视；
    // 主框架 tab 页会在 MainApp 内局部覆盖为透明，透出 LiquidGlassBackground 渐变。
    final ambientBase = isDark
        ? Color.alphaBlend(
            cs.primary.withValues(alpha: 0.14),
            const Color(0xFF0E1016),
          )
        : Color.alphaBlend(
            cs.primary.withValues(alpha: 0.08),
            const Color(0xFFF2F5FA),
          );

    final glassSurface = isDark
        ? Color.alphaBlend(
            cs.primary.withValues(alpha: 0.08),
            const Color(0xCC181A20),
          )
        : Color.alphaBlend(
            cs.primary.withValues(alpha: 0.06),
            const Color(0xD8FFFFFF),
          );

    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.16)
        : Colors.white.withValues(alpha: 0.72);

    return theme.copyWith(
      scaffoldBackgroundColor: ambientBase,
      appBarTheme: theme.appBarTheme.copyWith(
        backgroundColor: glassSurface.withValues(alpha: isDark ? 0.58 : 0.68),
      ),
      cardTheme: theme.cardTheme.copyWith(
        color: isDark
            ? Colors.white.withValues(alpha: 0.07)
            : Colors.white.withValues(alpha: 0.62),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: borderColor, width: 0.8),
        ),
      ),
      dialogTheme: theme.dialogTheme.copyWith(
        backgroundColor: glassSurface.withValues(alpha: isDark ? 0.84 : 0.90),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: borderColor, width: 1.0),
        ),
      ),
      bottomSheetTheme: theme.bottomSheetTheme.copyWith(
        backgroundColor: glassSurface.withValues(alpha: isDark ? 0.82 : 0.88),
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          side: BorderSide(color: borderColor, width: 0.9),
        ),
      ),
      popupMenuTheme: theme.popupMenuTheme.copyWith(
        color: glassSurface.withValues(alpha: isDark ? 0.86 : 0.92),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: borderColor, width: 0.8),
        ),
      ),
      navigationBarTheme: theme.navigationBarTheme.copyWith(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
      ),
      bottomNavigationBarTheme: theme.bottomNavigationBarTheme.copyWith(
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
    );
  }
}

/// 液态玻璃底层光晕画布：跟随当前主题色生成柔和弥散渐变，让上层毛玻璃有折射与层次感。
class LiquidGlassBackground extends StatelessWidget {
  const LiquidGlassBackground({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = ColorScheme.of(context);
    final isDark = cs.brightness == Brightness.dark;

    final baseTop = isDark
        ? Color.alphaBlend(
            cs.primary.withValues(alpha: 0.22),
            const Color(0xFF0D0F14),
          )
        : Color.alphaBlend(
            cs.primary.withValues(alpha: 0.14),
            const Color(0xFFF3F6FB),
          );
    final baseMid = isDark
        ? Color.alphaBlend(
            cs.tertiary.withValues(alpha: 0.14),
            const Color(0xFF101218),
          )
        : Color.alphaBlend(
            cs.tertiary.withValues(alpha: 0.10),
            const Color(0xFFF7F4FA),
          );
    final baseBottom = isDark
        ? Color.alphaBlend(
            cs.secondary.withValues(alpha: 0.18),
            const Color(0xFF0B0D12),
          )
        : Color.alphaBlend(
            cs.secondary.withValues(alpha: 0.12),
            const Color(0xFFEEF3FA),
          );

    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [baseTop, baseMid, baseBottom],
          ),
        ),
        child: child,
      ),
    );
  }
}

/// 液态玻璃悬浮容器：实时高斯模糊 + 双色渐变透光填充 + 镜面高光边框 + 柔和阴影。
/// 适用于侧边栏、底部导航栏、浮窗、设置面板等固定/悬浮层。
class LiquidGlassContainer extends StatelessWidget {
  const LiquidGlassContainer({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.blur = 20.0,
    this.padding,
    this.margin,
    this.darkSurface = false,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final double blur;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final bool darkSurface;

  @override
  Widget build(BuildContext context) {
    final cs = ColorScheme.of(context);
    final isDark = darkSurface || cs.brightness == Brightness.dark;

    final topColor = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.72);
    final bottomColor = isDark
        ? Colors.white.withValues(alpha: 0.05)
        : Colors.white.withValues(alpha: 0.42);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.22)
        : Colors.white.withValues(alpha: 0.85);

    final effectiveBlur = blur.clamp(0.0, 14.0);

    Widget content = RepaintBoundary(
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: effectiveBlur,
            sigmaY: effectiveBlur,
            tileMode: TileMode.clamp,
          ),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [topColor, bottomColor],
              ),
              border: Border.all(color: borderColor, width: 1.0),
            ),
            child: child,
          ),
        ),
      ),
    );

    if (margin != null) {
      content = Padding(padding: margin!, child: content);
    }
    return content;
  }
}
