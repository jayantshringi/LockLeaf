import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:lockleaf/core/constants/security_constants.dart';
import 'package:lockleaf/core/crypto/kdf_params.dart';
import 'package:lockleaf/core/crypto/managed_secret_key.dart';
import 'package:lockleaf/core/crypto/secure_memory.dart';
import 'package:lockleaf/core/errors/app_exception.dart';

/// Derives cryptographic master keys and domain-separated subkeys.
class Argon2idKdfService {
  static const int _minimumSaltBytes = 16;

  final void Function(String message)? _perfLogger;
  final bool _isReleaseMode;

  /// Creates an [Argon2idKdfService].
  ///
  /// In non-release builds (`!kReleaseMode`), logs Argon2id derivation latency
  /// and non-secret [KdfParams] via [perfLogger] (defaults to `debugPrint`).
  Argon2idKdfService({
    void Function(String message)? perfLogger,
    bool isReleaseMode = kReleaseMode,
  })  : _perfLogger = perfLogger,
        _isReleaseMode = isReleaseMode;

  /// Formats a non-secret timing log line for debug/profile benchmarking.
  static String formatTimingLog({
    required int elapsedMs,
    required KdfParams params,
    required bool usedIsolate,
  }) {
    return '[LockLeaf][Perf] Argon2id KDF: ${elapsedMs}ms '
        '(memoryKiB=${params.memoryKiB}, iterations=${params.iterations}, '
        'parallelism=${params.parallelism}, isolate=$usedIsolate)';
  }

  /// Derives a [ManagedSecretKey] from a UTF-8 [masterPassword] and [salt].
  ///
  /// Temporary UTF-8 password bytes are wiped immediately after derivation.
  Future<ManagedSecretKey> deriveMasterKey({
    required String masterPassword,
    required List<int> salt,
    KdfParams params = const KdfParams.standard(),
  }) async {
    if (masterPassword.isEmpty) {
      throw const CryptoException('Master password cannot be empty.');
    }
    final passwordBytes = Uint8List.fromList(utf8.encode(masterPassword));
    try {
      return await deriveKeyFromBytes(
        secretBytes: passwordBytes,
        salt: salt,
        params: params,
      );
    } finally {
      SecureMemory.wipeBytes(passwordBytes);
    }
  }

  /// Derives a [ManagedSecretKey] from raw [secretBytes] and [salt].
  ///
  /// Production-strength parameters (`memoryKiB >= 1024`) execute in a
  /// background [Isolate.run] to keep the UI responsive. Lightweight test-fast
  /// parameters run inline so `FakeAsync` widget tests do not deadlock.
  Future<ManagedSecretKey> deriveKeyFromBytes({
    required List<int> secretBytes,
    required List<int> salt,
    KdfParams params = const KdfParams.standard(),
    bool? useIsolate,
  }) async {
    if (secretBytes.isEmpty) {
      throw const CryptoException('Input secret bytes cannot be empty.');
    }
    if (salt.length < _minimumSaltBytes) {
      throw const CryptoException('KDF salt must be at least 16 bytes.');
    }

    final inputBuffer = Uint8List.fromList(secretBytes);
    final saltCopy = Uint8List.fromList(salt);
    final runInIsolate = useIsolate ?? params.memoryKiB >= 1024;
    final stopwatch = (!kReleaseMode && !_isReleaseMode)
        ? (Stopwatch()..start())
        : null;

    try {
      final derivedBytes = runInIsolate
          ? await Isolate.run(
              () => _deriveRawArgon2idBytes(
                secretBytes: inputBuffer,
                salt: saltCopy,
                params: params,
              ),
            )
          : await _deriveRawArgon2idBytes(
              secretBytes: inputBuffer,
              salt: saltCopy,
              params: params,
            );

      if (!kReleaseMode && !_isReleaseMode && stopwatch != null) {
        stopwatch.stop();
        final logger = _perfLogger ?? debugPrint;
        logger(
          formatTimingLog(
            elapsedMs: stopwatch.elapsedMilliseconds,
            params: params,
            usedIsolate: runInIsolate,
          ),
        );
      }

      try {
        return ManagedSecretKey.fromBytes(derivedBytes);
      } finally {
        SecureMemory.wipeBytes(derivedBytes);
      }
    } on CryptoException {
      rethrow;
    } catch (error) {
      throw CryptoException(
        'Argon2id key derivation failed.',
        error.runtimeType.toString(),
      );
    } finally {
      SecureMemory.wipeBytes(inputBuffer);
    }
  }

  static Future<Uint8List> _deriveRawArgon2idBytes({
    required Uint8List secretBytes,
    required Uint8List salt,
    required KdfParams params,
  }) async {
    final isolateInput = Uint8List.fromList(secretBytes);
    final inputKey = SecretKeyData(
      isolateInput,
      overwriteWhenDestroyed: true,
    );
    try {
      final algorithm = Argon2id(
        parallelism: params.parallelism,
        memory: params.memoryKiB,
        iterations: params.iterations,
        hashLength: params.hashLength,
      );
      final derivedKey = await algorithm.deriveKey(
        secretKey: inputKey,
        nonce: salt,
      );
      try {
        return Uint8List.fromList(await derivedKey.extractBytes());
      } finally {
        if (derivedKey is SecretKeyData) {
          derivedKey.destroy();
        }
      }
    } finally {
      SecureMemory.wipeBytes(isolateInput);
      inputKey.destroy();
    }
  }

  /// Derives a domain-separated subkey from [masterKey] via HKDF-SHA256.
  ///
  /// [context] binds the subkey to a single purpose (e.g., vault encryption
  /// vs backup wrapping) so compromising one domain never exposes another.
  Future<ManagedSecretKey> deriveSubkey({
    required ManagedSecretKey masterKey,
    required String context,
    List<int> salt = const <int>[],
    int outputLength = SecurityConstants.derivedKeyLengthBytes,
  }) async {
    if (masterKey.isDestroyed) {
      throw const CryptoException('Cannot derive subkey from destroyed key.');
    }
    if (context.isEmpty) {
      throw const CryptoException('HKDF context label cannot be empty.');
    }
    if (outputLength < 16 || outputLength > 64) {
      throw const CryptoException(
        'Subkey length must be between 16 and 64 bytes.',
      );
    }

    try {
      final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: outputLength);
      final derivedKey = await hkdf.deriveKey(
        secretKey: masterKey.secretKey,
        nonce: salt,
        info: utf8.encode(context),
      );
      return await _wrapAndWipeDerivedKey(derivedKey);
    } on CryptoException {
      rethrow;
    } catch (error) {
      throw CryptoException(
        'HKDF subkey derivation failed.',
        error.runtimeType.toString(),
      );
    }
  }

  Future<ManagedSecretKey> _wrapAndWipeDerivedKey(SecretKey derivedKey) async {
    final extracted = Uint8List.fromList(await derivedKey.extractBytes());
    try {
      if (derivedKey is SecretKeyData) {
        derivedKey.destroy();
      }
      return ManagedSecretKey.fromBytes(extracted);
    } finally {
      SecureMemory.wipeBytes(extracted);
    }
  }
}
