# Design Note: Hardware-Bound Android Keystore Biometric Key

## Current Behavior (`v0.1.0-beta.1` / `beta.2`)

Currently, [`BiometricVaultManager`](../../lib/features/security/domain/biometric_vault_manager.dart) wraps the vault DEK under a random 256-bit key stored in `flutter_secure_storage` (`EncryptedSharedPreferences` on Android), and gates decryption behind a `local_auth` UI prompt.

While `EncryptedSharedPreferences` encrypts its preferences file using an Android Keystore master key, that Keystore master key is **not** bound to per-use biometric user authentication (`setUserAuthenticationRequired(true)`). Consequently:
- Biometric authentication is enforced in Dart/UI flow (`local_auth` returns `true`, then Dart reads the stored wrapping key).
- On a rooted device or with runtime hooking (e.g., Frida), an attacker could read the wrapping key directly or bypass the `local_auth` boolean check.

---

## Target Architecture (Native Keystore + `BiometricPrompt` `CryptoObject`)

To achieve hardware-bound biometric unlocking on Android (API 24+):

1. **Generate an Android Keystore AES-256-GCM SecretKey via Kotlin (`MainActivity` or dedicated `BiometricKeystorePlugin`):**
   - Use `KeyGenParameterSpec.Builder(alias, PURPOSE_ENCRYPT | PURPOSE_DECRYPT)` with:
     - `BLOCK_MODE_GCM`, `ENCRYPTION_PADDING_NONE`, `setKeySize(256)`
     - `setUserAuthenticationRequired(true)`
     - API 30+: `setUserAuthenticationParameters(0, AUTH_BIOMETRIC_STRONG)` (`timeout = 0` enforces authentication on every cryptographic operation)
     - API 24–29: `setUserAuthenticationValidityDurationSeconds(-1)` (or prompt on every use)
     - `setInvalidatedByBiometricEnrollment(true)` (recommended; invalidates key if new fingerprints are enrolled)
     - `setIsStrongBoxBacked(true)` where `PackageManager.FEATURE_STRONGBOX_KEYSTORE` is available, falling back cleanly to TEE-backed Keystore on `StrongBoxUnavailableException`.

2. **Use `androidx.biometric.BiometricPrompt` with `CryptoObject`:**
   - **Enrollment (vault must be unlocked with master password):**
     1. Obtain the active 32-byte vault DEK in memory.
     2. Initialize a Keystore `Cipher` in `ENCRYPT_MODE` and pass `BiometricPrompt.CryptoObject(cipher)` to `BiometricPrompt.authenticate(...)` (`BIOMETRIC_STRONG`).
     3. Inside `onAuthenticationSucceeded(result)`, encrypt the DEK using `result.cryptoObject.cipher` and persist `(iv, ciphertext)` in app-private storage.
   - **Unlock:**
     1. Read `(iv, ciphertext)` and initialize the Keystore `Cipher` in `DECRYPT_MODE` with `GCMParameterSpec(128, iv)`.
     2. Pass `BiometricPrompt.CryptoObject(cipher)` to `BiometricPrompt.authenticate(...)`.
     3. Only after the OS TEE/StrongBox releases the authenticated `Cipher` inside `onAuthenticationSucceeded`, decrypt the DEK and return it over the platform channel (`wipe` intermediate native `ByteArray` immediately after sending).

3. **Keep `flutter_secure_storage` Untouched for Non-Biometric Preferences (or Remove Dependency):**
   - `flutter_secure_storage` v9 does not expose `CryptoObject` biometric binding; replacing the wrapping mechanism requires a custom Kotlin `MethodChannel` (~150–250 LOC) with `androidx.biometric:biometric`.

---

## Migration Risks for Existing Users (`beta.1` / `beta.2` → Future Release)

1. **`KeyPermanentlyInvalidatedException` When Device Biometrics Change:**
   - With `setInvalidatedByBiometricEnrollment(true)`, adding or removing a fingerprint/face on Android permanently invalidates the Keystore key.
   - *Mitigation:* Catch `KeyPermanentlyInvalidatedException` / `AEADBadTagException`, delete stale biometric blobs, show a clear message ("Device biometrics changed — unlock with your master password and re-enable biometrics"), and never lock the user out of their vault (master password + Argon2id remains the primary key source).
2. **Upgrading Existing Enrolled Users (`lockleaf_bio_kek_v1`):**
   - Existing `beta.1` / `beta.2` users have `lockleaf_bio_kek_v1` and `lockleaf_bio_wrapped_dek_v1` in `EncryptedSharedPreferences`.
   - *Safe upgrade strategy:* On app update, **do not silently migrate** without a biometric prompt (since `CryptoObject` requires interactive user auth). Either:
     - Cleanly clear the legacy `flutter_secure_storage` biometric keys once and prompt the user on next master-password unlock to re-enroll hardware-bound biometrics, **or**
     - Support reading legacy keys once to unlock, immediately require re-enrollment, and delete legacy keys. (Clearing legacy biometric enrollment and requiring one-time re-enrollment after master password unlock is cleaner and avoids leaving weaker key material on disk.)
3. **Weak/Class 2 Biometric Hardware (Face Unlock on Budget Devices):**
   - Some Android devices only have Class 2 (`BIOMETRIC_WEAK`) sensors (e.g., 2D camera face unlock), which Android refuses to bind to `CryptoObject` (`BIOMETRIC_STRONG` required).
   - *Mitigation:* Probe `BiometricManager.from(context).canAuthenticate(BIOMETRIC_STRONG)`. If unsupported, report honestly that hardware-bound biometric unlock is unavailable on that device rather than silently falling back to a UI-only gate.
4. **OEM Keystore Bugs on Android 7–9 (API 24–28):**
   - Some older OEMs have buggy Keystore `UserNotAuthenticatedException` behavior even with `CryptoObject`. Physical testing across API 24–36 devices is required before shipping.
