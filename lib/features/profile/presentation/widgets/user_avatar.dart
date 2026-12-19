import 'package:habitflow/core/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

/// Displays the signed-in user's private signed avatar image with graceful
/// fallback to branded initials when offline or unset.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.initials,
    this.imageUrl,
    this.radius = 20,
    this.semanticLabel,
  });

  final String initials;
  final String? imageUrl;
  final double radius;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    final diameter = radius * 2;
    final url = imageUrl;

    Widget avatarContent;
    if (url != null && url.isNotEmpty) {
      avatarContent = ClipOval(
        child: Image.network(
          url,
          width: diameter,
          height: diameter,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _InitialsCircle(
            initials: initials,
            diameter: diameter,
            radius: radius,
          ),
        ),
      );
    } else {
      avatarContent = _InitialsCircle(
        initials: initials,
        diameter: diameter,
        radius: radius,
      );
    }

    return Semantics(
      label: semanticLabel ?? 'User avatar',
      child: Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: colors.borderSubtle),
        ),
        child: avatarContent,
      ),
    );
  }
}

class _InitialsCircle extends StatelessWidget {
  const _InitialsCircle({
    required this.initials,
    required this.diameter,
    required this.radius,
  });

  final String initials;
  final double diameter;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = context.flowColors;
    return Container(
      width: diameter,
      height: diameter,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.brandAccentSoft,
        shape: BoxShape.circle,
      ),
      child: Text(
        initials,
        style: context.textTheme.labelLarge?.copyWith(
          color: colors.brandAccent,
          fontSize: (radius * 0.72).clamp(11, 28),
        ),
      ),
    );
  }
}
