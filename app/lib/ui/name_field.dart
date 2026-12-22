// A name edited in place, with no box around it (My rhythm's commitments and tasks).

import 'package:flutter/services.dart' show TextCapitalization, TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show InputBorder, InputDecoration, Material, MaterialType, TextField;

import '../core/routines.dart' show nameLength;
import '../theme/rhythm.dart';

/// A name edited in place: it saves when the keyboard's Done is pressed or focus leaves. An empty
/// name goes back to what it was.
class NameField extends StatefulWidget {
  const NameField({
    super.key,
    required this.name,
    required this.label,
    required this.style,
    this.autofocus = false,
    this.onDone,
  });

  final String name;
  final String label;
  final TextStyle style;

  /// Opens the keyboard at once with the name selected, to type over (a task just added).
  final bool autofocus;
  final ValueChanged<String>? onDone;

  @override
  State<NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<NameField> {
  late final _text = TextEditingController(text: widget.name);
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    if (widget.autofocus) {
      _text.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _text.text.length,
      );
    }
    _focus.addListener(() {
      if (!_focus.hasFocus) _done();
    });
  }

  @override
  void didUpdateWidget(NameField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && widget.name != _text.text) _text.text = widget.name;
  }

  void _done() {
    final name = _text.text.trim();
    if (name.isEmpty || name == widget.name) {
      _text.text = widget.name;
      return;
    }
    widget.onDone?.call(name);
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    child: Material(
      type: MaterialType.transparency,
      child: TextField(
        controller: _text,
        focusNode: _focus,
        autofocus: widget.autofocus,
        enabled: widget.onDone != null,
        maxLength: nameLength,
        style: widget.style,
        cursorColor: RhythmColors.accentText,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _focus.unfocus(),
        decoration: const InputDecoration(
          isCollapsed: true,
          border: InputBorder.none,
          counterText: '',
        ),
      ),
    ),
  );
}
