import 'dart:ui';

import 'package:flutter/material.dart';

/// 将已保存的敏感值脱敏显示为圆点
String maskSecretValue(String value, {String emptyText = '未配置'}) {
  final v = value.trim();
  if (v.isEmpty) return emptyText;
  return '••••••••';
}

/// 液态玻璃容器：多层高斯模糊 + 斜向折射高光 + 极细镜面描边
class LiquidGlassBox extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final double blur;
  final EdgeInsetsGeometry? padding;
  final Color tint;
  final double borderOpacity;
  final List<BoxShadow>? shadows;

  const LiquidGlassBox({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.blur = 22,
    this.padding,
    this.tint = const Color(0x66161B2E),
    this.borderOpacity = 0.28,
    this.shadows,
  });

  @override
  Widget build(BuildContext context) {
    final highContrast = MediaQuery.highContrastOf(context);
    final surfaceTint = highContrast ? const Color(0xFF171B28) : tint;
    return Container(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: shadows ??
            [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.32),
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          enabled: !highContrast && blur > 0,
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: CustomPaint(
            foregroundPainter: _GlassRimPainter(
              borderRadius: borderRadius,
              opacity: borderOpacity,
            ),
            child: Container(
              padding: padding,
              decoration: BoxDecoration(
                borderRadius: borderRadius,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: 0.16),
                    surfaceTint,
                    surfaceTint.withValues(alpha: highContrast ? 1 : (tint.a * 0.9).clamp(0.0, 1.0)),
                    Colors.white.withValues(alpha: 0.05),
                  ],
                  stops: const [0.0, 0.28, 0.78, 1.0],
                ),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassRimPainter extends CustomPainter {
  final BorderRadius borderRadius;
  final double opacity;

  const _GlassRimPainter({
    required this.borderRadius,
    required this.opacity,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect).deflate(0.6);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: (opacity * 1.45).clamp(0.0, 0.85)),
          Colors.white.withValues(alpha: opacity * 0.35),
          Colors.white.withValues(alpha: opacity * 0.15),
          Colors.white.withValues(alpha: opacity * 0.85),
        ],
        stops: const [0.0, 0.35, 0.68, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _GlassRimPainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius || oldDelegate.opacity != opacity;
}

/// 液态玻璃圆形图标按钮
class LiquidGlassCircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final double iconSize;
  final Color iconColor;
  final double blur;

  const LiquidGlassCircleButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.size = 40,
    this.iconSize = 19,
    this.iconColor = Colors.white,
    this.blur = 20,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: LiquidGlassBox(
        borderRadius: BorderRadius.circular(size),
        blur: blur,
        borderOpacity: 0.34,
        tint: const Color(0x52121626),
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, color: iconColor, size: iconSize),
        ),
      ),
    );
  }
}

/// 敏感 Key 输入框：首次为空时明文可见，已有保存值时默认圆点遮蔽，可点眼睛切换
class SecretTextField extends StatefulWidget {
  final TextEditingController controller;
  final String? labelText;
  final String? hintText;
  final TextStyle? style;
  final bool hasSavedValue;
  final InputDecoration? decoration;

  const SecretTextField({
    super.key,
    required this.controller,
    this.labelText,
    this.hintText,
    this.style,
    this.hasSavedValue = false,
    this.decoration,
  });

  @override
  State<SecretTextField> createState() => _SecretTextFieldState();
}

class _SecretTextFieldState extends State<SecretTextField> {
  late bool _obscure;

  @override
  void initState() {
    super.initState();
    // 已有保存值时默认加密遮蔽显示为点；首次输入为空时明文可见
    _obscure = widget.hasSavedValue || widget.controller.text.trim().isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.decoration ??
        InputDecoration(
          labelText: widget.labelText,
          hintText: widget.hintText,
        );
    return TextField(
      controller: widget.controller,
      obscureText: _obscure,
      obscuringCharacter: '•',
      enableSuggestions: false,
      autocorrect: false,
      style: widget.style ?? const TextStyle(color: Colors.white, fontSize: 13.5),
      decoration: base.copyWith(
        suffixIcon: IconButton(
          tooltip: _obscure ? '显示' : '隐藏',
          icon: Icon(
            _obscure ? Icons.visibility_off_rounded : Icons.visibility_rounded,
            size: 18,
            color: Colors.white54,
          ),
          onPressed: () => setState(() => _obscure = !_obscure),
        ),
      ),
    );
  }
}
