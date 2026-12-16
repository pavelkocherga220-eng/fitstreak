import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';

import '../theme/app_theme.dart';

/// Отображает наглядную демонстрацию упражнения с синхронным O(1)-поиском
/// ассетов через закешированный AssetManifest (без лишнего дискового I/O).
class ExerciseVisual extends StatefulWidget {
  final String exerciseId;
  final Color accentColor;
  final bool isAnimating;

  /// Режим круглого студийного медальона (для обновлённого экрана тренировки).
  final bool circular;
  final double? size;
  final Color? backgroundColor;
  final Widget? fallback;

  const ExerciseVisual({
    super.key,
    required this.exerciseId,
    required this.accentColor,
    required this.isAnimating,
    this.circular = false,
    this.size,
    this.backgroundColor,
    this.fallback,
  });

  /// Базовый оттенок фона 2D-иллюстраций RepDB для бесшовной интеграции.
  static const Color studioBackdrop = Color(0xFFE6F3FA);

  static Set<String>? _cachedAssets;
  static Future<Set<String>>? _manifestAssetsFuture;

  @visibleForTesting
  static void setCachedAssetsForTest(Set<String>? assets) {
    _cachedAssets = assets;
    _manifestAssetsFuture = null;
  }

  /// Загружает и кеширует список ассетов в память для мгновенного показа упражнений.
  static Future<Set<String>> preloadManifest() {
    if (_cachedAssets != null && _cachedAssets!.isNotEmpty) {
      return Future.value(_cachedAssets!);
    }
    return _manifestAssetsFuture ??=
        AssetManifest.loadFromAssetBundle(rootBundle).then((manifest) {
          final set = manifest.listAssets().toSet();
          if (set.isNotEmpty) {
            _cachedAssets = set;
          }
          return set;
        }).catchError((_) {
          _manifestAssetsFuture = null;
          return <String>{};
        });
  }

  @override
  State<ExerciseVisual> createState() => _ExerciseVisualState();
}

class _ExerciseVisualState extends State<ExerciseVisual>
    with TickerProviderStateMixin {
  static final Tween<double> _transitionScaleTween = Tween<double>(
    begin: 0.94,
    end: 1.0,
  );
  static const AlwaysStoppedAnimation<double> _idleAnimation =
      AlwaysStoppedAnimation<double>(0.0);

  late final AnimationController _lottieController;
  late final AnimationController _morphController;
  late final AnimationController _breatheController;

  String? _startAsset;
  String? _peakAsset;
  bool _isLottie = false;
  bool _lottieLoaded = false;

  @override
  void initState() {
    super.initState();
    _lottieController = AnimationController(vsync: this);
    _morphController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    );
    _breatheController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    );
    final cached = ExerciseVisual._cachedAssets;
    if (cached != null && cached.isNotEmpty) {
      _applyFromManifest(cached);
    } else {
      _resolveAssets();
    }
  }

  @override
  void didUpdateWidget(covariant ExerciseVisual oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.exerciseId != widget.exerciseId) {
      _stopAndResetAnimations();
      _lottieLoaded = false;
      final cached = ExerciseVisual._cachedAssets;
      if (cached != null && cached.isNotEmpty) {
        _applyFromManifest(cached);
      } else {
        _startAsset = null;
        _peakAsset = null;
        _isLottie = false;
        _resolveAssets();
      }
    } else if (oldWidget.isAnimating != widget.isAnimating) {
      _syncPlayback();
    }
  }

  void _stopAndResetAnimations() {
    _lottieController
      ..stop()
      ..reset();
    _morphController
      ..stop()
      ..reset();
    _breatheController
      ..stop()
      ..reset();
  }

  bool _isAnimatedRaster(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.gif') || lower.endsWith('_anim.webp');
  }

  void _syncPlayback() {
    final start = _startAsset;
    if (start == null) {
      _lottieController.stop();
      _morphController.stop();
      _breatheController.stop();
      return;
    }

    if (_isLottie) {
      _morphController.stop();
      _breatheController.stop();
      if (_lottieLoaded && widget.isAnimating) {
        _lottieController.repeat();
      } else {
        _lottieController.stop();
      }
      return;
    }

    if (_peakAsset != null) {
      _lottieController.stop();
      _breatheController.stop();
      if (widget.isAnimating) {
        _morphController.repeat();
      } else {
        _morphController.stop();
      }
      return;
    }

    _lottieController.stop();
    _morphController.stop();
    final isGif = _isAnimatedRaster(start);
    if (widget.isAnimating && !isGif) {
      _breatheController.repeat(reverse: true);
    } else {
      _breatheController.stop();
    }
  }

  void _applyFromManifest(Set<String> assets) {
    final id = widget.exerciseId;

    // 1. Пара RepDB (start + peak)
    final startPath = 'assets/exercises/${id}_start.webp';
    final peakPath = 'assets/exercises/${id}_peak.webp';
    if (assets.contains(startPath) && assets.contains(peakPath)) {
      _startAsset = startPath;
      _peakAsset = peakPath;
      _isLottie = false;
      _syncPlayback();
      return;
    }

    // 2. Lottie
    final lottiePath = 'assets/animations/$id.json';
    if (assets.contains(lottiePath)) {
      _startAsset = lottiePath;
      _peakAsset = null;
      _isLottie = true;
      _syncPlayback();
      return;
    }

    // 3. Анимированный WebP или одиночная иллюстрация (статика / растяжка)
    final animWebpPath = 'assets/exercises/${id}_anim.webp';
    if (assets.contains(animWebpPath)) {
      _startAsset = animWebpPath;
      _peakAsset = null;
      _isLottie = false;
      _syncPlayback();
      return;
    }

    for (final ext in const ['webp', 'gif', 'png', 'jpg', 'jpeg']) {
      final singlePath = 'assets/exercises/$id.$ext';
      if (assets.contains(singlePath)) {
        _startAsset = singlePath;
        _peakAsset = null;
        _isLottie = false;
        _syncPlayback();
        return;
      }
    }

    _startAsset = null;
    _peakAsset = null;
    _isLottie = false;
    _syncPlayback();
  }

  Future<void> _resolveAssets() async {
    final id = widget.exerciseId;
    final assets = await ExerciseVisual.preloadManifest();
    if (!mounted || widget.exerciseId != id) return;

    if (assets.isNotEmpty) {
      setState(() => _applyFromManifest(assets));
      return;
    }

    Future<bool> hasAsset(String path) async {
      try {
        await rootBundle.load(path);
        return true;
      } catch (_) {
        return false;
      }
    }

    final startPath = 'assets/exercises/${id}_start.webp';
    final peakPath = 'assets/exercises/${id}_peak.webp';
    if (await hasAsset(startPath) && await hasAsset(peakPath)) {
      if (!mounted || widget.exerciseId != id) return;
      setState(() {
        _startAsset = startPath;
        _peakAsset = peakPath;
        _isLottie = false;
      });
      _syncPlayback();
      return;
    }

    final animWebpPath = 'assets/exercises/${id}_anim.webp';
    if (await hasAsset(animWebpPath)) {
      if (!mounted || widget.exerciseId != id) return;
      setState(() {
        _startAsset = animWebpPath;
        _peakAsset = null;
        _isLottie = false;
      });
      _syncPlayback();
      return;
    }

    for (final ext in const ['webp', 'gif', 'png', 'jpg', 'jpeg']) {
      final singlePath = 'assets/exercises/$id.$ext';
      if (await hasAsset(singlePath)) {
        if (!mounted || widget.exerciseId != id) return;
        setState(() {
          _startAsset = singlePath;
          _peakAsset = null;
          _isLottie = false;
        });
        _syncPlayback();
        return;
      }
    }

    if (!mounted || widget.exerciseId != id) return;
    setState(() {
      _startAsset = null;
      _peakAsset = null;
      _isLottie = false;
    });
    _syncPlayback();
  }

  @override
  void dispose() {
    _lottieController.dispose();
    _morphController.dispose();
    _breatheController.dispose();
    super.dispose();
  }

  /// Плавная атлетическая кривая каденции:
  /// эксцентрический подъём (0→0.42), пиковая фиксация (0.42→0.58),
  /// концентрический возврат (0.58→1.0).
  static double _cadenceEffort(double t) {
    if (t <= 0.42) {
      return Curves.easeInOutCubic.transform((t / 0.42).clamp(0.0, 1.0));
    }
    if (t <= 0.58) {
      return 1.0;
    }
    return 1.0 -
        Curves.easeInOutCubic.transform(((t - 0.58) / 0.42).clamp(0.0, 1.0));
  }

  Animation<double> _activeTempoAnimation({
    required String? peak,
    required bool isGif,
  }) {
    if (_isLottie) return _lottieController;
    if (peak != null) return _morphController;
    if (!isGif) return _breatheController;
    return _idleAnimation;
  }

  double _computeTempoIntensity({
    required String? peak,
    required bool isGif,
  }) {
    if (!widget.isAnimating) return 0.0;
    if (peak != null) return _cadenceEffort(_morphController.value);
    if (_isLottie) return _lottieController.value.clamp(0.0, 1.0);
    if (!isGif) return Curves.easeInOutSine.transform(_breatheController.value);
    return 0.0;
  }

  Widget _buildVisualContent({
    required String start,
    required String? peak,
    required int decodeWidth,
    required bool isGif,
  }) {
    if (_isLottie) {
      return Padding(
        padding: const EdgeInsets.all(10),
        child: Lottie.asset(
          start,
          controller: _lottieController,
          fit: BoxFit.contain,
          onLoaded: (composition) {
            _lottieController.duration = composition.duration == Duration.zero
                ? const Duration(seconds: 2)
                : composition.duration;
            _lottieLoaded = true;
            _syncPlayback();
          },
        ),
      );
    }

    if (peak != null) {
      final startImage = Image.asset(
        start,
        key: ValueKey<String>('start_$start'),
        fit: BoxFit.contain,
        cacheWidth: decodeWidth,
        gaplessPlayback: true,
      );
      // DecoratedBox + DecorationImage keeps the peak frame cached and
      // mounted without adding a second Image widget to the element tree.
      final peakLayer = DecoratedBox(
        key: ValueKey<String>('peak_$peak'),
        decoration: BoxDecoration(
          image: DecorationImage(
            image: ResizeImage.resizeIfNeeded(
              decodeWidth,
              null,
              AssetImage(peak),
            ),
            fit: BoxFit.contain,
          ),
        ),
      );

      return AnimatedBuilder(
        animation: _morphController,
        builder: (context, _) {
          final effort = _cadenceEffort(_morphController.value);
          return Transform.translate(
            offset: Offset(0, -2.5 * effort),
            child: Transform.scale(
              scale: 1.0 + 0.03 * effort,
              child: Stack(
                fit: StackFit.expand,
                alignment: Alignment.center,
                children: [
                  startImage,
                  Opacity(opacity: effort, child: peakLayer),
                ],
              ),
            ),
          );
        },
      );
    }

    if (!isGif) {
      final singleImage = Image.asset(
        start,
        key: ValueKey<String>('single_$start'),
        fit: BoxFit.contain,
        cacheWidth: decodeWidth,
        gaplessPlayback: true,
      );

      return AnimatedBuilder(
        animation: _breatheController,
        child: singleImage,
        builder: (context, child) {
          final breathe = Curves.easeInOutSine.transform(
            _breatheController.value,
          );
          return Transform.scale(
            scale: 1.0 + 0.018 * breathe,
            child: child,
          );
        },
      );
    }

    return Image.asset(
      start,
      key: ValueKey<String>('gif_$start'),
      fit: BoxFit.contain,
      gaplessPlayback: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final start = _startAsset;
    if (start == null) {
      return widget.fallback ?? const SizedBox.shrink();
    }

    final c = context.appColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final peak = _peakAsset;
    final decodeWidth = widget.circular ? 520 : 360;
    final isGif = _isAnimatedRaster(start);
    final softenRepDb = widget.circular && isDark && !isGif && !_isLottie;

    final rawContent = _buildVisualContent(
      start: start,
      peak: peak,
      decodeWidth: decodeWidth,
      isGif: isGif,
    );

    // #E6F3FA * #C2CEDB = #AFC4D7 — убирает ослепляющий блик в тёмном плеере без шва
    final tintedContent = softenRepDb
        ? ColorFiltered(
            colorFilter: const ColorFilter.mode(
              Color(0xFFC2CEDB),
              BlendMode.modulate,
            ),
            child: rawContent,
          )
        : rawContent;

    final switchedContent = AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        fit: StackFit.expand,
        alignment: Alignment.center,
        children: [
          ...previousChildren,
          ?currentChild,
        ],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: _transitionScaleTween.animate(animation),
          child: child,
        ),
      ),
      child: KeyedSubtree(
        key: ValueKey<String>(widget.exerciseId),
        child: tintedContent,
      ),
    );

    final tempoAnimation = _activeTempoAnimation(peak: peak, isGif: isGif);

    if (widget.circular) {
      final d = widget.size ?? 220;
      final isBreathing = peak == null && !_isLottie && !isGif;

      final medallionBody = ClipOval(
        child: Container(
          width: d,
          height: d,
          color: isGif
              ? const Color(0xFF181C1F)
              : (softenRepDb
                    ? const Color(0xFFAFC4D7)
                    : (widget.backgroundColor ??
                          ExerciseVisual.studioBackdrop)),
          padding: isGif ? EdgeInsets.zero : const EdgeInsets.all(10),
          child: Stack(
            fit: StackFit.expand,
            children: [
              switchedContent,
              if (softenRepDb)
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        stops: const [0.76, 1.0],
                        colors: [
                          Colors.transparent,
                          const Color(0xFF0F1115).withValues(alpha: 0.42),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );

      return RepaintBoundary(
        child: SizedBox(
          width: d,
          height: d,
          child: AnimatedBuilder(
            animation: tempoAnimation,
            child: medallionBody,
            builder: (context, child) {
              final intensity = _computeTempoIntensity(
                peak: peak,
                isGif: isGif,
              );
              final glowAlpha = widget.isAnimating
                  ? (isDark
                        ? 0.16 + 0.16 * intensity
                        : 0.12 + 0.14 * intensity)
                  : (isDark ? 0.08 : 0.06);
              final glowBlur = widget.isAnimating
                  ? 18.0 + 8.0 * intensity
                  : 12.0;

              return DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: widget.accentColor.withValues(alpha: glowAlpha),
                      blurRadius: glowBlur,
                      spreadRadius: widget.isAnimating ? 1.5 * intensity : 0.0,
                    ),
                  ],
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    child!,
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _MedallionTempoPainter(
                          accentColor: widget.accentColor,
                          isAnimating: widget.isAnimating,
                          isBreathing: isBreathing,
                          isDualFrame: peak != null,
                          progress: _isLottie
                              ? _lottieController.value
                              : _morphController.value,
                          effort: intensity,
                          isDark: isDark,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
    }

    return RepaintBoundary(
      child: Container(
        width: widget.size ?? 156,
        height: widget.size ?? 136,
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: widget.backgroundColor ?? c.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: c.border),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.card - 1),
          child: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.2),
                    radius: 0.95,
                    colors: [
                      widget.accentColor.withValues(
                        alpha: isDark ? 0.10 : 0.06,
                      ),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
              switchedContent,
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.card - 1),
                    border: Border.all(
                      color: Colors.white.withValues(
                        alpha: isDark ? 0.07 : 0.55,
                      ),
                    ),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.center,
                      colors: [
                        Colors.white.withValues(alpha: isDark ? 0.05 : 0.16),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              if (widget.isAnimating)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 3,
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: tempoAnimation,
                      builder: (context, _) {
                        final intensity = _computeTempoIntensity(
                          peak: peak,
                          isGif: isGif,
                        );
                        final factor = (0.08 + 0.92 * intensity).clamp(
                          0.0,
                          1.0,
                        );
                        return ColoredBox(
                          color: widget.accentColor.withValues(alpha: 0.14),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: factor,
                              heightFactor: 1.0,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: widget.accentColor,
                                  borderRadius: const BorderRadius.horizontal(
                                    right: Radius.circular(2),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: widget.accentColor.withValues(
                                        alpha: 0.45,
                                      ),
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MedallionTempoPainter extends CustomPainter {
  final Color accentColor;
  final bool isAnimating;
  final bool isBreathing;
  final bool isDualFrame;
  final double progress;
  final double effort;
  final bool isDark;

  const _MedallionTempoPainter({
    required this.accentColor,
    required this.isAnimating,
    required this.isBreathing,
    required this.isDualFrame,
    required this.progress,
    required this.effort,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final arcRect = (Offset.zero & size).deflate(1.5);

    final trackPaint = Paint()
      ..color = accentColor.withValues(alpha: isDark ? 0.18 : 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    canvas.drawOval(arcRect, trackPaint);

    if (!isAnimating) return;

    if (isBreathing) {
      final breathPaint = Paint()
        ..color = accentColor.withValues(alpha: 0.24 + 0.36 * effort)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0 + 1.0 * effort;
      canvas.drawOval(arcRect, breathPaint);
      return;
    }

    const fullCircle = math.pi * 2;
    const minBead = 0.04;
    late final double startAngle;
    late final double sweepAngle;

    if (isDualFrame) {
      final arcSpan = minBead + (fullCircle - minBead) * effort;
      if (progress <= 0.58) {
        startAngle = -math.pi / 2;
        sweepAngle = progress > 0.42 ? fullCircle : arcSpan;
      } else {
        startAngle = -math.pi / 2 + (fullCircle - minBead) * (1.0 - effort);
        sweepAngle = arcSpan;
      }
    } else {
      startAngle = -math.pi / 2;
      sweepAngle = math.max(minBead, fullCircle * progress);
    }

    final glowPaint = Paint()
      ..color = accentColor.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.6
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, startAngle, sweepAngle, false, glowPaint);

    final activePaint = Paint()
      ..color = accentColor.withValues(alpha: 0.88)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(arcRect, startAngle, sweepAngle, false, activePaint);
  }

  @override
  bool shouldRepaint(covariant _MedallionTempoPainter oldDelegate) {
    return oldDelegate.accentColor != accentColor ||
        oldDelegate.isAnimating != isAnimating ||
        oldDelegate.isBreathing != isBreathing ||
        oldDelegate.isDualFrame != isDualFrame ||
        oldDelegate.progress != progress ||
        oldDelegate.effort != effort ||
        oldDelegate.isDark != isDark;
  }
}