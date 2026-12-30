import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_strings.dart';
import '../logic/mascot_phrases.dart';
import '../providers/streak_provider.dart';
import '../services/cover_asset_resolver.dart';
import '../theme/app_theme.dart';

/// Отображает позу Маскота-компаньона из `assets/mascot/{pose}.{webp,png,jpg}`
/// с мягкой пружинной анимацией появления, живой idle-анимацией (отключаемой при
/// включённой системной настройке уменьшения анимаций) и опциональной тап-реакцией
/// с хаптиком и временным речевым пузырём.
class MascotCompanion extends StatefulWidget {
  final String pose;
  final String? lookId;
  final double size;
  final Widget fallback;
  final bool animate;
  final bool enableIdle;
  final bool interactive;
  final bool showFloatingBubble;
  final BoxFit fit;
  final MascotPhraseContext? phraseContext;
  final List<String>? customPhrases;
  final Duration bubbleDuration;
  final ValueChanged<String>? onTapReaction;

  const MascotCompanion({
    super.key,
    required this.pose,
    this.lookId,
    required this.size,
    required this.fallback,
    this.animate = true,
    this.enableIdle = true,
    this.interactive = false,
    this.showFloatingBubble = true,
    this.fit = BoxFit.contain,
    this.phraseContext,
    this.customPhrases,
    this.bubbleDuration = const Duration(milliseconds: 2800),
    this.onTapReaction,
  });

  @override
  State<MascotCompanion> createState() => _MascotCompanionState();
}

class _MascotCompanionState extends State<MascotCompanion>
    with TickerProviderStateMixin {
  String? _assetPath;
  AnimationController? _entranceCtrl;
  Animation<double>? _entranceScale;
  Animation<Offset>? _entranceSlide;

  AnimationController? _idleCtrl;
  Animation<double>? _idleBob;
  Animation<double>? _idleScale;

  AnimationController? _tapCtrl;
  Animation<double>? _tapScale;

  bool _disableAnimations = false;
  int _phraseIndex = -1;
  OverlayEntry? _bubbleEntry;
  Timer? _bubbleTimer;
  String? _providerLookId;
  ProviderSubscription<String?>? _lookSubscription;
  bool _lookListenerAttached = false;

  String? get _effectiveLookId => widget.lookId ?? _providerLookId;

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disabled = MediaQuery.disableAnimationsOf(context);
    if (disabled != _disableAnimations) {
      _disableAnimations = disabled;
      _syncIdleAnimation();
    }
    if (!_lookListenerAttached) {
      _lookListenerAttached = true;
      _attachLookSubscription();
      _load();
    }
  }

  void _attachLookSubscription() {
    if (widget.lookId != null) return;
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      _providerLookId = container.read(streakProvider).equippedMascotLookId;
      _lookSubscription?.close();
      _lookSubscription = container.listen<String?>(
        streakProvider.select((s) => s.equippedMascotLookId),
        (_, next) {
          if (next != _providerLookId) {
            _providerLookId = next;
            if (widget.lookId == null) {
              _load();
            }
          }
        },
      );
    } catch (_) {
      // Standalone widget tests without ProviderScope safely default to base mascot.
      _providerLookId = null;
    }
  }

  @override
  void didUpdateWidget(covariant MascotCompanion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lookId != widget.lookId) {
      if (widget.lookId != null) {
        _lookSubscription?.close();
        _lookSubscription = null;
      } else {
        _attachLookSubscription();
      }
      _load();
    } else if (oldWidget.pose != widget.pose) {
      _load();
    }
    if (oldWidget.animate != widget.animate ||
        oldWidget.enableIdle != widget.enableIdle) {
      _syncIdleAnimation();
    }
    if (oldWidget.interactive && !widget.interactive) {
      _dismissBubble();
    }
  }

  void _ensureIdleController() {
    if (_idleCtrl != null) return;
    _idleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    final curved = CurvedAnimation(parent: _idleCtrl!, curve: Curves.easeInOut);
    _idleBob = Tween<double>(begin: 0.0, end: -3.0).animate(curved);
    _idleScale = Tween<double>(begin: 1.0, end: 1.032).animate(curved);
  }

  void _syncIdleAnimation() {
    final shouldRun =
        _assetPath != null &&
        widget.animate &&
        widget.enableIdle &&
        !_disableAnimations;
    if (shouldRun) {
      _ensureIdleController();
      if (!_idleCtrl!.isAnimating) {
        _idleCtrl!.repeat(reverse: true);
      }
    } else if (_idleCtrl != null) {
      _idleCtrl!.stop();
      _idleCtrl!.value = 0.0;
    }
  }

  void _ensureTapController() {
    if (_tapCtrl != null) return;
    _tapCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _tapScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.88).chain(
          CurveTween(curve: Curves.easeOut),
        ),
        weight: 22,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 0.88, end: 1.11).chain(
          CurveTween(curve: Curves.easeOutBack),
        ),
        weight: 38,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.11, end: 1.0).chain(
          CurveTween(curve: Curves.easeOut),
        ),
        weight: 40,
      ),
    ]).animate(_tapCtrl!);
  }

  Future<void> _load() async {
    final targetPose = widget.pose;
    final targetLook = _effectiveLookId;
    final path = await CoverAssetResolver.mascotPose(
      targetPose,
      lookId: targetLook,
    );
    if (!mounted) return;
    if (targetPose != widget.pose || targetLook != _effectiveLookId) return;
    setState(() => _assetPath = path);
    if (path != null && widget.animate && !_disableAnimations) {
      _entranceCtrl ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 480),
      );
      _entranceScale ??= Tween<double>(begin: 0.90, end: 1.0).animate(
        CurvedAnimation(parent: _entranceCtrl!, curve: Curves.easeOutBack),
      );
      _entranceSlide ??= Tween<Offset>(
        begin: const Offset(0, 0.08),
        end: Offset.zero,
      ).animate(
        CurvedAnimation(parent: _entranceCtrl!, curve: Curves.easeOutCubic),
      );
      _entranceCtrl!.forward(from: 0);
    }
    _syncIdleAnimation();
  }

  String _nextPhrase(BuildContext context) {
    final s = AppStrings.of(context);
    final pool = (widget.customPhrases != null && widget.customPhrases!.isNotEmpty)
        ? widget.customPhrases!
        : mascotPhrasesFor(
            widget.phraseContext ?? mascotContextForPose(widget.pose),
            s,
          );
    _phraseIndex = (_phraseIndex + 1) % pool.length;
    return pool[_phraseIndex];
  }

  void _handleTap() {
    HapticFeedback.lightImpact();
    if (!_disableAnimations) {
      _ensureTapController();
      _tapCtrl!.forward(from: 0);
    }
    final phrase = _nextPhrase(context);
    widget.onTapReaction?.call(phrase);
    if (widget.showFloatingBubble) {
      _showBubble(phrase);
    }
  }

  void _showBubble(String phrase) {
    _dismissBubble();
    final overlay = Overlay.maybeOf(context);
    final renderBox = context.findRenderObject() as RenderBox?;
    if (overlay == null || renderBox == null || !renderBox.hasSize) return;

    final targetOffset = renderBox.localToGlobal(Offset.zero);
    final targetSize = renderBox.size;
    final screen = MediaQuery.sizeOf(context);
    final c = context.appColors;
    final isDark = context.isDarkTheme;
    const maxBubbleWidth = 228.0;
    const pad = 12.0;
    final centerX = targetOffset.dx + targetSize.width / 2;
    final left = (centerX - maxBubbleWidth / 2)
        .clamp(pad, math.max(pad, screen.width - maxBubbleWidth - pad))
        .toDouble();
    final showBelow = targetOffset.dy < 92;
    final top = showBelow
        ? (targetOffset.dy + targetSize.height + 8)
            .clamp(pad, math.max(pad, screen.height - 96))
            .toDouble()
        : (targetOffset.dy - 64)
            .clamp(pad, math.max(pad, screen.height - 96))
            .toDouble();

    final entry = OverlayEntry(
      builder: (_) => Positioned(
        left: left,
        top: top,
        width: maxBubbleWidth,
        child: IgnorePointer(
          child: Material(
            color: Colors.transparent,
            child: Align(
              alignment: showBelow ? Alignment.topCenter : Alignment.bottomCenter,
              child: Container(
                key: const Key('mascot_speech_bubble'),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: isDark ? c.surfaceElevated : c.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: c.primary.withValues(alpha: 0.45),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.36 : 0.12),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Text(
                  phrase,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                    height: 1.25,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    _bubbleEntry = entry;
    overlay.insert(entry);
    _bubbleTimer = Timer(widget.bubbleDuration, _dismissBubble);
  }

  void _dismissBubble() {
    _bubbleTimer?.cancel();
    _bubbleTimer = null;
    _bubbleEntry?.remove();
    _bubbleEntry = null;
  }

  @override
  void deactivate() {
    _dismissBubble();
    super.deactivate();
  }

  @override
  void dispose() {
    _dismissBubble();
    _lookSubscription?.close();
    _entranceCtrl?.dispose();
    _idleCtrl?.dispose();
    _tapCtrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final path = _assetPath;
    Widget content = path == null
        ? widget.fallback
        : SizedBox(
            width: widget.size,
            height: widget.size,
            child: Image.asset(
              path,
              fit: widget.fit,
              errorBuilder: (_, _, _) => widget.fallback,
            ),
          );

    if (path != null) {
      // Idle gentle breathing/bobbing wrapper (identity transform when disabled).
      final idleListenable = _idleCtrl;
      if (idleListenable != null && widget.animate && widget.enableIdle) {
        content = AnimatedBuilder(
          animation: idleListenable,
          builder: (_, child) {
            final dy = _disableAnimations ? 0.0 : (_idleBob?.value ?? 0.0);
            final sc = _disableAnimations ? 1.0 : (_idleScale?.value ?? 1.0);
            final matrix = Matrix4.identity()
              ..translateByDouble(0.0, dy, 0.0, 1.0)
              ..scaleByDouble(sc, sc, 1.0, 1.0);
            return Transform(
              key: const Key('mascot_idle_transform'),
              alignment: Alignment.bottomCenter,
              transform: matrix,
              child: child,
            );
          },
          child: content,
        );
      } else {
        content = Transform(
          key: const Key('mascot_idle_transform'),
          alignment: Alignment.bottomCenter,
          transform: Matrix4.identity(),
          child: content,
        );
      }

      // Tap spring bounce wrapper.
      if (_tapCtrl != null && _tapScale != null && !_disableAnimations) {
        content = ScaleTransition(
          scale: _tapScale!,
          alignment: Alignment.bottomCenter,
          child: content,
        );
      }

      // Entrance spring animation.
      if (widget.animate &&
          !_disableAnimations &&
          _entranceCtrl != null &&
          _entranceScale != null &&
          _entranceSlide != null) {
        content = FadeTransition(
          opacity: _entranceCtrl!,
          child: SlideTransition(
            position: _entranceSlide!,
            child: ScaleTransition(scale: _entranceScale!, child: content),
          ),
        );
      }
    }

    if (widget.interactive) {
      final s = AppStrings.of(context);
      return Semantics(
        button: true,
        label: s.t('Маскот-компаньон', 'Mascot companion'),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _handleTap,
          child: content,
        ),
      );
    }

    return content;
  }
}
