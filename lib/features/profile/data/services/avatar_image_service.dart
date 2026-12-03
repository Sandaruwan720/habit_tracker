import 'dart:convert';
import 'dart:io' show Directory, File;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

class AvatarSelectionException implements Exception {
  AvatarSelectionException(this.message, {this.isPermissionError = false});

  final String message;
  final bool isPermissionError;

  @override
  String toString() => message;
}

class PersistedAvatarResult {
  const PersistedAvatarResult({
    this.localPath,
    required this.base64Bytes,
    required this.rawBytes,
  });

  final String? localPath;
  final String base64Bytes;
  final Uint8List rawBytes;
}

/// Handles picking, permission checks, validation, cropping/resizing, and persistent
/// app-managed local avatar storage across Mobile, Desktop, and Web.
class AvatarImageService {
  AvatarImageService({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;
  static const _uuid = Uuid();
  static const int maxInputBytes = 10 * 1024 * 1024; // 10 MB input cap
  static const int maxTargetDimension = 512;
  static const Set<String> allowedExtensions = {'png', 'jpg', 'jpeg', 'webp'};

  Future<Uint8List?> pickImageBytes({required ImageSource source}) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 90,
      );
      if (picked == null) return null; // Cancelled safely

      final ext = p.extension(picked.name).replaceFirst('.', '').toLowerCase();
      if (ext.isNotEmpty && !allowedExtensions.contains(ext)) {
        throw AvatarSelectionException(
          'Unsupported image format. Please choose a PNG, JPG, or WEBP file.',
        );
      }

      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) {
        throw AvatarSelectionException('The selected image file is empty.');
      }
      if (bytes.length > maxInputBytes) {
        throw AvatarSelectionException(
          'Image is too large (max 10 MB). Please choose a smaller photo.',
        );
      }
      if (!_hasSupportedImageSignature(bytes)) {
        throw AvatarSelectionException(
          'Invalid image file. Please select a valid PNG, JPG, or WEBP photo.',
        );
      }
      return bytes;
    } on AvatarSelectionException {
      rethrow;
    } on PlatformException catch (e) {
      final code = e.code.toLowerCase();
      if (code.contains('denied') ||
          code.contains('permission') ||
          code.contains('access')) {
        final target =
            source == ImageSource.camera ? 'camera' : 'photo library';
        throw AvatarSelectionException(
          'Permission to access your $target was denied. Enable it in device settings to continue.',
          isPermissionError: true,
        );
      }
      if (code.contains('camera') || code.contains('unavailable')) {
        throw AvatarSelectionException(
          'Camera is unavailable on this device. Please select an image from your gallery instead.',
        );
      }
      throw AvatarSelectionException(
        'Could not select image (${e.message ?? e.code}). Please try again.',
      );
    } catch (_) {
      throw AvatarSelectionException(
        'Could not load the selected image. Please try another photo.',
      );
    }
  }

  /// Crops and resizes raw image bytes to a square `targetSize x targetSize` PNG
  /// using [normalizedOffset] (`-1..1`) and [scale] (`>= 1`).
  Future<Uint8List> cropAndCompress({
    required Uint8List sourceBytes,
    double scale = 1.0,
    double normalizedOffsetX = 0.0,
    double normalizedOffsetY = 0.0,
    int targetSize = maxTargetDimension,
  }) async {
    final codec = await ui.instantiateImageCodec(sourceBytes);
    final frame = await codec.getNextFrame();
    final src = frame.image;
    final srcW = src.width.toDouble();
    final srcH = src.height.toDouble();

    final baseSquare = math.min(srcW, srcH);
    final effectiveCropSize = (baseSquare / scale.clamp(1.0, 4.0)).clamp(32.0, baseSquare);
    final maxPanX = (srcW - effectiveCropSize) / 2.0;
    final maxPanY = (srcH - effectiveCropSize) / 2.0;

    final left = ((srcW - effectiveCropSize) / 2.0 -
            normalizedOffsetX.clamp(-1.0, 1.0) * maxPanX)
        .clamp(0.0, srcW - effectiveCropSize);
    final top = ((srcH - effectiveCropSize) / 2.0 -
            normalizedOffsetY.clamp(-1.0, 1.0) * maxPanY)
        .clamp(0.0, srcH - effectiveCropSize);

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final paint = ui.Paint()..filterQuality = ui.FilterQuality.high;
    final srcRect = ui.Rect.fromLTWH(
      left,
      top,
      effectiveCropSize,
      effectiveCropSize,
    );
    final dstRect = ui.Rect.fromLTWH(
      0,
      0,
      targetSize.toDouble(),
      targetSize.toDouble(),
    );
    canvas.drawImageRect(src, srcRect, dstRect, paint);

    final picture = recorder.endRecording();
    final outputImage = await picture.toImage(targetSize, targetSize);
    final byteData =
        await outputImage.toByteData(format: ui.ImageByteFormat.png);
    src.dispose();
    outputImage.dispose();

    if (byteData == null) {
      throw AvatarSelectionException('Failed to process profile image.');
    }
    return byteData.buffer.asUint8List();
  }

  /// Stores compressed PNG bytes inside persistent app-managed storage
  /// (`<AppDocs>/avatars/<userId>/...` on native) plus base64 payload for offline/Web.
  Future<PersistedAvatarResult> persistAvatarBytes({
    required String userId,
    required Uint8List pngBytes,
    String? previousLocalPath,
  }) async {
    String? savedPath;
    if (!kIsWeb) {
      try {
        final docsDir = await getApplicationDocumentsDirectory();
        final avatarDir = Directory(p.join(docsDir.path, 'avatars', userId));
        if (!await avatarDir.exists()) {
          await avatarDir.create(recursive: true);
        }
        final filePath = p.join(avatarDir.path, 'avatar_${_uuid.v4()}.png');
        final file = File(filePath);
        await file.writeAsBytes(pngBytes, flush: true);
        savedPath = filePath;

        if (previousLocalPath != null &&
            previousLocalPath.isNotEmpty &&
            previousLocalPath != filePath) {
          final prevFile = File(previousLocalPath);
          if (await prevFile.exists()) {
            await prevFile.delete();
          }
        }
      } catch (_) {
        // Fallback to SQLite base64 persistence if directory is unavailable (e.g. unit tests)
      }
    }

    return PersistedAvatarResult(
      localPath: savedPath,
      base64Bytes: base64Encode(pngBytes),
      rawBytes: pngBytes,
    );
  }

  Future<void> deleteLocalAvatarFile(String? localPath) async {
    if (kIsWeb || localPath == null || localPath.isEmpty) return;
    try {
      final f = File(localPath);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }

  bool _hasSupportedImageSignature(Uint8List b) {
    if (b.length < 4) return false;
    // PNG: 89 50 4E 47
    if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) {
      return true;
    }
    // JPEG: FF D8 FF
    if (b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
      return true;
    }
    // WEBP: RIFF....WEBP
    if (b.length >= 12 &&
        b[0] == 0x52 &&
        b[1] == 0x49 &&
        b[2] == 0x46 &&
        b[3] == 0x46 &&
        b[8] == 0x57 &&
        b[9] == 0x45 &&
        b[10] == 0x42 &&
        b[11] == 0x50) {
      return true;
    }
    return false;
  }
}
