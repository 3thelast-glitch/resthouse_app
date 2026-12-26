import 'package:flutter/material.dart';

import '../utils/phone_input.dart';
import '../utils/phone_layout.dart';

void applyPhoneFieldFormat(
  TextEditingController controller, {
  bool required = true,
}) {
  final parsed = PhoneInput.parse(controller.text, required: required);
  if (parsed.canonical != null) {
    controller.text = PhoneInput.display(parsed.canonical);
  }
}

class PhoneField extends StatefulWidget {
  const PhoneField({
    super.key,
    required this.controller,
    required this.labelText,
    this.errorText,
    this.icon,
    this.validator,
    this.required = true,
    this.storedPhone,
  });

  final TextEditingController controller;
  final String labelText;
  final String? errorText;
  final IconData? icon;
  final FormFieldValidator<String>? validator;
  final bool required;
  final Object? storedPhone;

  @override
  State<PhoneField> createState() => _PhoneFieldState();
}

class _PhoneFieldState extends State<PhoneField> {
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
    applyPhoneFieldFormat(
      widget.controller,
      required: widget.required,
    );
  }

  @override
  Widget build(BuildContext context) {
    final field = TextFormField(
      controller: widget.controller,
      focusNode: _focusNode,
      keyboardType: TextInputType.phone,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.right,
      style: const TextStyle(fontFeatures: tabularFigures),
      validator:
          widget.validator ??
          (value) {
            if (widget.storedPhone != null &&
                PhoneInput.isUnchangedFromStored(value, widget.storedPhone)) {
              return null;
            }
            final parsed = PhoneInput.parse(value, required: widget.required);
            if (parsed.isEmpty) return null;
            return parsed.isValid ? null : PhoneInput.invalidMessage;
          },
      decoration: InputDecoration(
        labelText: widget.labelText,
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
