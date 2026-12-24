import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lockleaf/core/constants/security_constants.dart';
import 'package:lockleaf/core/theme/app_theme.dart';
import 'package:lockleaf/features/auth/presentation/vault_controller.dart';
import 'package:lockleaf/features/security/presentation/security_controller.dart';
import 'package:lockleaf/features/tools/tools.dart';
import 'package:lockleaf/features/vault/domain/vault_entry.dart';
import 'package:lockleaf/features/vault/presentation/screens/add_edit_entry_screen.dart';
import 'package:lockleaf/features/vault/presentation/widgets/vault_entry_tile.dart';

/// Read-only detail view for inspecting, copying, editing, or deleting an entry.
class EntryDetailScreen extends StatefulWidget {
  /// Controller managing vault encryption and persistence.
  final VaultController controller;

  /// Initial decrypted entry to display.
  final VaultEntry entry;

  /// Optional device security controller for 30s clipboard auto-clear.
  final SecurityController? securityController;

  /// Creates an [EntryDetailScreen].
  const EntryDetailScreen({
    super.key,
    required this.controller,
    required this.entry,
    this.securityController,
  });

  static const List<String> _monthNames = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// Formats [timestamp] in the device's local timezone as `MMM D, YYYY, HH:mm`.
  static String formatLocalTimestamp(DateTime timestamp) {
    final local = timestamp.toLocal();
    final month = _monthNames[local.month - 1];
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$month ${local.day}, ${local.year}, $hour:$minute';
  }

  @override
  State<EntryDetailScreen> createState() => _EntryDetailScreenState();
}

class _EntryDetailScreenState extends State<EntryDetailScreen> {
  late VaultEntry _entry;
  bool _passwordVisible = false;

  @override
  void initState() {
    super.initState();
    _entry = widget.entry;
  }

  @override
  void didUpdateWidget(covariant EntryDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry != widget.entry) {
      _entry = widget.entry;
    }
  }

  Future<void> _copyToClipboard(
    String label,
    String value, {
    bool isSensitive = false,
  }) async {
    final security = widget.securityController;
    final String message;
    if (isSensitive && security != null) {
      await security.copySecret(value);
      message = '$label copied — clears in '
          '${SecurityConstants.clipboardClearDelaySeconds}s';
    } else {
      await Clipboard.setData(ClipboardData(text: value));
      message = '$label copied to clipboard';
    }
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openEdit() async {
    final updated = await Navigator.of(context).push<VaultEntry>(
      MaterialPageRoute<VaultEntry>(
        builder: (BuildContext context) => AddEditEntryScreen(
          controller: widget.controller,
          existingEntry: _entry,
        ),
      ),
    );
    if (!mounted || updated == null) {
      return;
    }
    setState(() {
      _entry = updated;
    });
  }

  Future<void> _confirmAndDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Delete Entry'),
          content: Text(
            'Permanently delete "${_entry.title}" from your encrypted vault?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('confirm_delete_button'),
              style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) {
      return;
    }

    final deleted = await widget.controller.deleteEntry(_entry.id);
    if (!mounted) {
      return;
    }
    if (deleted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = _entry.url;
    final notes = _entry.notes;

    return Scaffold(
      appBar: AppBar(
        title: Text(_entry.title),
        actions: [
          IconButton(
            key: const Key('detail_edit_button'),
            tooltip: 'Edit entry',
            icon: const Icon(Icons.edit_outlined),
            onPressed: _openEdit,
          ),
          IconButton(
            key: const Key('detail_delete_button'),
            tooltip: 'Delete entry',
            icon: const Icon(Icons.delete_outline),
            onPressed: _confirmAndDelete,
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              children: [
                Chip(
                  avatar: Icon(
                    VaultEntryTile.iconForCategory(_entry.category),
                    size: 18,
                    color: AppTheme.primaryGreen,
                  ),
                  label: Text(_entry.category.label),
                ),
                const SizedBox(width: 8),
                if (_entry.isFavorite)
                  const Chip(
                    avatar: Icon(
                      Icons.star_rounded,
                      size: 18,
                      color: AppTheme.warning,
                    ),
                    label: Text('Favorite'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _DetailFieldCard(
              label: 'Username',
              value: _entry.username.isEmpty ? '(none)' : _entry.username,
              trailing: _entry.username.isEmpty
                  ? null
                  : IconButton(
                      key: const Key('detail_copy_username_button'),
                      tooltip: 'Copy username',
                      icon: const Icon(Icons.copy_outlined),
                      onPressed: () =>
                          _copyToClipboard('Username', _entry.username),
                    ),
            ),
            const SizedBox(height: 12),
            _DetailFieldCard(
              label: 'Password',
              value: _passwordVisible ? _entry.password : '••••••••••••',
              monospace: _passwordVisible,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: const Key('detail_reveal_password_button'),
                    tooltip:
                        _passwordVisible ? 'Hide password' : 'Reveal password',
                    icon: Icon(
                      _passwordVisible
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    onPressed: () {
                      setState(() {
                        _passwordVisible = !_passwordVisible;
                      });
                    },
                  ),
                  IconButton(
                    key: const Key('detail_copy_password_button'),
                    tooltip: 'Copy password',
                    icon: const Icon(Icons.copy_outlined),
                    onPressed: () => _copyToClipboard(
                      'Password',
                      _entry.password,
                      isSensitive: true,
                    ),
                  ),
                ],
              ),
            ),
            if (_entry.hasTotp) ...[
              const SizedBox(height: 12),
              _TotpDetailCard(
                key: Key('detail_totp_card_${_entry.id}'),
                totpSecret: _entry.totpSecret!,
                onCopy: _copyToClipboard,
              ),
            ],
            if (url != null) ...[
              const SizedBox(height: 12),
              _DetailFieldCard(
                label: 'Website URL',
                value: url,
                trailing: IconButton(
                  key: const Key('detail_copy_url_button'),
                  tooltip: 'Copy URL',
                  icon: const Icon(Icons.copy_outlined),
                  onPressed: () => _copyToClipboard('URL', url),
                ),
              ),
            ],
            if (notes != null) ...[
              const SizedBox(height: 12),
              _DetailFieldCard(label: 'Notes', value: notes),
            ],
            const SizedBox(height: 20),
            Text(
              'Updated: ${EntryDetailScreen.formatLocalTimestamp(_entry.updatedAt)}',
              key: const Key('detail_updated_timestamp'),
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailFieldCard extends StatelessWidget {
  final String label;
  final String value;
  final Widget? trailing;
  final bool monospace;

  const _DetailFieldCard({
    required this.label,
    required this.value,
    this.trailing,
    this.monospace = false,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: Theme.of(context)
                        .textTheme
                        .labelMedium
                        ?.copyWith(color: Colors.grey),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    value,
                    style: Theme.of(context)
                        .textTheme
                        .bodyLarge
                        ?.copyWith(fontFamily: monospace ? 'monospace' : null),
                  ),
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

class _TotpDetailCard extends StatefulWidget {
  final String totpSecret;
  final Future<void> Function(String label, String value, {bool isSensitive})
      onCopy;

  const _TotpDetailCard({
    super.key,
    required this.totpSecret,
    required this.onCopy,
  });

  @override
  State<_TotpDetailCard> createState() => _TotpDetailCardState();
}

class _TotpDetailCardState extends State<_TotpDetailCard> {
  Timer? _timer;
  String _code = '------';
  int _remainingSeconds = SecurityConstants.totpDefaultPeriodSeconds;
  double _fraction = 1.0;
  TotpConfig? _config;
  int _refreshToken = 0;

  @override
  void initState() {
    super.initState();
    _initTotp();
  }

  void _initTotp() {
    _timer?.cancel();
    _timer = null;
    _refreshToken++;

    // Reset before parsing so an invalid/empty update never keeps stale state.
    _config = null;
    _code = '------';
    _remainingSeconds = SecurityConstants.totpDefaultPeriodSeconds;
    _fraction = 1.0;

    final trimmed = widget.totpSecret.trim();
    if (trimmed.isEmpty) {
      return;
    }

    final TotpConfig parsed;
    try {
      parsed = OtpauthUriParser.parse(trimmed);
    } catch (_) {
      return;
    }

    _config = parsed;
    _code = List<String>.filled(parsed.digits, '-').join();
    _remainingSeconds = TotpGenerator.remainingSeconds(period: parsed.period);
    _fraction = TotpGenerator.progressFraction(period: parsed.period);

    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _refresh());
  }

  @override
  void didUpdateWidget(covariant _TotpDetailCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.totpSecret != widget.totpSecret) {
      _initTotp();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    _refreshToken++;
    super.dispose();
  }

  void _refresh() {
    final config = _config;
    if (!mounted || config == null) {
      return;
    }
    final token = _refreshToken;
    TotpGenerator.generate(config).then((code) {
      if (!mounted || token != _refreshToken || _config != config) {
        return;
      }
      setState(() {
        _code = code;
        _remainingSeconds =
            TotpGenerator.remainingSeconds(period: config.period);
        _fraction = TotpGenerator.progressFraction(period: config.period);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_config == null) {
      return const SizedBox.shrink();
    }

    final formatted = TotpGenerator.formatCode(_code);
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: AppTheme.primaryGreen.withOpacity(0.35)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  key: const Key('detail_totp_countdown'),
                  value: _fraction,
                  strokeWidth: 3,
                  backgroundColor: Colors.grey.withOpacity(0.2),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    _remainingSeconds <= 5
                        ? AppTheme.danger
                        : AppTheme.primaryGreen,
                  ),
                ),
                Text(
                  '${_remainingSeconds}s',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '2FA TOTP Code',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.color
                              ?.withOpacity(0.7),
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formatted,
                    key: const Key('detail_totp_code'),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2.0,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              key: const Key('detail_copy_totp_button'),
              tooltip: 'Copy 2FA code',
              icon: const Icon(Icons.copy_outlined),
              onPressed: () => widget.onCopy(
                '2FA code',
                _code.replaceAll(' ', ''),
                isSensitive: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
