# Benchmarking Unlock Performance on Android

LockLeaf uses **Argon2id** (`64 MiB` memory, `3` iterations, `4` lanes, 32-byte key output) via pure-Dart `package:cryptography` inside a background `Isolate.run()`. Because pure-Dart Argon2id performance depends heavily on mobile CPU single/multi-core speed and memory bandwidth, unlock latency should be measured on real target hardware—especially low-end or older 32-bit (`armeabi-v7a`) phones.

---

## 1. Never Benchmark in Debug Mode

Always measure using a **Profile** build (`--profile`). Debug builds run under the Dart JIT without AOT optimizations and can be **5x to 10x slower** than real release builds.

---

## 2. How to Measure Unlock Time on a Physical Device

1. Enable **USB Debugging** on your test Android phone and connect it via USB (`adb devices` should list it).
2. Run LockLeaf in **profile mode**:
   ```bash
   flutter run --profile
   ```
   *(Do **not** install a profile build over your real vault—use a test device or test vault, or temporarily use debug/profile app data.)*
3. Create or unlock a vault with a test password.
4. Watch the terminal output (or `adb logcat | grep LockLeaf`) for the automatic performance log emitted by `Argon2idKdfService` (enabled in debug and profile builds only; completely omitted in `--release` builds):
   ```text
   [LockLeaf][Perf] Argon2id KDF: 1420ms (memoryKiB=65536, iterations=3, parallelism=4, isolate=true)
   ```
5. Record at least 3 unlock runs (cold start + warm unlocks) along with:
   - Device model & SoC (e.g., Moto G32 / Snapdragon 680)
   - Android version & ABI (`arm64-v8a` or `armeabi-v7a`)
   - Measured `Argon2id KDF` milliseconds

---

## 3. Evaluating Results & Backward Compatibility

- **Target UX guideline:** ~500 ms to ~2,500 ms is typical and acceptable for a password manager master unlock; anything consistently above ~4–5 seconds on budget hardware should be investigated before `v1.0.0`.
- **No silent KDF changes:** `KdfParams` (`memoryKiB`, `iterations`, `parallelism`, `hashLength`) are stored per-vault in `vault_metadata` (`kdf_params_json`), so existing vaults remain backward compatible across app updates even if default parameters are tuned in a future version.
- **Release builds:** In `--release` builds (`kReleaseMode == true`), `Argon2idKdfService` skips both stopwatch allocation and `debugPrint` logging—nothing is emitted to `logcat`.
