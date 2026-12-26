import 'package:flutter/material.dart';

import '../utils/money_input.dart';
import '../utils/phone_layout.dart';

void applyMoneyFieldFormat(
  TextEditingController controller, {
  bool allowZero = false,
  bool required = true,
}) {
  final formatted = MoneyInput.formatForField(
    controller.text,
    allowZero: allowZero,
    required: required,
  );
  if (formatted != null && formatted.isNotEmpty) {
    controller.text = formatted;
  }
}

class MoneyAmountField extends StatefulWidget {
  const MoneyAmountField({
    super.key,
    required this.controller,
    required this.labelText,
    this.helperText,
    this.errorText,
    this.icon,
    this.allowZero = false,
    this.required = true,
    this.onChanged,
  });

  final TextEditingController controller;
  final String labelText;
  final String? helperText;
  final String? errorText;
  final IconData? icon;
  final bool allowZero;
  final bool required;
  final ValueChanged<String>? onChanged;

  @override
  State<MoneyAmountField> createState() => _MoneyAmountFieldState();
}

class _MoneyAmountFieldState extends State<MoneyAmountField> {
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode()..addListener(_formatOnBlur);
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_formatOnBlur)
      ..dispose();
    super.dispose();
  }

  void _formatOnBlur() {
    if (_focusNode.hasFocus) return;
    applyMoneyFieldFormat(
      widget.controller,
      allowZero: widget.allowZero,
      required: widget.required,
    );
  }

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: widget.controller,
      focusNode: _focusNode,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.right,
      style: const TextStyle(fontFeatures: tabularFigures),
      onChanged: widget.onChanged,
      decoration: InputDecoration(
        labelText: widget.labelText,
        helperText: widget.helperText,
        helperMaxLines: 3,
        errorText: widget.errorText,
        errorMaxLines: 2,
      ),
    );

    if (widget.icon == null) return field;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(top: 12, end: 16),
          child: Icon(widget.icon),
        ),
        Expanded(child: field),
      ],
    );
  }
}
