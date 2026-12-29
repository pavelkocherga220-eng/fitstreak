import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../services/avatar_processor.dart';
import '../services/error_reporter.dart';
import '../theme/app_theme.dart';

/// Computes the 1:1 square crop region in source image pixel coordinates for
/// an image rendered with `BoxFit.cover` inside a square [viewportSize] and
/// transformed by [matrix] (from `InteractiveViewer`'s `TransformationController`).
Rect computeSquareCropRect({
  required Size imageSize,
  required Size viewportSize,
  required Matrix4 matrix,
}) {
  final imgW = math.max(imageSize.width, 1.0);
  final imgH = math.max(imageSize.height, 1.0);
  final vpW = math.max(viewportSize.width, 1.0);
  final vpH = math.max(viewportSize.height, 1.0);

  final baseScale = math.max(vpW / imgW, vpH / imgH);
  final dispW = imgW * baseScale;
  final dispH = imgH * baseScale;
  final offsetX = (vpW - dispW) / 2.0;
  final offsetY = (vpH - dispH) / 2.0;

  final inverse = Matrix4.tryInvert(matrix) ?? Matrix4.identity();
  final topLeftChild = MatrixUtils.transformPoint(inverse, Offset.zero);
  final bottomRightChild = MatrixUtils.transformPoint(inverse, Offset(vpW, vpH));

  var left = (topLeftChild.dx - offsetX) / baseScale;
  var top = (topLeftChild.dy - offsetY) / baseScale;
  var right = (bottomRightChild.dx - offsetX) / baseScale;
  var bottom = (bottomRightChild.dy - offsetY) / baseScale;

  var side = math.min(right - left, bottom - top);
  final maxSide = math.min(imgW, imgH);
  side = side.clamp(1.0, maxSide);

  final cx = (left + right) / 2.0;
  final cy = (top + bottom) / 2.0;
  left = (cx - side / 2.0).clamp(0.0, imgW - side);
  top = (cy - side / 2.0).clamp(0.0, imgH - side);

  return Rect.fromLTWH(left, top, side, side);
}

/// Pure Flutter 1:1 square avatar cropper screen (replaces native `UCropActivity`).
/// Draws the cropped region onto a fresh `128×128` canvas and returns raw PNG bytes,
/// which inherently strips EXIF/GPS metadata prior to WebP/JPEG compression.
class AvatarCropScreen extends StatefulWidget {
  final Uint8List sourceBytes;

  const AvatarCropScreen({
    super.key,
    required this.sourceBytes,
  });

  @override
  State<AvatarCropScreen> createState() => _AvatarCropScreenState();
}

class _AvatarCropScreenState extends State<AvatarCropScreen> {
  final TransformationController _controller = TransformationController();
  ui.Image? _decodedImage;
  bool _cropping = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_decode());
  }

  @override
  void dispose() {
    _controller.dispose();
    _decodedImage?.dispose();
    super.dispose();
  }

  Future<void> _decode() async {
    try {
      final completer = Completer<ui.Image>();
      ui.decodeImageFromList(widget.sourceBytes, completer.complete);
      final img = await completer.future;
      if (!mounted) {
        img.dispose();
        return;
      }
      setState(() => _decodedImage = img);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AvatarCropScreen._decode');
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  Future<void> _confirmCrop(Size viewportSize) async {
    final image = _decodedImage;
    if (image == null || _cropping) return;
    setState(() => _cropping = true);
    try {
      final srcRect = computeSquareCropRect(
        imageSize: Size(image.width.toDouble(), image.height.toDouble()),
        viewportSize: viewportSize,
        matrix: _controller.value,
      );
      final outSize = kAvatarTargetSize.toDouble();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, outSize, outSize),
      );
      final paint = Paint()..filterQuality = FilterQuality.high;
      canvas.drawImageRect(
        image,
        srcRect,
        Rect.fromLTWH(0, 0, outSize, outSize),
        paint,
      );
      final picture = recorder.endRecording();
      final cropped = await picture.toImage(
        kAvatarTargetSize,
        kAvatarTargetSize,
      );
      picture.dispose();
      final byteData = await cropped.toByteData(format: ui.ImageByteFormat.png);
      cropped.dispose();

      if (!mounted) return;
      if (byteData == null) {
        setState(() => _cropping = false);
        return;
      }
      Navigator.of(context).pop(byteData.buffer.asUint8List());
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'AvatarCropScreen._confirmCrop');
      if (!mounted) return;
      setState(() => _cropping = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppStrings.of(context).t(
              'Не удалось обрезать фото',
              'Failed to crop photo',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = context.appColors;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(s.t('Обрезка 1:1', 'Crop 1:1')),
        leading: Semantics(
          button: true,
          label: s.t('Отмена', 'Cancel'),
          child: IconButton(
            tooltip: s.t('Отмена', 'Cancel'),
            icon: const Icon(Icons.close_rounded),
            onPressed: _cropping ? null : () => Navigator.of(context).pop(),
          ),
        ),
      ),
      body: SafeArea(
        child: _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    s.t(
                      'Не удалось открыть изображение',
                      'Could not open image',
                    ),
                    style: const TextStyle(color: Colors.white70, fontSize: 15),
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : _decodedImage == null
                ? const Center(child: CircularProgressIndicator())
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final viewportSide = math
                          .min(constraints.maxWidth - 32, constraints.maxHeight - 140)
                          .clamp(200.0, 420.0);
                      final viewportSize = Size(viewportSide, viewportSide);

                      return Column(
                        children: [
                          const Spacer(),
                          Center(
                            child: SizedBox(
                              width: viewportSide,
                              height: viewportSide,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    InteractiveViewer(
                                      transformationController: _controller,
                                      minScale: 1.0,
                                      maxScale: 4.0,
                                      boundaryMargin: EdgeInsets.zero,
                                      child: Image.memory(
                                        widget.sourceBytes,
                                        width: viewportSide,
                                        height: viewportSide,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                    IgnorePointer(
                                      child: CustomPaint(
                                        painter: _CircleCropOverlayPainter(),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            s.t(
                              'Масштабируйте и двигайте фото внутри круга',
                              'Pinch and drag the photo inside the circle',
                            ),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const Spacer(),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                            child: Row(
                              children: [
                                Expanded(
                                  child: SizedBox(
                                    height: 48,
                                    child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.white,
                                        side: const BorderSide(color: Colors.white24),
                                      ),
                                      onPressed: _cropping
                                          ? null
                                          : () => Navigator.of(context).pop(),
                                      child: Text(s.t('Отмена', 'Cancel')),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: SizedBox(
                                    height: 48,
                                    child: ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: c.primary,
                                        foregroundColor: Colors.white,
                                      ),
                                      onPressed: _cropping
                                          ? null
                                          : () => _confirmCrop(viewportSize),
                                      child: _cropping
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : Text(s.t('Готово', 'Done')),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
      ),
    );
  }
}

class _CircleCropOverlayPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final fullRect = Offset.zero & size;
    final circlePath = Path()
      ..addOval(
        Rect.fromCircle(
          center: size.center(Offset.zero),
          radius: size.shortestSide / 2 - 2,
        ),
      );
    final maskPath = Path.combine(
      PathOperation.difference,
      Path()..addRect(fullRect),
      circlePath,
    );
    canvas.drawPath(
      maskPath,
      Paint()..color = Colors.black.withValues(alpha: 0.55),
    );
    canvas.drawPath(
      circlePath,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
