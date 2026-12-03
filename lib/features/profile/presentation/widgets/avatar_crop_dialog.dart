import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../theme/app_colors.dart';
import '../../data/services/avatar_image_service.dart';

/// Interactive circular crop & zoom dialog producing compressed square PNG bytes.
class AvatarCropDialog extends StatefulWidget {
  const AvatarCropDialog({
    super.key,
    required this.sourceBytes,
    required this.imageService,
  });

  final Uint8List sourceBytes;
  final AvatarImageService imageService;

  static Future<Uint8List?> show(
    BuildContext context, {
    required Uint8List sourceBytes,
    required AvatarImageService imageService,
  }) {
    return showDialog<Uint8List>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AvatarCropDialog(
        sourceBytes: sourceBytes,
        imageService: imageService,
      ),
    );
  }

  @override
  State<AvatarCropDialog> createState() => _AvatarCropDialogState();
}

class _AvatarCropDialogState extends State<AvatarCropDialog> {
  double _zoom = 1.0;
  double _offsetX = 0.0;
  double _offsetY = 0.0;
  bool _processing = false;

  Future<void> _confirmCrop() async {
    setState(() => _processing = true);
    try {
      final cropped = await widget.imageService.cropAndCompress(
        sourceBytes: widget.sourceBytes,
        scale: _zoom,
        normalizedOffsetX: _offsetX,
        normalizedOffsetY: _offsetY,
      );
      if (mounted) Navigator.of(context).pop(cropped);
    } catch (e) {
      if (!mounted) return;
      setState(() => _processing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          backgroundColor: context.appColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;

    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: c.border),
      ),
      title: Text(
        'Adjust Profile Photo',
        style: GoogleFonts.plusJakartaSans(
          color: c.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipOval(
              child: GestureDetector(
                onPanUpdate: (details) {
                  setState(() {
                    _offsetX = (_offsetX + details.delta.dx / 110).clamp(-1.0, 1.0);
                    _offsetY = (_offsetY + details.delta.dy / 110).clamp(-1.0, 1.0);
                  });
                },
                child: Container(
                  width: 220,
                  height: 220,
                  decoration: BoxDecoration(
                    color: c.subtleFill,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.accent, width: 2),
                  ),
                  child: ClipOval(
                    child: Transform.translate(
                      offset: Offset(_offsetX * 55, _offsetY * 55),
                      child: Transform.scale(
                        scale: _zoom,
                        child: Image.memory(
                          widget.sourceBytes,
                          fit: BoxFit.cover,
                          width: 220,
                          height: 220,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.zoom_out_rounded, size: 18, color: c.textSecondary),
                Expanded(
                  child: Slider(
                    value: _zoom,
                    min: 1.0,
                    max: 3.0,
                    activeColor: c.accent,
                    onChanged: _processing
                        ? null
                        : (v) => setState(() => _zoom = v),
                  ),
                ),
                Icon(Icons.zoom_in_rounded, size: 18, color: c.textSecondary),
              ],
            ),
            Text(
              'Drag to reposition • Slide to zoom',
              style: GoogleFonts.plusJakartaSans(
                color: c.textSecondary,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _processing ? null : () => Navigator.of(context).pop(),
          child: Text(
            'Cancel',
            style: GoogleFonts.plusJakartaSans(color: c.textSecondary),
          ),
        ),
        ElevatedButton(
          onPressed: _processing ? null : _confirmCrop,
          style: ElevatedButton.styleFrom(
            backgroundColor: c.accent,
            foregroundColor: Colors.white,
            minimumSize: const Size(88, 44),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: _processing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(
                  'Use Photo',
                  style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
                ),
        ),
      ],
    );
  }
}
