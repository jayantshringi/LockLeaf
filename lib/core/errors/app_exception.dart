/// Base sealed exception class for all LockLeaf operations.
///
/// Designed intentionally never to print or interpolate raw user secrets.
abstract class AppException implements Exception {
  final String message;
  final String? technicalDetails;

  const AppException(this.message, [this.technicalDetails]);

  @override
  String toString() =>
      technicalDetails == null ? message : '$message ($technicalDetails)';
}

/// Thrown when cryptographic derivation, encryption, or authentication MAC fails.
class CryptoException extends AppException {
  const CryptoException(super.message, [super.technicalDetails]);
}

/// Thrown when attempting to access vault resources while the vault is locked.
class VaultLockedException extends AppException {
  const VaultLockedException([
    super.message = 'Vault is locked. Master key required.',
  ]);
}

/// Thrown on invalid master password or failed biometric authentication.
class AuthenticationException extends AppException {
  const AuthenticationException(super.message, [super.technicalDetails]);
}

/// Thrown on SQLite storage or encrypted key-value storage access errors.
class StorageException extends AppException {
  const StorageException(super.message, [super.technicalDetails]);
}

/// Thrown when input fails security policy validations (e.g., password complexity).
class ValidationException extends AppException {
  const ValidationException(super.message);
}

/// Thrown on network failure during sync or remote transport operations.
class NetworkException extends AppException {
  const NetworkException(super.message, [super.technicalDetails]);
}

/// Thrown on synchronization errors, conflicts, or protocol mismatch.
class SyncException extends AppException {
  const SyncException(super.message, [super.technicalDetails]);
}

/// Thrown when an operation exceeds allowed rate limits or lockout policies.
class RateLimitException extends AppException {
  /// Remaining cooldown time before another attempt is permitted.
  final Duration remainingCooldown;

  const RateLimitException(
    String message, {
    this.remainingCooldown = Duration.zero,
    String? technicalDetails,
  }) : super(message, technicalDetails);

  /// Convenient getter for the remaining lockout cooldown in seconds.
  int get lockoutSeconds => remainingCooldown.inSeconds;
}
