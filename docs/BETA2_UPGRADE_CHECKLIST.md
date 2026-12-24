# Manual Upgrade Verification Checklist (`v0.1.0-beta.1` → `v0.1.0-beta.2`)

Run this checklist on a **physical Android device** using the real signed release APKs before announcing `v0.1.0-beta.2`.

---

## Step 1: Establish a Clean `v0.1.0-beta.1` Baseline
1. Install the signed `LockLeaf-v0.1.0-beta.1-arm64-v8a.apk` (if not already installed with test data).
2. Create a vault with a test master password and record the **Recovery Key**.
3. Add at least 3 entries:
   - A login entry **with a TOTP secret** (verify the 6-digit rolling code ticks cleanly).
   - A card entry marked as **Favorite**.
   - A secure note.
4. Go to **Device Security** and enable **Biometric Unlock** (confirm fingerprint/face prompt succeeds).
5. Go to **Security Tools → Export Encrypted Backup** and save a `.llbak` backup file (e.g., to `Downloads/lockleaf-beta1-test.llbak`).
6. Lock the vault and confirm **Unlock with Biometrics** works on `beta.1`.

---

## Step 2: In-Place Upgrade to `v0.1.0-beta.2` (DO NOT UNINSTALL)
1. Verify `SHA256SUMS.txt` and certificate fingerprint of `LockLeaf-v0.1.0-beta.2-arm64-v8a.apk`:
   ```bash
   sha256sum -c SHA256SUMS.txt
   apksigner verify --print-certs LockLeaf-v0.1.0-beta.2-arm64-v8a.apk
   ```
   Confirm the SHA-256 certificate digest matches `beta.1` (`6fa64a9075e7272e3c48ed1fede18dd0c844c44a79aedd008267e8e179eaba0a`).
2. Tap `LockLeaf-v0.1.0-beta.2-arm64-v8a.apk` on your phone (or run `adb install -r LockLeaf-v0.1.0-beta.2-arm64-v8a.apk`).
3. Confirm Android prompts **"Update LockLeaf?"** (if it asks to install a *separate* app or fails with `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, STOP — check signing key or `versionCode`).

---

## Step 3: Post-Upgrade Verification on `v0.1.0-beta.2`
1. **Launch & Biometric Unlock:**
   - Open LockLeaf — confirm it opens to **Vault Locked** (not Onboarding!).
   - Tap **Unlock with Biometrics** and verify it unlocks your existing `beta.1` vault immediately.
2. **Master Password Unlock:**
   - Tap the Lock icon, then unlock using your **master password**. Confirm unlock works cleanly.
3. **Vault Data & UX Fixes:**
   - Verify all entries, favorites, and **TOTP 2FA codes** from `beta.1` are intact and decrypt properly.
   - Open an entry and verify the **Updated** timestamp is formatted in local readable date/time (no `T...Z` raw ISO string).
   - Open **Device Security** and verify the updated **Biometric Unlock** subtitle wording appears accurately.
4. **Security Protections:**
   - Confirm screenshots are blocked (`Can't take screenshot due to security policy`) and recents-switcher preview is blank/obscured.
   - Copy a password, wait 35 seconds, and confirm clipboard is cleared.
5. **Backup & Restore Verification (Including TOTP 2FA Recovery):**
   - Restore your `beta.1` `.llbak` backup containing a TOTP 2FA entry (or test on a secondary/cleared vault after verifying the in-place upgrade) and confirm the entry's 2FA secret is preserved and generates the exact same 6-digit TOTP code.
   - Verify all your 2FA entries after restoring (especially if you ever restored a backup earlier on `beta.1`).

---

## If Anything Fails
- **Do NOT uninstall** until you have exported or preserved your `.llbak` backup and captured `adb logcat` output.
- Check for signature mismatch (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`) or version downgrade (`INSTALL_FAILED_VERSION_DOWNGRADE`).
- Record: **device model**, **Android version**, **exact step**, **error message**, and **relevant `adb logcat` lines** (never include passwords, recovery keys, or entry contents).
