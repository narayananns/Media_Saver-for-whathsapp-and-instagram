import 'package:flutter/material.dart';

import '../../models/media.dart';
import '../theme.dart';
import '../widgets/brand_logo.dart';

/// First-run explanation shown before Android's permission screen, so the
/// user knows why access is needed and what to switch on.
class StatusAccessGuide extends StatelessWidget {
  const StatusAccessGuide({
    super.key,
    required this.permanentlyDenied,
    required this.onAllow,
    required this.onOpenSettings,
  });

  final bool permanentlyDenied;
  final VoidCallback onAllow;
  final VoidCallback onOpenSettings;

  static const Key actionKey = Key('status-access-action');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final steps = permanentlyDenied
        ? const [
            'Tap “Open settings” below.',
            'Open Permissions and allow “Files” or “All files access” for Media Saver.',
            'Come back here. Your statuses will appear automatically.',
          ]
        : const [
            'Tap “Allow access” below.',
            'Turn on “Allow access to manage all files” for Media Saver.',
            'Come back here. Your statuses will appear automatically.',
          ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(
                child: BrandLogo(MediaSource.whatsapp, size: 64, style: BrandLogoStyle.badge),
              ),
              const SizedBox(height: 16),
              Text('Save WhatsApp statuses',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text(
                permanentlyDenied
                    ? 'Access is turned off. Enable it in Settings to see the statuses you watch.'
                    : 'Media Saver shows the photos and videos you watch in WhatsApp '
                        'statuses, so you can keep them.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      for (var i = 0; i < steps.length; i++) ...[
                        if (i > 0) const SizedBox(height: 12),
                        _Step(number: i + 1, text: steps[i]),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.lock_outline_rounded, size: 18, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Private by design: Media Saver only reads WhatsApp’s status '
                      'folder on this phone. Nothing is uploaded.',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                key: actionKey,
                style: AppTheme.primaryButtonStyle,
                onPressed: permanentlyDenied ? onOpenSettings : onAllow,
                icon: Icon(permanentlyDenied ? Icons.settings_rounded : Icons.folder_open_rounded),
                label: Text(permanentlyDenied ? 'Open settings' : 'Allow access'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 13,
          backgroundColor: theme.colorScheme.primaryContainer,
          child: Text('$number',
              style: theme.textTheme.labelLarge
                  ?.copyWith(color: theme.colorScheme.onPrimaryContainer)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(text, style: theme.textTheme.bodyMedium),
          ),
        ),
      ],
    );
  }
}
