import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../app_theme.dart';
import '../database/app_database.dart';
import '../l10n/app_localizations.dart';
import '../providers/backup_restore_provider.dart';
import '../providers/interpolation_settings_provider.dart';
import '../providers/locale_provider.dart';
import '../providers/theme_provider.dart';
import '../widgets/liquid_glass_widgets.dart';
import 'household_cost_settings_screen.dart';

/// Settings screen with theme toggle, meter settings, and app info.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      body: Stack(
        children: [
          ListView(
            padding: EdgeInsets.fromLTRB(
                16, liquidGlassAppBarHeight(context) + 4, 16, 32),
            children: [
              SectionHeader(l10n.appearance),
              _buildThemeCard(context, l10n),
              SectionHeader(l10n.language),
              _buildLanguageCard(context, l10n),
              SectionHeader(l10n.meterSettings),
              _buildMeterSettingsCard(context, l10n),
              _buildCostProfilesNavTile(context, l10n),
              SectionHeader(l10n.backupRestore),
              const DataBackupSection(),
              SectionHeader(l10n.aboutSection),
              _buildAboutCard(context, l10n),
            ],
          ),
          buildLiquidGlassAppBar(context, title: l10n.settings),
        ],
      ),
    );
  }

  Widget _buildThemeCard(BuildContext context, AppLocalizations l10n) {
    final themeProvider = context.watch<ThemeProvider>();

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.themeMode, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: ThemeMode.light,
                  label: Text(l10n.themeLight),
                  icon: const Icon(Icons.light_mode_outlined),
                ),
                ButtonSegment(
                  value: ThemeMode.dark,
                  label: Text(l10n.themeDark),
                  icon: const Icon(Icons.dark_mode_outlined),
                ),
                ButtonSegment(
                  value: ThemeMode.system,
                  label: Text(l10n.themeSystem),
                  icon: const Icon(Icons.brightness_auto_outlined),
                ),
              ],
              selected: {themeProvider.themeMode},
              onSelectionChanged: (selected) {
                themeProvider.setThemeMode(selected.first);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageCard(BuildContext context, AppLocalizations l10n) {
    final localeProvider = context.watch<LocaleProvider>();

    return GlassCard(
      child: SizedBox(
        width: double.infinity,
        child: SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(
              value: 'de',
              label: Text(l10n.languageDE),
              icon: const Icon(Icons.language),
            ),
            ButtonSegment(
              value: 'en',
              label: Text(l10n.languageEN),
            ),
          ],
          selected: {localeProvider.localeString},
          onSelectionChanged: (selected) {
            context.read<LocaleProvider>().setLocale(Locale(selected.first));
          },
        ),
      ),
    );
  }

  Widget _buildMeterSettingsCard(BuildContext context, AppLocalizations l10n) {
    final settingsProvider = context.watch<InterpolationSettingsProvider>();

    return GlassCard(
      child: _GasConversionField(
        initialValue: settingsProvider.gasKwhFactor,
        label: l10n.gasKwhConversionFactor,
        hint: l10n.gasKwhConversionHint,
        invalidNumberText: l10n.invalidNumber,
        onChanged: settingsProvider.setGasKwhFactor,
      ),
    );
  }

  Widget _buildCostProfilesNavTile(BuildContext context, AppLocalizations l10n) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: ListTile(
        leading: const CategoryIconBadge(
          icon: Icons.euro,
          color: AppColors.successColor,
          size: 36,
        ),
        title: Text(l10n.costProfiles),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          noAnimRoute(const HouseholdCostSettingsScreen()),
        ),
      ),
    );
  }

  Widget _buildAboutCard(BuildContext context, AppLocalizations l10n) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: FutureBuilder<PackageInfo>(
        future: PackageInfo.fromPlatform(),
        builder: (context, snapshot) {
          final version = snapshot.data?.version ?? '...';
          final buildNumber = snapshot.data?.buildNumber ?? '';
          final versionString =
              buildNumber.isNotEmpty ? '$version+$buildNumber' : version;

          return ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(l10n.appVersion),
            subtitle: Text(versionString),
          );
        },
      ),
    );
  }
}

/// Settings > Backup & Restore (Trailblazer workflow).
///
/// * **Export** — creates a snapshot and opens the OS share sheet.
/// * **Restore** — picks a file, asks for a destructive confirmation, then
///   validates and stages it; it is swapped in at the next app launch.
class DataBackupSection extends StatelessWidget {
  const DataBackupSection({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watch<BackupRestoreProvider>();
    final exporting = provider.state == BackupRestoreState.exporting;
    final restoring = provider.state == BackupRestoreState.validating;

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.upload_file),
            title: Text(l10n.exportDatabase),
            subtitle: Text(
              exporting ? l10n.exportInProgress : l10n.exportDatabaseSubtitle,
            ),
            trailing: exporting
                ? const _TileSpinner()
                : const Icon(Icons.ios_share),
            onTap: provider.isLoading ? null : () => _onExport(context),
          ),
          const Divider(indent: 16, endIndent: 16),
          ListTile(
            leading: const Icon(Icons.download_rounded),
            title: Text(l10n.importDatabase),
            subtitle: Text(
              restoring ? l10n.validatingFile : l10n.importDatabaseSubtitle,
            ),
            trailing: restoring
                ? const _TileSpinner()
                : const Icon(Icons.restore_outlined),
            onTap: provider.isLoading ? null : () => _onRestore(context),
          ),
        ],
      ),
    );
  }

  Future<void> _onExport(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final provider = context.read<BackupRestoreProvider>();
    final database = context.read<AppDatabase>();
    final exported = await provider.exportDatabase(database);
    messenger.showSnackBar(SnackBar(
      content: Text(exported ? l10n.backupExportSuccess : l10n.exportFailed),
    ));
    provider.resetState();
  }

  Future<void> _onRestore(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final provider = context.read<BackupRestoreProvider>();

    final outcome = await provider.restoreFromPickedFile(
      confirmReplace: () async {
        if (!context.mounted) return false;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(l10n.importConfirmTitle),
            content: Text(l10n.importConfirmMessage),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.error,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onError,
                ),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(l10n.importConfirmAction),
              ),
            ],
          ),
        );
        return confirmed ?? false;
      },
    );
    provider.resetState();

    switch (outcome) {
      case RestoreOutcome.cancelled:
        return;
      case RestoreOutcome.staged:
        if (!context.mounted) return;
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(l10n.restoreStagedTitle),
            content: Text(l10n.restoreStagedMessage),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l10n.understood),
              ),
            ],
          ),
        );
      case RestoreOutcome.invalidFile:
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.invalidBackupFile)),
        );
      case RestoreOutcome.failed:
        messenger.showSnackBar(SnackBar(content: Text(l10n.importFailed)));
    }
  }
}

class _TileSpinner extends StatelessWidget {
  const _TileSpinner();

  @override
  Widget build(BuildContext context) => const SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
}

/// Stateful widget for the gas conversion factor text field.
/// Uses a TextEditingController to avoid losing cursor position on rebuild.
class _GasConversionField extends StatefulWidget {
  const _GasConversionField({
    required this.initialValue,
    required this.label,
    required this.hint,
    required this.invalidNumberText,
    required this.onChanged,
  });

  final double initialValue;
  final String label;
  final String hint;
  final String invalidNumberText;
  final Future<void> Function(double) onChanged;

  @override
  State<_GasConversionField> createState() => _GasConversionFieldState();
}

class _GasConversionFieldState extends State<_GasConversionField> {
  late TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialValue.toString(),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onSubmitted(String value) {
    final parsed = double.tryParse(value);
    if (parsed != null && parsed > 0) {
      setState(() => _errorText = null);
      widget.onChanged(parsed);
    } else {
      setState(() => _errorText = widget.invalidNumberText);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
          ],
          decoration: InputDecoration(
            hintText: widget.hint,
            errorText: _errorText,
            suffixText: 'kWh/m³',
          ),
          onSubmitted: _onSubmitted,
          onEditingComplete: () => _onSubmitted(_controller.text),
        ),
      ],
    );
  }
}