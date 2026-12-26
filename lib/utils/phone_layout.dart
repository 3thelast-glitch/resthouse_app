import 'package:flutter/material.dart';

/// Phone layout applies below 600 logical pixels. Wider layouts stay intact.
bool isPhoneLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 600;

/// Bookings use the stacked compact layout below 900 logical pixels.
/// Dashboard and finance keep the 600 breakpoint.
bool isBookingsCompactLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 900;

/// Compact bookings content is centered and never wider than a phone column.
const double bookingsCompactMaxWidth = 600;

const tabularFigures = [FontFeature.tabularFigures()];

TextStyle tabularAmountStyle(TextStyle? base) {
  return (base ?? const TextStyle()).copyWith(fontFeatures: tabularFigures);
}
