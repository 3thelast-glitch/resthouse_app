# FIX 11 notes

Owner-approved resthouse_app V4 package completion. Dark-mode work already in the tree was left in place.

## Booking value icon

`Icons.currency_exchange` — used for قيمة الحجوزات on both the dashboard and finance screens (KPI cards and finance comparison rows).

## Files changed

- `pubspec.yaml`
- `lib/utils/money.dart`
- `lib/pages/booking_manager_page.dart`
- `lib/pages/today_page.dart`
- `lib/pages/settings_page.dart`
- `lib/pages/ultimate_dashboard_page.dart`
- `lib/pages/finance_page.dart`
- `lib/pages/deposit_settlement_page.dart`
- `lib/pages/main_shell.dart`
- `lib/theme/app_theme.dart`
- `lib/services/theme_mode_controller.dart`
- `test/today_page_test.dart`
- `test/deposit_settlement_ui_test.dart`
- `test/widget_test.dart`
- `test/money_input_test.dart`
- `test/calendar_header_test.dart`
- `test/theme_mode_controller_test.dart`
- `test/dark_dashboard_test.dart`
- `FIX11-NOTES.md`

## FIX 11b correction

`Icons.currency_exchange` rendered a visible dollar glyph, which conflicts with the approved “no dollar sign in a riyal app” requirement. The booking-value icon on the dashboard KPI card and on both finance booking-value rows (KPI card and comparison row) is now `Icons.receipt_long_outlined`. The dark dashboard test assertion was updated to the new icon. Nothing else changed.
