import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockleaf/core/crypto/kdf_params.dart';
import 'package:lockleaf/core/crypto/secure_random_service.dart';
import 'package:lockleaf/features/auth/presentation/vault_controller.dart';
import 'package:lockleaf/features/security/domain/biometric_vault_manager.dart';
import 'package:lockleaf/features/security/domain/secure_clipboard_service.dart';
import 'package:lockleaf/features/security/presentation/security_controller.dart';
import 'package:lockleaf/features/tools/domain/base32.dart';
import 'package:lockleaf/features/tools/domain/otpauth_uri_parser.dart';
import 'package:lockleaf/features/tools/domain/totp_generator.dart';
import 'package:lockleaf/features/vault/domain/vault_entry.dart';
import 'package:lockleaf/features/vault/domain/vault_service.dart';
import 'package:lockleaf/features/vault/presentation/screens/entry_detail_screen.dart';
import 'package:lockleaf/features/vault/presentation/widgets/vault_entry_tile.dart';

import '../security/security_test_doubles.dart';
import 'in_memory_vault_storage.dart';

void main() {
  testWidgets(
    'EntryDetailScreen renders TOTP card and countdown when entry has totpSecret',
    (WidgetTester tester) async {
      final fastParams = KdfParams(
        memoryKiB: 256,
        iterations: 1,
        parallelism: 1,
      );
      final randomService = SecureRandomService();
      final vaultService = VaultService(
        storage: InMemoryVaultStorage(),
        randomService: randomService,
      );
      final controller = VaultController(
        vaultService: vaultService,
        kdfParams: fastParams,
      );
      final clipboardAdapter = InMemoryClipboardAdapter();
      final securityController = SecurityController(
        vaultController: controller,
        biometricManager: BiometricVaultManager(
          vaultService: vaultService,
          secureStorage: InMemorySecureKeyStorage(),
          biometricAuth: FakeBiometricAuthService(),
          randomService: randomService,
        ),
        clipboard: SecureClipboardService(adapter: clipboardAdapter),
        screenshotProtection: FakeScreenshotProtectionService(),
      );

      addTearDown(() {
        securityController.dispose();
        controller.dispose();
      });

      final now = DateTime.utc(2026, 11, 16, 12, 0, 0);
      final entry = VaultEntry(
        id: 'entry-totp-1',
        title: 'GitHub',
        username: 'alice',
        password: 'password123',
        totpSecret: 'JBSWY3DPEHPK3PXP',
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: EntryDetailScreen(
            controller: controller,
            entry: entry,
            securityController: securityController,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify TOTP card and elements are displayed
      expect(
        find.byKey(const Key('detail_totp_card_entry-totp-1')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('detail_totp_code')), findsOneWidget);
      expect(find.byKey(const Key('detail_totp_countdown')), findsOneWidget);
      expect(find.byKey(const Key('detail_copy_totp_button')), findsOneWidget);

      // Tap copy 2FA button and verify clipboard was set with 6-digit code
      await tester.tap(find.byKey(const Key('detail_copy_totp_button')));
      await tester.pump();
      expect(clipboardAdapter.currentText, isNotNull);
      expect(clipboardAdapter.currentText!.length, equals(6));
    },
  );

  testWidgets(
    'VaultEntryTile renders 2FA badge if entry.hasTotp is true',
    (WidgetTester tester) async {
      final now = DateTime.utc(2026, 11, 16, 12, 0, 0);
      final entryWithTotp = VaultEntry(
        id: 'entry-badge-1',
        title: 'GitLab',
        username: 'bob',
        password: 'password123',
        totpSecret: 'JBSWY3DPEHPK3PXP',
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VaultEntryTile(
              entry: entryWithTotp,
              onTap: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('vault_entry_2fa_badge_entry-badge-1')),
        findsOneWidget,
      );
      expect(find.text('2FA'), findsOneWidget);
    },
  );

  testWidgets(
    'EntryDetailScreen renders 8-digit SHA256 60s code for full otpauth:// URI',
    (WidgetTester tester) async {
      final fastParams = KdfParams(
        memoryKiB: 256,
        iterations: 1,
        parallelism: 1,
      );
      final randomService = SecureRandomService();
      final vaultService = VaultService(
        storage: InMemoryVaultStorage(),
        randomService: randomService,
      );
      final controller = VaultController(
        vaultService: vaultService,
        kdfParams: fastParams,
      );
      final clipboardAdapter = InMemoryClipboardAdapter();
      final securityController = SecurityController(
        vaultController: controller,
        biometricManager: BiometricVaultManager(
          vaultService: vaultService,
          secureStorage: InMemorySecureKeyStorage(),
          biometricAuth: FakeBiometricAuthService(),
          randomService: randomService,
        ),
        clipboard: SecureClipboardService(adapter: clipboardAdapter),
        screenshotProtection: FakeScreenshotProtectionService(),
      );

      addTearDown(() {
        securityController.dispose();
        controller.dispose();
      });

      final sha256Secret =
          Base32.encode(utf8.encode('12345678901234567890123456789012'));
      final fullUri =
          'otpauth://totp/RFC6238:alice@example.com?secret=$sha256Secret&issuer=RFC6238&algorithm=SHA256&digits=8&period=60';
      final now = DateTime.utc(2026, 11, 16, 12, 0, 0);
      final entry = VaultEntry(
        id: 'entry-totp-uri-1',
        title: 'RFC6238 Bank',
        username: 'alice',
        password: 'password123',
        totpSecret: fullUri,
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: EntryDetailScreen(
            controller: controller,
            entry: entry,
            securityController: securityController,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('detail_copy_totp_button')));
      await tester.pump();
      expect(clipboardAdapter.currentText, isNotNull);
      expect(clipboardAdapter.currentText!.length, equals(8));

      final codeWidget = tester.widget<Text>(
        find.byKey(const Key('detail_totp_code')),
      );
      expect(codeWidget.data, matches(RegExp(r'^\d{4} \d{4}$')));
    },
  );

  testWidgets(
    'EntryDetailScreen updates TOTP code and countdown cleanly on secret change, invalid secret, and removal',
    (WidgetTester tester) async {
      final fastParams = KdfParams(
        memoryKiB: 256,
        iterations: 1,
        parallelism: 1,
      );
      final randomService = SecureRandomService();
      final vaultService = VaultService(
        storage: InMemoryVaultStorage(),
        randomService: randomService,
      );
      final controller = VaultController(
        vaultService: vaultService,
        kdfParams: fastParams,
      );
      final clipboardAdapter = InMemoryClipboardAdapter();
      final securityController = SecurityController(
        vaultController: controller,
        biometricManager: BiometricVaultManager(
          vaultService: vaultService,
          secureStorage: InMemorySecureKeyStorage(),
          biometricAuth: FakeBiometricAuthService(),
          randomService: randomService,
        ),
        clipboard: SecureClipboardService(adapter: clipboardAdapter),
        screenshotProtection: FakeScreenshotProtectionService(),
      );

      addTearDown(() {
        securityController.dispose();
        controller.dispose();
      });

      final now = DateTime.utc(2026, 11, 16, 12, 0, 0);
      final initialEntry = VaultEntry(
        id: 'entry-totp-rebuild-1',
        title: 'GitHub',
        username: 'alice',
        password: 'password123',
        totpSecret: 'JBSWY3DPEHPK3PXP',
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: EntryDetailScreen(
            controller: controller,
            entry: initialEntry,
            securityController: securityController,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final initialCodeText = tester.widget<Text>(
        find.byKey(const Key('detail_totp_code')),
      );
      expect(initialCodeText.data, matches(RegExp(r'^\d{3} \d{3}$')));
      final initialIndicator = tester.widget<CircularProgressIndicator>(
        find.byKey(const Key('detail_totp_countdown')),
      );
      expect(initialIndicator.value, isNotNull);

      // Rebuild with a full otpauth:// URI (8 digits, 60s period, SHA256).
      final sha256Secret =
          Base32.encode(utf8.encode('12345678901234567890123456789012'));
      final fullUri =
          'otpauth://totp/RFC6238:alice@example.com?secret=$sha256Secret&issuer=RFC6238&algorithm=SHA256&digits=8&period=60';
      final uriEntry = initialEntry.copyWith(totpSecret: fullUri);
      final expectedBefore = TotpGenerator.formatCode(
        await TotpGenerator.generate(OtpauthUriParser.parse(fullUri)),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: EntryDetailScreen(
            controller: controller,
            entry: uriEntry,
            securityController: securityController,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final expectedAfter = TotpGenerator.formatCode(
        await TotpGenerator.generate(OtpauthUriParser.parse(fullUri)),
      );
      final updatedCodeText = tester.widget<Text>(
        find.byKey(const Key('detail_totp_code')),
      );
      expect(updatedCodeText.data, matches(RegExp(r'^\d{4} \d{4}$')));
      expect(updatedCodeText.data, anyOf(expectedBefore, expectedAfter));

      // Verify countdown indicator uses the new 60s period.
      final updatedIndicator = tester.widget<CircularProgressIndicator>(
        find.byKey(const Key('detail_totp_countdown')),
      );
      final countdownLabel = find.descendant(
        of: find.byKey(const Key('detail_totp_card_entry-totp-rebuild-1')),
        matching: find.textContaining(RegExp(r'^\d+s$')),
      );
      expect(countdownLabel, findsOneWidget);
      final secondsLabel = tester.widget<Text>(countdownLabel).data!;
      final parsedSeconds = int.parse(
        secondsLabel.substring(0, secondsLabel.length - 1),
      );
      expect(parsedSeconds, inInclusiveRange(1, 60));
      expect(updatedIndicator.value, closeTo(parsedSeconds / 60.0, 0.0001));

      // Rebuild with an invalid secret -> gracefully hides card without crashing.
      await tester.pumpWidget(
        MaterialApp(
          home: EntryDetailScreen(
            controller: controller,
            entry: uriEntry.copyWith(totpSecret: 'INVALID!!!'),
            securityController: securityController,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('detail_totp_code')), findsNothing);

      // Rebuild from a secret back to valid, then to no secret -> clean teardown.
      await tester.pumpWidget(
        MaterialApp(
          home: EntryDetailScreen(
            controller: controller,
            entry: uriEntry,
            securityController: securityController,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('detail_totp_code')), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: EntryDetailScreen(
            controller: controller,
            entry: uriEntry.copyWith(clearTotpSecret: true),
            securityController: securityController,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('detail_totp_card_entry-totp-rebuild-1')),
        findsNothing,
      );
      expect(find.byKey(const Key('detail_totp_code')), findsNothing);
    },
  );
}
