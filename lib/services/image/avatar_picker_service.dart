import 'dart:typed_data';

import 'package:habitflow/core/errors/app_failure.dart';
import 'package:image_picker/image_picker.dart';

/// Selected avatar file payload decoupled from plugin types.
class PickedAvatarImage {
  const PickedAvatarImage({required this.bytes, required this.extension});

  final Uint8List bytes;
  final String extension;
}

/// Platform service abstraction for picking profile avatar images on Android,
/// iOS, and Windows Desktop.
abstract interface class AvatarPickerService {
  Future<PickedAvatarImage?> pickFromGallery();
}

class ImagePickerAvatarService implements AvatarPickerService {
  ImagePickerAvatarService({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<PickedAvatarImage?> pickFromGallery() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (file == null) {
        return null;
      }

      final bytes = await file.readAsBytes();
      final name = file.name.toLowerCase();
      final dotIndex = name.lastIndexOf('.');
      final extension = dotIndex != -1 && dotIndex < name.length - 1
          ? name.substring(dotIndex + 1)
          : 'jpg';

      return PickedAvatarImage(bytes: bytes, extension: extension);
    } catch (error) {
      throw StorageFailure(
        userMessage: 'Could not read the selected image file.',
        debugCode: 'AVATAR_PICK_FAILED',
        cause: error,
      );
    }
  }
}
