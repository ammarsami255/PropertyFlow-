import 'package:flutter/material.dart';

/// Displays the bundled WhatsApp brand logo asset (converted from the source
/// AVIF to PNG so Flutter renders it natively across Android, Web, and Desktop).
class WhatsappLogoIcon extends StatelessWidget {
  static const String assetPath = 'assets/Logos/whatsapp_logo.png';

  final double size;
  final bool disabled;

  const WhatsappLogoIcon({
    super.key,
    this.size = 18,
    this.disabled = false,
  });

  static const ColorFilter _greyscaleFilter = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final image = ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: Image.asset(
        assetPath,
        width: size,
        height: size,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => Icon(
          Icons.chat_outlined,
          size: size,
          color: disabled ? Colors.grey.shade400 : Colors.green.shade700,
        ),
      ),
    );

    if (!disabled) return image;
    return Opacity(
      opacity: 0.45,
      child: ColorFiltered(
        colorFilter: _greyscaleFilter,
        child: image,
      ),
    );
  }
}
