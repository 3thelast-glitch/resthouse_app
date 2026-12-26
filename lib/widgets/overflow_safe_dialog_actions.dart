import 'package:flutter/material.dart';

/// Keeps dialog buttons end-aligned when they fit, and wraps them on narrow
/// widths such as 360px instead of overflowing the actions row.
Widget overflowSafeDialogActions({required List<Widget> children}) {
  return Wrap(
    alignment: WrapAlignment.end,
    spacing: 8,
    runSpacing: 8,
    children: children,
  );
}
