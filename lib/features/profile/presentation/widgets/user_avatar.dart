import 'dart:convert';
import 'dart:io' show File;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../theme/app_colors.dart';
import '../../domain/entities/user_profile_entity.dart';

/// Displays the user's circular profile picture (local bytes, local file, or initials fallback).
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.profile,
    this.fallbackName = 'User',
    this.size = 56,
    this.showEditBadge = false,
    this.onTap,
  });

  final UserProfileEntity? profile;
  final String fallbackName;
  final double size;
  final bool showEditBadge;
  final VoidCallback? onTap;

  ImageProvider? _resolveImageProvider() {
    final b64 = profile?.localAvatarBytesBase64;
    if (b64 != null && b64.isNotEmpty) {
      try {
        return MemoryImage(base64Decode(b64));
      } catch (_) {}
    }
    final localPath = profile?.localAvatarPath;
    if (!kIsWeb && localPath != null && localPath.isNotEmpty) {
      final f = File(localPath);
      if (f.existsSync()) {
        return FileImage(f);
      }
    }
    return null;
  }

  String _resolveInitials() {
    if (profile != null) return profile!.initials;
    final trimmed = fallbackName.trim();
    if (trimmed.isEmpty) return 'U';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final imgProvider = _resolveImageProvider();
    final initials = _resolveInitials();

    final avatar = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c.accent.withValues(alpha: 0.16),
        border: Border.all(
          color: imgProvider != null ? c.border : c.accent.withValues(alpha: 0.35),
          width: 1.5,
        ),
        image: imgProvider != null
            ? DecorationImage(image: imgProvider, fit: BoxFit.cover)
            : null,
      ),
      child: imgProvider == null
          ? Center(
              child: Text(
                initials,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: size * 0.36,
                  fontWeight: FontWeight.w700,
                  color: c.accent,
                ),
              ),
            )
          : null,
    );

    final widget = showEditBadge
        ? Stack(
            clipBehavior: Clip.none,
            children: [
              avatar,
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: size * 0.34,
                  height: size * 0.34,
                  decoration: BoxDecoration(
                    color: c.accent,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.surface, width: 2),
                  ),
                  child: Icon(
                    Icons.camera_alt_rounded,
                    size: size * 0.18,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          )
        : avatar;

    if (onTap == null) return widget;
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: widget,
    );
  }
}
