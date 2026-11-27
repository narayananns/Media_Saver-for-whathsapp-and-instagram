/// Base type for every error the app surfaces to the user.
///
/// [message] is always safe to show directly in the UI.
sealed class AppException implements Exception {
  const AppException(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// The link the user entered is not a supported Instagram URL.
final class InvalidUrlException extends AppException {
  const InvalidUrlException(super.message);
}

/// The post exists but no downloadable video could be found
/// (private account, removed post, photo-only post, ...).
final class MediaNotFoundException extends AppException {
  const MediaNotFoundException(super.message);
}

/// No connection, timeout, or an unexpected HTTP failure.
final class NetworkException extends AppException {
  const NetworkException(super.message);
}

/// The user refused a permission the feature depends on.
final class PermissionDeniedException extends AppException {
  const PermissionDeniedException(super.message);
}

/// Reading or writing files on the device failed.
final class StorageException extends AppException {
  const StorageException(super.message);
}
