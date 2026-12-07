import 'package:flutter/material.dart';

import '../../../../model/analyst_models.dart';
import '../analyst_theme.dart';

/// Analyst portrait. Falls back to initials on a tinted disc whenever the
/// analyst has no `profile_image`, or the image fails to load.
class AnalystAvatar extends StatelessWidget {
  const AnalystAvatar({
    super.key,
    required this.name,
    this.imageUrl,
    this.size = 44,
  });

  AnalystAvatar.of(Analyst analyst, {super.key, this.size = 44})
    : name = analyst.name,
      imageUrl = analyst.profileImage;

  final String name;
  final String? imageUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = imageUrl;

    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: AnalystTheme.halo,
      ),
      clipBehavior: Clip.antiAlias,
      child: url == null
          ? _initials()
          : Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _initials(),
              loadingBuilder: (context, child, progress) =>
                  progress == null ? child : _initials(),
            ),
    );
  }

  Widget _initials() {
    return Center(
      child: Text(
        initialsOf(name),
        style: TextStyle(
          fontFamily: AnalystTheme.fontFamily,
          fontSize: size * 0.34,
          fontWeight: FontWeight.w600,
          color: AnalystTheme.purple,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  /// Up to two letters standing in for a missing portrait.
  static String initialsOf(String name) {
    final words = name.trim().split(RegExp(r'\s+'))
      ..removeWhere((word) => word.isEmpty);
    if (words.isEmpty) return '?';
    if (words.length == 1) {
      final single = words.first;
      return (single.length == 1 ? single : single.substring(0, 2))
          .toUpperCase();
    }
    return '${words.first[0]}${words[1][0]}'.toUpperCase();
  }
}

/// Larger avatar with the soft halo used on the analyst profile screen.
class AnalystProfileAvatar extends StatelessWidget {
  const AnalystProfileAvatar({super.key, required this.analyst});

  final Analyst analyst;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(9),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: AnalystTheme.halo,
      ),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: [
            BoxShadow(
              color: AnalystTheme.purple.withValues(alpha: 0.14),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: AnalystAvatar.of(analyst, size: 104),
      ),
    );
  }
}
