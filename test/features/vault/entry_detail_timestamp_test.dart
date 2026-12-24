import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockleaf/core/crypto/kdf_params.dart';
import 'package:lockleaf/core/theme/app_theme.dart';
import 'package:lockleaf/features/auth/presentation/vault_controller.dart';
import 'package:lockleaf/features/vault/domain/vault_entry.dart';
import 'package:lockleaf/features/vault/domain/vault_entry_category.dart';
import 'package:lockleaf/features/vault/domain/vault_service.dart';
import 'package:lockleaf/features/vault/presentation/screens/entry_detail_screen.dart';

import 'in_memory_vault_storage.dart';

void main() {
  group('EntryDetailScreen.formatLocalTimestamp', () {
    test('formats local DateTime with zero-padded hours and minutes', () {
      final localTime = DateTime(2026, 12, 4, 9, 5);
      expect(
        EntryDetailScreen.formatLocalTimestamp(localTime),
        equals('Dec 4, 2026, 09:05'),
      );
    });

    test('converts UTC timestamp to local time before formatting', () {
      final utcTime = DateTime.utc(2026, 1, 15, 14, 30);
      final expectedLocal = utcTime.toLocal();
      final formatted = EntryDetailScreen.formatLocalTimestamp(utcTime);
      expect(formatted, startsWith('Jan '));
      expect(formatted, contains('${expectedLocal.year}'));
      expect(
        formatted,
        endsWith(
          '${expectedLocal.hour.toString().padLeft(2, '0')}:'
          '${expectedLocal.minute.toString().padLeft(2, '0')}',
        ),
      );
      expect(formatted, isNot(contains('T')));
      expect(formatted, isNot(endsWith('Z')));
    });
  });

  testWidgets('EntryDetailScreen renders readable local updated timestamp', (
    WidgetTester tester,
  ) async {
    final controller = VaultController(
      vaultService: VaultService(storage: InMemoryVaultStorage()),
      kdfParams: const KdfParams.testFast(),
    );
    addTearDown(controller.dispose);

    final updatedAt = DateTime.utc(2026, 12, 4, 16, 18, 47, 569);
    final entry = VaultEntry(
      id: 'entry-ts-1',
      title: 'Timestamp Check',
      username: 'demo@example.com',
      password: 'FakePassword!123',
      category: VaultEntryCategory.login,
      createdAt: updatedAt,
      updatedAt: updatedAt,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: EntryDetailScreen(controller: controller, entry: entry),
      ),
    );
    await tester.pumpAndSettle();

    final expected =
        'Updated: ${EntryDetailScreen.formatLocalTimestamp(updatedAt)}';
    expect(find.byKey(const Key('detail_updated_timestamp')), findsOneWidget);
    expect(find.text(expected), findsOneWidget);
    expect(find.textContaining(updatedAt.toIso8601String()), findsNothing);
  });
}
