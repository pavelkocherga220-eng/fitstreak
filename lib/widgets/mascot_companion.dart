import 'package:flutter/material.dart';

import '../services/cover_asset_resolver.dart';

/// Отображает позу маскота из assets/mascot/{pose}.{webp,png,jpg}
/// с мягкой пружинной анимацией появления. Если ассет не добавлен — показывает fallback.
class MascotCompanion extends StatefulWidget {
  final String pose;
  final double size;
  final Widget fallback;
  final bool animate;
  final BoxFit fit;

  const MascotCompanion({
    super.key,
    required this.pose,
    required this.size,
    required this.fallback,
    this.animate = true,
    this.fit = BoxFit.contain,
  });

  @override
  State<MascotCompanion> createState() => _MascotCompanionState();
}

class _MascotCompanionState extends State<MascotCompanion>
    with SingleTickerProviderStateMixin {
  String? _assetPath;
  AnimationController? _ctrl;
  Animation<double>? _scale;
  Animation<Offset>? _slide;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant MascotCompanion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pose != widget.pose) {
      _load();
    }
  }

  Future<void> _load() async {
    final path = await CoverAssetResolver.mascotPose(widget.pose);
    if (!mounted) return;
    setState(() => _assetPath = path);
    if (path != null && widget.animate) {
      _ctrl ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 480),
      );
      _scale ??= Tween<double>(begin: 0.90, end: 1.0).animate(
        CurvedAnimation(parent: _ctrl!, curve: Curves.easeOutBack),
      );
      _slide ??= Tween<Offset>(
        begin: const Offset(0, 0.08),
        end: Offset.zero,
      ).animate(
        CurvedAnimation(parent: _ctrl!, curve: Curves.easeOutCubic),
      );
      _ctrl!.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final path = _assetPath;
    if (path == null) return widget.fallback;

    final image = SizedBox(
      width: widget.size,
      height: widget.size,
      child: Image.asset(
        path,
        fit: widget.fit,
        errorBuilder: (_, _, _) => widget.fallback,
      ),
    );

    if (!widget.animate || _ctrl == null || _scale == null || _slide == null) {
      return image;
    }

    return FadeTransition(
      opacity: _ctrl!,
      child: SlideTransition(
        position: _slide!,
        child: ScaleTransition(scale: _scale!, child: image),
      ),
    );
  }
}