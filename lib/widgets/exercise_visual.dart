import 'dart:async';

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

  const ExerciseVisual({
    super.key,
    required this.exerciseId,
    required this.accentColor,
    required this.isAnimating,
  });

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
    with SingleTickerProviderStateMixin {
  late final AnimationController _lottieController;
  Timer? _frameTimer;

  String? _startAsset;
  String? _peakAsset;
  bool _isLottie = false;
  bool _lottieLoaded = false;
  bool _showPeak = false;

  @override
  void initState() {
    super.initState();
    _lottieController = AnimationController(vsync: this);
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
      _stopAnimations();
      _lottieLoaded = false;
      _showPeak = false;
      final cached = ExerciseVisual._cachedAssets;
      if (cached != null && cached.isNotEmpty) {
        _applyFromManifest(cached);
      } else {
        _resolveAssets();
      }
    } else if (oldWidget.isAnimating != widget.isAnimating) {
      _syncPlayback();
    }
  }

  void _stopAnimations() {
    _frameTimer?.cancel();
    _frameTimer = null;
    _lottieController.stop();
    _lottieController.reset();
  }

  void _syncPlayback() {
    if (_isLottie && _lottieLoaded) {
      if (widget.isAnimating) {
        _lottieController.repeat();
      } else {
        _lottieController.stop();
      }
      return;
    }

    _frameTimer?.cancel();
    _frameTimer = null;
    if (_startAsset != null && _peakAsset != null && widget.isAnimating) {
      _frameTimer = Timer.periodic(const Duration(milliseconds: 950), (_) {
        if (!mounted) return;
        setState(() => _showPeak = !_showPeak);
      });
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
      _showPeak = false;
      _syncPlayback();
      return;
    }

    // 2. Lottie
    final lottiePath = 'assets/animations/$id.json';
    if (assets.contains(lottiePath)) {
      _startAsset = lottiePath;
      _peakAsset = null;
      _isLottie = true;
      return;
    }

    // 3. Одиночная иллюстрация (статика / растяжка)
    for (final ext in const ['webp', 'gif', 'png', 'jpg', 'jpeg']) {
      final singlePath = 'assets/exercises/$id.$ext';
      if (assets.contains(singlePath)) {
        _startAsset = singlePath;
        _peakAsset = null;
        _isLottie = false;
        return;
      }
    }

    _startAsset = null;
    _peakAsset = null;
    _isLottie = false;
  }

  Future<void> _resolveAssets() async {
    final id = widget.exerciseId;
    final assets = await ExerciseVisual.preloadManifest();
    if (!mounted || widget.exerciseId != id) return;

    if (assets.isNotEmpty) {
      setState(() => _applyFromManifest(assets));
      return;
    }

    // Резервная проверка, если AssetManifest недоступен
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
        _showPeak = false;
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
        return;
      }
    }

    if (!mounted || widget.exerciseId != id) return;
    setState(() {
      _startAsset = null;
      _peakAsset = null;
      _isLottie = false;
    });
  }

  @override
  void dispose() {
    _frameTimer?.cancel();
    _lottieController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final start = _startAsset;
    if (start == null) return const SizedBox.shrink();

    final c = context.appColors;
    final peak = _peakAsset;

    Widget content;
    if (_isLottie) {
      content = Padding(
        padding: const EdgeInsets.all(8),
        child: Lottie.asset(
          start,
          controller: _lottieController,
          fit: BoxFit.contain,
          onLoaded: (composition) {
            _lottieController.duration = composition.duration;
            _lottieLoaded = true;
            _syncPlayback();
          },
        ),
      );
    } else if (peak != null) {
      content = AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        switchInCurve: Curves.easeInOut,
        switchOutCurve: Curves.easeInOut,
        child: Image.asset(
          _showPeak ? peak : start,
          key: ValueKey<String>(_showPeak ? peak : start),
          fit: BoxFit.contain,
          cacheWidth: 360,
          gaplessPlayback: true,
        ),
      );
    } else {
      content = Image.asset(
        start,
        fit: BoxFit.contain,
        cacheWidth: 360,
      );
    }

    return RepaintBoundary(
      child: Container(
        width: 156,
        height: 136,
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: c.border),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.card - 1),
          child: content,
        ),
      ),
    );
  }
}