// The update card on Today (ADR 0034): a newer Ankr is out, with one button that downloads it and
// opens Android's installer, a bar while it downloads, and Not now.

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../view/update.dart';
import 'press.dart';
import 'rhythm_button.dart';

class UpdateCard extends StatelessWidget {
  const UpdateCard({
    super.key,
    required this.view,
    required this.onAction,
    required this.onNotNow,
  });

  final UpdateCardView view;

  /// Download, Install or Try again.
  final VoidCallback onAction;
  final VoidCallback onNotNow;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: RhythmColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 1),
            blurRadius: 2,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(view.title, style: _title),
                    Text(view.detail, style: _detail),
                  ],
                ),
              ),
              if (view.action case final action?) ...[
                Press(
                  onTap: onNotNow,
                  label: 'Not now',
                  child: const SizedBox(
                    height: 40,
                    child: Center(child: Text('Not now', style: _notNow)),
                  ),
                ),
                RhythmButton(
                  label: action,
                  size: RhythmButtonSize.sm,
                  onPressed: onAction,
                ),
              ],
            ],
          ),
          if (view.progress case final progress?) _Bar(progress),
        ],
      ),
    );
  }

  static const _title = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 16,
    fontWeight: FontWeight.w800,
    color: RhythmColors.ink,
  );

  static const _detail = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 13.5,
    fontWeight: FontWeight.w500,
    fontFeatures: RhythmType.tabular,
    color: RhythmColors.inkMuted,
  );

  static const _notNow = TextStyle(
    fontFamily: RhythmType.family,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: RhythmColors.inkMuted,
  );
}

class _Bar extends StatelessWidget {
  const _Bar(this.done);

  final double done;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: Container(
        height: 6,
        color: RhythmColors.lineSoft,
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: done,
          heightFactor: 1,
          child: const ColoredBox(color: RhythmColors.accent),
        ),
      ),
    ),
  );
}
