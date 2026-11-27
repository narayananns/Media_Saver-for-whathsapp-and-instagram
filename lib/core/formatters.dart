import 'package:intl/intl.dart';

/// Human readable file size, e.g. `1.4 MB`.
String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = value >= 100 ? 0 : 1;
  return '${value.toStringAsFixed(digits)} ${units[unit]}';
}

final DateFormat _dateFormat = DateFormat('d MMM, h:mm a');

String formatDate(DateTime date) => _dateFormat.format(date);

final DateFormat _timeFormat = DateFormat('h:mm a');
final DateFormat _shortDateFormat = DateFormat('d MMM yyyy');

/// Clock time only, e.g. `6:50 PM`.
String formatTime(DateTime date) => _timeFormat.format(date);

/// Date only, e.g. `28 Sep 2026`.
String formatShortDate(DateTime date) => _shortDateFormat.format(date);

/// Short "time ago" label, e.g. `Just now`, `5 min ago`, `3 h ago`,
/// `Yesterday, 9:15 PM`, then the full date.
String formatRelative(DateTime date, {DateTime? now}) {
  final reference = now ?? DateTime.now();
  final diff = reference.difference(date);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  final today = DateTime(reference.year, reference.month, reference.day);
  if (!date.isBefore(today)) return '${diff.inHours} h ago';
  if (!date.isBefore(today.subtract(const Duration(days: 1)))) {
    return 'Yesterday, ${_timeFormat.format(date)}';
  }
  return formatDate(date);
}

String formatDuration(Duration d) {
  final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return d.inHours > 0 ? '${d.inHours}:$minutes:$seconds' : '$minutes:$seconds';
}
