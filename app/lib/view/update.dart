// The words for an app update (ADR 0034), shared by Today's card and the Account sheet's row.

import '../update/app_updater.dart';

/// Today's card: what is going on, a quiet line under it, and the button (none while downloading).
typedef UpdateCardView = ({
  String title,
  String detail,
  String? action,
  double? progress,
});

UpdateCardView? updateCard(AppUpdater updater) {
  final release = updater.release;
  if (release == null || !updater.showOnToday) return null;
  final build = 'Build ${release.build}';
  final size = '${(release.bytes / 1000000).round()} MB';
  return switch (updater.step) {
    UpdateStep.off || UpdateStep.none => null,
    UpdateStep.available => (
      title: 'New update',
      detail: '$build · $size',
      action: 'Download',
      progress: null,
    ),
    UpdateStep.downloading => (
      title: 'Downloading',
      detail: '$build · ${_percent(updater)}',
      action: null,
      progress: updater.progress,
    ),
    UpdateStep.ready => (
      title: 'Ready to install',
      detail: build,
      action: 'Install',
      progress: null,
    ),
    UpdateStep.failed => (
      title: 'The update didn’t finish',
      detail: build,
      action: 'Try again',
      progress: null,
    ),
  };
}

/// Account's row: its label and the quiet text on its right.
typedef UpdateRowView = ({String label, String? value});

UpdateRowView? updateRow(AppUpdater updater) {
  final build = 'Build ${updater.release?.build}';
  return switch (updater.step) {
    UpdateStep.off => null,
    UpdateStep.none => (
      label: 'Check for updates',
      value: switch (updater.lastCheck) {
        UpdateCheck.idle => null,
        UpdateCheck.checking => 'Checking…',
        UpdateCheck.done => 'Up to date',
        UpdateCheck.failed => 'Couldn’t check',
      },
    ),
    UpdateStep.available => (label: 'Download update', value: build),
    UpdateStep.downloading => (
      label: 'Downloading update',
      value: _percent(updater),
    ),
    UpdateStep.ready => (label: 'Install update', value: build),
    UpdateStep.failed => (label: 'Try the update again', value: build),
  };
}

String _percent(AppUpdater updater) => '${(updater.progress * 100).floor()}%';
