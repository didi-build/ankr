// Account (screens/settings/AccountSheet.tsx): the sheet behind My rhythm's person button, on the
// shared [DragSheet].

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import 'delete_account_button.dart';
import 'drag_sheet.dart';
import 'person_button.dart';
import 'press.dart';
import 'settings_list.dart';
import '../view/update.dart';

class AccountSheet extends StatelessWidget {
  const AccountSheet({
    super.key,
    this.sheetKey,
    required this.name,
    this.onClosing,
    this.onClose,
    this.onExport,
    this.exporting = false,
    this.onPrivacy,
    this.signingOut = false,
    this.onSignOut,
    this.deleting = false,
    this.deleteNotice,
    this.onDelete,
    this.appVersion,
    this.update,
    this.onUpdate,
    this.onTestNudge,
    this.onDevLog,
  });

  /// Reaches the sheet, to close it from Android's back.
  final GlobalKey<DragSheetState>? sheetKey;

  /// Their Google name (or email when Google gave none).
  final String name;

  /// Closing started.
  final VoidCallback? onClosing;

  /// Closing finished: take the sheet away.
  final VoidCallback? onClose;
  final VoidCallback? onExport;

  /// The export is on its way.
  final bool exporting;
  final VoidCallback? onPrivacy;
  final bool signingOut;
  final VoidCallback? onSignOut;
  final bool deleting;
  final String? deleteNotice;
  final VoidCallback? onDelete;

  /// Inside the Android app: "v1.0.0 (24)". With it comes the Developer section and the version in
  /// the footer.
  final String? appVersion;

  /// Developer: look for a newer build, or get the one found; null when this build doesn't update
  /// itself.
  final UpdateRowView? update;
  final VoidCallback? onUpdate;

  /// Developer: ring a test nudge in 10 seconds.
  final VoidCallback? onTestNudge;

  /// Developer: open the Developer log.
  final VoidCallback? onDevLog;

  @override
  Widget build(BuildContext context) => DragSheet(
    key: sheetKey,
    label: 'Account',
    header: const Text('Account', style: RhythmType.headline),
    onClosing: onClosing,
    onClose: onClose,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Row(
          spacing: 14,
          children: [
            const PersonAvatar(size: 64),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontFamily: RhythmType.family,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: RhythmColors.ink,
                    ),
                  ),
                  const Text(
                    'Signed in with Google',
                    style: TextStyle(
                      fontFamily: RhythmType.family,
                      fontSize: 13.5,
                      color: RhythmColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      SettingsSection(
        title: 'Your data',
        rows: [
          SettingsLinkRow(
            label: 'Export my data',
            value: exporting ? 'Saving…' : null,
            onTap: exporting ? null : onExport,
          ),
          SettingsLinkRow(label: 'Privacy', onTap: onPrivacy),
        ],
      ),
      if (appVersion case final version?)
        SettingsSection(
          title: 'Developer',
          rows: [
            SettingsTextRow(label: 'Android app', value: version),
            if (update case final update?)
              SettingsLinkRow(
                label: update.label,
                value: update.value,
                onTap: onUpdate,
              ),
            SettingsLinkRow(
              label: 'Test nudge',
              hint: 'Rings in 10 seconds, with your alarm settings.',
              onTap: onTestNudge,
            ),
            SettingsLinkRow(label: 'Developer log', onTap: onDevLog),
          ],
        ),
      _SignOutButton(busy: signingOut, onTap: onSignOut),
      DeleteAccountButton(
        deleting: deleting,
        notice: deleteNotice,
        onDelete: onDelete,
      ),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          appVersion == null
              ? 'Signing out keeps your entries.'
              : 'Signing out keeps your entries. Ankr app $appVersion',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: RhythmType.family,
            fontSize: 12.5,
            color: RhythmColors.inkMuted,
          ),
        ),
      ),
    ],
  );
}

class _SignOutButton extends StatelessWidget {
  const _SignOutButton({required this.busy, this.onTap});

  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Press(
    onTap: busy ? null : onTap,
    label: busy ? 'Signing out…' : 'Sign out',
    child: Container(
      height: 56,
      decoration: BoxDecoration(
        color: RhythmColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: RhythmColors.ink, width: 2),
      ),
      alignment: Alignment.center,
      child: Text(
        busy ? 'Signing out…' : 'Sign out',
        style: TextStyle(
          fontFamily: RhythmType.family,
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: busy ? RhythmColors.inkMuted : RhythmColors.ink,
        ),
      ),
    ),
  );
}
