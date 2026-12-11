import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Тактильная 3D-кнопка в стиле Duolingo:
/// плотная нижняя 4px грань, физическое продавливание без Material-рипла и мягкий хаптик.
class Tactile3DButton extends StatefulWidget {
  final VoidCallback? onPressed;
  final String label;
  final IconData? icon;
  final Color color;
  final Color? lipColor;
  final Color foregroundColor;
  final double height;
  final double borderRadius;
  final double lipHeight;
  final bool isLoading;
  final bool expand;

  const Tactile3DButton({
    super.key,
    required this.onPressed,
    required this.label,
    this.icon,
    required this.color,
    this.lipColor,
    this.foregroundColor = Colors.white,
    this.height = 54,
    this.borderRadius = 16,
    this.lipHeight = 4.0,
    this.isLoading = false,
    this.expand = true,
  });

  static Color darkenLip(Color base) {
    final hsl = HSLColor.fromColor(base);
    return hsl
        .withLightness((hsl.lightness - 0.16).clamp(0.06, 0.92))
        .withSaturation((hsl.saturation + 0.04).clamp(0.0, 1.0))
        .toColor();
  }

  @override
  State<Tactile3DButton> createState() => _Tactile3DButtonState();
}

class _Tactile3DButtonState extends State<Tactile3DButton> {
  bool _pressed = false;

  bool get _enabled => widget.onPressed != null && !widget.isLoading;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  void _handleTapDown(TapDownDetails _) {
    if (!_enabled) return;
    HapticFeedback.lightImpact();
    _setPressed(true);
  }

  void _handleTapUp(TapUpDetails _) {
    _setPressed(false);
  }

  void _handleTapCancel() {
    _setPressed(false);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final faceColor = _enabled
        ? widget.color
        : (isDark ? const Color(0xFF2A2F3A) : const Color(0xFFCBD5E1));
    final bottomColor = _enabled
        ? (widget.lipColor ?? Tactile3DButton.darkenLip(widget.color))
        : (isDark ? const Color(0xFF1D212A) : const Color(0xFF94A3B8));
    final textColor = _enabled
        ? widget.foregroundColor
        : (isDark ? const Color(0xFF64748B) : const Color(0xFF64748B));

    final lip = widget.lipHeight;
    final isDown = _pressed && _enabled;

    final buttonBody = SizedBox(
      height: widget.height + lip,
      width: widget.expand ? double.infinity : null,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          // Нижняя 3D-грань (подложка)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: widget.height,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: bottomColor,
                borderRadius: BorderRadius.circular(widget.borderRadius),
              ),
            ),
          ),
          // Верхняя подвижная крышка кнопки
          AnimatedPositioned(
            duration: const Duration(milliseconds: 70),
            curve: Curves.easeOut,
            left: 0,
            right: 0,
            top: isDown ? lip : 0,
            height: widget.height,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: faceColor,
                borderRadius: BorderRadius.circular(widget.borderRadius),
                border: Border.all(
                  color: Colors.white.withValues(alpha: _enabled ? 0.16 : 0.04),
                  width: 1,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Center(
                  child: widget.isLoading
                      ? SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: textColor,
                          ),
                        )
                      : Row(
                          mainAxisSize: widget.expand
                              ? MainAxisSize.max
                              : MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (widget.icon != null) ...[
                              Icon(widget.icon, size: 22, color: textColor),
                              const SizedBox(width: 8),
                            ],
                            Flexible(
                              child: Text(
                                widget.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.1,
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: _handleTapDown,
        onTapUp: _handleTapUp,
        onTapCancel: _handleTapCancel,
        onTap: _enabled ? widget.onPressed : null,
        child: buttonBody,
      ),
    );
  }
}