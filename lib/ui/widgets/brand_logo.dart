import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../models/media.dart';
import '../theme.dart';

enum BrandLogoStyle {
  /// The brand glyph in brand colors (tab bar, inline labels).
  glyph,

  /// White glyph on the brand background: Instagram's gradient rounded
  /// square or WhatsApp's green circle (headers, empty states, tiles).
  badge,
}

/// The Instagram or WhatsApp logo for a [MediaSource].
class BrandLogo extends StatelessWidget {
  const BrandLogo(
    this.source, {
    super.key,
    this.size = 24,
    this.style = BrandLogoStyle.glyph,
  });

  final MediaSource source;
  final double size;
  final BrandLogoStyle style;

  FaIconData get _icon => switch (source) {
        MediaSource.instagram => FontAwesomeIcons.instagram,
        MediaSource.whatsapp => FontAwesomeIcons.whatsapp,
      };

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${source.label} logo',
      image: true,
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: size,
          child: switch (style) {
            BrandLogoStyle.glyph => _glyph(),
            BrandLogoStyle.badge => _badge(),
          },
        ),
      ),
    );
  }

  Widget _glyph() {
    final icon = Center(child: FaIcon(_icon, size: size, color: Colors.white));
    return switch (source) {
      MediaSource.instagram => ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => AppTheme.instagramGradient.createShader(bounds),
          child: icon,
        ),
      MediaSource.whatsapp =>
        Center(child: FaIcon(_icon, size: size, color: AppTheme.whatsappGreen)),
    };
  }

  Widget _badge() {
    final glyph = Center(
      child: FaIcon(_icon, size: size * 0.6, color: Colors.white),
    );
    return DecoratedBox(
      decoration: switch (source) {
        MediaSource.instagram => BoxDecoration(
            gradient: AppTheme.instagramGradient,
            borderRadius: BorderRadius.circular(size * 0.28),
          ),
        MediaSource.whatsapp => const BoxDecoration(
            color: AppTheme.whatsappGreen,
            shape: BoxShape.circle,
          ),
      },
      child: glyph,
    );
  }
}
