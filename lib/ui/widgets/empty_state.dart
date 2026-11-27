import 'package:flutter/material.dart';

/// Centered icon + message used for empty lists, errors and permission
/// prompts.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    this.icon,
    this.leading,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  /// Generic icon in a tinted circle; ignored when [leading] is given.
  final IconData? icon;

  /// Custom visual such as a brand logo.
  final Widget? leading;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              leading ??
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: theme.colorScheme.secondaryContainer,
                    child: Icon(icon ?? Icons.info_outline,
                        size: 30, color: theme.colorScheme.onSecondaryContainer),
                  ),
              const SizedBox(height: 16),
              Text(title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Text(message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 20),
                FilledButton.tonal(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
