import 'package:material_ui/material_ui.dart';

import '../../../domain/account/profile_service.dart';

/// The profile photo in a circle, or the first letter of [fallback].
class Avatar extends StatelessWidget {
  const Avatar({
    required this.url,
    required this.fallback,
    this.radius = 20,
    super.key,
  });

  final String? url;
  final String fallback;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final letter = fallback.trim().isEmpty
        ? '?'
        : fallback.trim().characters.first.toUpperCase();
    return CircleAvatar(
      radius: radius,
      foregroundImage: _imageOf(url),
      // Shows while the photo loads, or when it fails.
      child: Text(letter),
    );
  }
}

ImageProvider? _imageOf(String? url) {
  if (url == null) {
    return null;
  }
  final bytes = dataUrlBytes(url);
  return bytes != null ? MemoryImage(bytes) : NetworkImage(url);
}
