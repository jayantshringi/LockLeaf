import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockleaf/core/crypto/kdf_params.dart';
import 'package:lockleaf/core/crypto/secure_random_service.dart';
import 'package:lockleaf/features/auth/presentation/vault_controller.dart';
import 'package:lockleaf/features/tools/domain/base32.dart';
import 'package:lockleaf/features/tools/domain/otpauth_uri_parser.dart';
import 'package:lockleaf/features/tools/domain/totp_algorithm.dart';
import 'package:lockleaf/features/tools/domain/totp_generator.dart';
import 'package:lockleaf/features/vault/domain/vault_entry.dart';
import 'package:lockleaf/features/vault/domain/vault_service.dart';
import 'package:lockleaf/features/vault/presentation/screens/add_edit_entry_screen.dart';

import 'in_memory_vault_storage.dart';

void main() {
  late SecureRandomService randomService;
  late VaultController controller;

  setUp(() async {
    randomService = SecureRandomService();
    final vaultService = VaultService(
      storage: InMemoryVaultStorage(),
      randomService: randomService,
    );
    controller = VaultController(
      vaultService: vaultService,
      kdfParams: const KdfParams.testFast(),
    );
    await controller.createMasterPassword('TestMasterPassword123!');
  });

  tearDown(() {
    controller.dispose();
  });

  testWidgets(
    'AddEditEntryScreen preserves full otpauth:// URI parameters across create and edit',
    (WidgetTester tester) async {
      final sha256Secret =
          Base32.encode(utf8.encode('12345678901234567890123456789012'));
      final fullUri =
          'otpauth://totp/RFC6238:alice@example.com?secret=$sha256Secret&issuer=RFC6238&algorithm=SHA256&digits=8&period=60';

      VaultEntry? createdEntry;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              return Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      createdEntry =
                          await Navigator.of(context).push<VaultEntry>(
                        MaterialPageRoute<VaultEntry>(
                          builder: (_) => AddEditEntryScreen(
                            controller: controller,
                          ),
                        ),
                      );
                    },
                    child: const Text('Open New'),
                  ),
                ),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('Open New'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('entry_title_field')),
        'RFC Vector Service',
      );
      await tester.enterText(
        find.byKey(const Key('entry_username_field')),
        'alice@example.com',
      );
      await tester.enterText(
        find.byKey(const Key('entry_password_field')),
        'EntryPassword!123',
      );
      await tester.enterText(
        find.byKey(const Key('entry_totp_field')),
        fullUri,
      );

      await tester.ensureVisible(find.byKey(const Key('entry_save_button')));
      await tester.tap(find.byKey(const Key('entry_save_button')));
      await tester.pumpAndSettle();

      expect(createdEntry, isNotNull);
      expect(createdEntry!.totpSecret, equals(fullUri));

      final parsedConfig = OtpauthUriParser.parse(createdEntry!.totpSecret!);
      expect(parsedConfig.algorithm, equals(TotpAlgorithm.sha256));
      expect(parsedConfig.digits, equals(8));
      expect(parsedConfig.period, equals(60));
      expect(
        await TotpGenerator.generate(parsedConfig, timestampSeconds: 119),
        equals('46119246'),
      );

      // Re-open in edit mode, modify notes, save, and verify parameters remain.
      VaultEntry? updatedEntry;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              return Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      updatedEntry =
                          await Navigator.of(context).push<VaultEntry>(
                        MaterialPageRoute<VaultEntry>(
                          builder: (_) => AddEditEntryScreen(
                            controller: controller,
                            existingEntry: createdEntry,
                          ),
                        ),
                      );
                    },
                    child: const Text('Open Edit'),
                  ),
                ),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('Open Edit'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('entry_notes_field')),
        'Updated notes without touching 2FA URI',
      );
      await tester.ensureVisible(find.byKey(const Key('entry_save_button')));
      await tester.tap(find.byKey(const Key('entry_save_button')));
      await tester.pumpAndSettle();

      expect(updatedEntry, isNotNull);
      expect(updatedEntry!.totpSecret, equals(fullUri));

      final reloadedConfig = OtpauthUriParser.parse(updatedEntry!.totpSecret!);
      expect(reloadedConfig.algorithm, equals(TotpAlgorithm.sha256));
      expect(reloadedConfig.digits, equals(8));
      expect(reloadedConfig.period, equals(60));
      expect(
        await TotpGenerator.generate(reloadedConfig, timestampSeconds: 119),
        equals('46119246'),
      );
    },
  );

  testWidgets(
    'AddEditEntryScreen keeps normalizing and storing plain Base32 secrets unchanged',
    (WidgetTester tester) async {
      VaultEntry? createdEntry;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              return Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      createdEntry =
                          await Navigator.of(context).push<VaultEntry>(
                        MaterialPageRoute<VaultEntry>(
                          builder: (_) => AddEditEntryScreen(
                            controller: controller,
                          ),
                        ),
                      );
                    },
                    child: const Text('Open New'),
                  ),
                ),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('Open New'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('entry_title_field')),
        'Plain Base32 Service',
      );
      await tester.enterText(
        find.byKey(const Key('entry_password_field')),
        'PlainPassword!123',
      );
      await tester.enterText(
        find.byKey(const Key('entry_totp_field')),
        'jbsw-y3dp-ehpk-3pxp',
      );

      await tester.ensureVisible(find.byKey(const Key('entry_save_button')));
      await tester.tap(find.byKey(const Key('entry_save_button')));
      await tester.pumpAndSettle();

      expect(createdEntry, isNotNull);
      expect(createdEntry!.totpSecret, equals('JBSWY3DPEHPK3PXP'));

      final parsedConfig = OtpauthUriParser.parse(createdEntry!.totpSecret!);
      expect(parsedConfig.algorithm, equals(TotpAlgorithm.sha1));
      expect(parsedConfig.digits, equals(6));
      expect(parsedConfig.period, equals(30));
    },
  );
}
