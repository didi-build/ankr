// The words for an app update (ADR 0034), shared by Today's toast and the Account sheet's row.

import '../update/app_updater.dart';

/// Today's toast: a few words, the button (none while downloading) and how far a download is.
typedef UpdateToastView = ({String text, String? action, double? progress});

UpdateToastView? updateToast(AppUpdater updater) {
  if (!updater.showOnToday) return null;
  return switch (updater.step) {
    UpdateStep.off || UpdateStep.none => null,
    UpdateStep.available => (
      text: 'New update',
      action: 'Download',
      progress: null,
    ),
    UpdateStep.downloading => (
      text: 'Downloading ${_percent(updater)}',
      action: null,
      progress: updater.progress,
    ),
    UpdateStep.ready => (
      text: 'Update ready',
      action: 'Install',
      progress: null,
    ),
    UpdateStep.failed => (
      text: 'Update didn’t finish',
      action: 'Try again',
      progress: null,
    ),
  };
}

/// Account's row: its label and the quiet text on its right.
typedef UpdateRowView = ({String label, String? value});

UpdateRowView? updateRow(AppUpdater updater) {
  final version = 'v${updater.release?.version}';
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
    UpdateStep.available => (label: 'Download update', value: version),
    UpdateStep.downloading => (
      label: 'Downloading update',
      value: _percent(updater),
    ),
    UpdateStep.ready => (label: 'Install update', value: version),
    UpdateStep.failed => (label: 'Try the update again', value: version),
  };
}

String _percent(AppUpdater updater) => '${(updater.progress * 100).floor()}%';
