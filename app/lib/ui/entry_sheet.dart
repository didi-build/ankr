// The bottom sheet on Looking back (components/entry-sheet): one entry's photos, name, time and
// note, over a dim scrim. It slides up (360 ms) and closes faster (200 ms) from Done, the scrim,
// or Android's back (through [EntrySheetState.close]).

import 'package:flutter/widgets.dart';

import '../theme/rhythm.dart';
import '../view/days.dart';
import 'photo.dart';
import 'rhythm_button.dart';

class EntrySheet extends StatefulWidget {
  const EntrySheet({
    super.key,
    required this.sheet,
    this.onClosing,
    this.onClose,
  });

  final EntrySheetData sheet;

  /// Closing started: the page brings its nav back.
  final VoidCallback? onClosing;

  /// Closing finished: take the sheet away.
  final VoidCallback? onClose;

  @override
  State<EntrySheet> createState() => EntrySheetState();
}

class EntrySheetState extends State<EntrySheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
    reverseDuration: const Duration(milliseconds: 200),
  );
  bool _closing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_in.status == AnimationStatus.dismissed && !_closing) {
      final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (reduced) {
        _in.value = 1;
      } else {
        _in.forward();
      }
    }
  }

  void close() {
    if (_closing) return;
    _closing = true;
    widget.onClosing?.call();
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduced) {
      _in.value = 0;
      widget.onClose?.call();
      return;
    }
    _in.reverse().whenCompleteOrCancel(() {
      if (mounted) widget.onClose?.call();
    });
  }

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sheet = widget.sheet;
    final width = sheet.photos.length > 1 ? 220.0 : 342.0;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return AnimatedBuilder(
      animation: _in,
      builder: (context, child) {
        final t = _closing
            ? RhythmCurves.easeOut.transform(_in.value)
            : RhythmCurves.easeSheet.transform(_in.value);
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: close,
                child: ColoredBox(
                  color: Color.fromRGBO(13, 13, 13, 0.32 * _in.value),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: FractionalTranslation(
                translation: Offset(0, 1 - t),
                child: child,
              ),
            ),
          ],
        );
      },
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: sheet.title,
        child: Container(
          padding: EdgeInsets.fromLTRB(24, 12, 24, 34 + bottom),
          decoration: const BoxDecoration(
            color: RhythmColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: [
              BoxShadow(
                color: Color(0x66000000),
                offset: Offset(0, -20),
                blurRadius: 50,
                spreadRadius: -24,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: RhythmColors.line,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              if (sheet.photos.isNotEmpty) ...[
                const SizedBox(height: 14),
                SizedBox(
                  height: 180 + 6 + 16 + 10,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(2, 4, 2, 6),
                    itemCount: sheet.photos.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, i) {
                      final photo = sheet.photos[i];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: width,
                            height: 180,
                            child: PhotoTile(
                              photo: photo.look,
                              radius: 18,
                              decodeWidth: width,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            photo.label,
                            style: const TextStyle(
                              fontFamily: RhythmType.family,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: RhythmColors.inkMuted,
                              fontFeatures: RhythmType.tabular,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Text(
                sheet.title,
                style: const TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 26,
                  height: 1.05,
                  fontWeight: FontWeight.w800,
                  color: RhythmColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                sheet.meta,
                style: const TextStyle(
                  fontFamily: RhythmType.family,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: RhythmColors.inkMuted,
                  fontFeatures: RhythmType.tabular,
                ),
              ),
              if (sheet.note.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  sheet.note,
                  style: const TextStyle(
                    fontFamily: RhythmType.family,
                    fontSize: 16,
                    height: 1.45,
                    fontWeight: FontWeight.w500,
                    color: RhythmColors.ink,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              RhythmButton(
                label: 'Done',
                size: RhythmButtonSize.lg,
                full: true,
                onPressed: close,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
