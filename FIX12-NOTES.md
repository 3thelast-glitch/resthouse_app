# FIX 12 notes

Owner-approved resthouse_app V5 daily-use bundle. SQLite schema and backup format were left unchanged. Light and dark palette tokens were not edited; overdue amounts reuse `AppPalette.expensesTerracotta`.

## Version

`pubspec.yaml` is now `1.0.4+5`. The sidebar string is `الإصدار 1.0.4`.

## Packages

Chosen for Flutter 3.35.7 / Dart 3.9.2, which this repo pins in CI:

- `pdf: ^3.12.0` — last stable line that still supports Dart 3.9. `pdf` 3.13+ requires Dart 3.12.
- `share_plus: ^12.0.2` — last stable line that supports Flutter 3.35 / Dart 3.9. `share_plus` 13 requires Dart 3.10 and Flutter 3.38.

`Share.shareXFiles` is the API used for sharing, as requested. In 12.0.2 that method is marked deprecated in favour of `SharePlus.instance.share`, and the call site ignores that deprecation so analyze stays clean.

This workspace has no Flutter SDK, so `pubspec.lock` was not regenerated here. Run `flutter pub get` before analyze/test.

## Settlement deep link

`DepositSettlementsPage` now takes an optional `bookingId`.

When Today opens a departure or pending-deposit row, it pushes `DepositSettlementsPage(bookingId: …)`. After load the page:

1. Looks up that booking and its held deposit.
2. If the booking is in the pending list, filters to that card.
3. If it is only in history, switches to the history tab and filters to that card.
4. If checkout is today, the booking is not yet in the ended-pending query, so the pending tab still shows a focused card built from the booking row.
5. Highlights the focused card with the selected-surface fill and primary border, then scrolls it into view.

Tapping the card still opens the existing deposit ledger.

## Files changed

- `pubspec.yaml`
- `lib/pages/today_page.dart`
- `lib/pages/deposit_settlement_page.dart`
- `lib/pages/booking_manager_page.dart`
- `lib/pages/booking_payments_dialog.dart`
- `lib/pages/ultimate_dashboard_page.dart`
- `lib/pages/main_shell.dart`
- `lib/services/operations_task_service.dart`
- `lib/services/document_service.dart` (new)
- `lib/services/document_share.dart` (new)
- `test/today_page_test.dart`
- `test/calendar_week_strip_test.dart` (new)
- `test/document_service_test.dart` (new)
- `test/widget_test.dart`
- `FIX12-NOTES.md`

## Behaviour summary

1. Today rows show the renter name. Arrival opens that booking, departure/pending deposit opens the settlement page focused on the booking, outstanding opens the payments dialog.
2. Overdue outstanding rows use the expense red token and a `متأخر` chip with the day count. The dashboard outstanding card adds `منها متأخر: X ر.س` when any overdue remainder exists.
3. Bookings calendar has a 7-day week strip above `TableCalendar` and a `شهر | أسبوع` toggle. The approved two-line Hijri/Gregorian header is unchanged.
4. `DocumentService` builds RTL Arabic PDFs with embedded IBM Plex Sans Arabic Regular and Bold. Booking cards/menus share a confirmation PDF; each confirmed payment can share a receipt PDF.
5. Version bump as above.

## Incomplete / follow-up

- Tests and `flutter analyze` were not run in this sandbox because Flutter is unavailable.
- `pubspec.lock` still needs `flutter pub get`.
- Share-sheet behaviour on device was not exercised here. `share_plus` documents file sharing as unsupported on Linux.
- Arrival “open booking” pushes `BookingManagerPage` with `openBookingId`, which selects the stay and opens the existing edit dialog.

## FIX 12b

Owner-requested detailed financial PDF report, added on top of the FIX 12 document pipeline. SQLite schema, backup format, and `FinancialSummaryService` definitions were left unchanged.

### Behaviour

- `buildFinancialReportPdf(FinancialReportData)` returns RTL Arabic PDF bytes using the embedded IBM Plex Sans Arabic Regular and Bold fonts, `Money.format` with `ر.س`, and `MultiPage`.
- The Finance page action `تصدير التقرير PDF` builds the report for the year and month filter currently on screen, then shares it through the existing `share_plus` path (`DocumentShare.sharePdfBytes`).
- Report order: header (`استراحة نوره`, `التقرير المالي`, period label, generation date); summary (bookings value, total received, refunds, net received, expenses, net cash, deposits currently held marked `أمانة • خارج الإيرادات`); period bookings; payments and refunds; expenses by category with a total; deposits collected / deducted / refunded / still held.
- Summary figures come from `FinancialSummaryService.calculate`. Collected and refunded deposit totals are summed on the report snapshot because the summary does not expose those two figures. Held deposits stay the current liability, matching the Finance page.
- An empty period still produces a valid PDF with zero summary amounts and `لا بيانات في هذه الفترة` on each empty section.
- Tables use flex column widths so they stay inside the A4 page. Amount cells use the bold face and a consistent `Money.format` alignment.

### Files changed

- `lib/services/document_service.dart`
- `lib/services/document_share.dart`
- `lib/pages/finance_page.dart`
- `test/document_service_test.dart`
- `test/financial_report_export_test.dart` (new)
- `FIX12-NOTES.md`

### Incomplete / follow-up

- Tests and `flutter analyze` were not run in this sandbox because Flutter is unavailable. Eve runs the suite.
- Share-sheet behaviour on device was not exercised here.

## FIX 12c

Eve reported 129 passed / 3 failed. Assertions were left unchanged. SQLite schema, backup format, and palette tokens were left unchanged.

### Failure 1 — grouped Today tasks missed the deposit section

The seeded ended booking still produces a pending-deposit task. `insertBooking` records a collected deposit event, `_heldDeposit` reports 300 held, and `_buildSection` still renders `تأمينات بانتظار التسوية` when that task exists. The same load path already showed arrival, departure, and outstanding for this seed.

FIX 12 made each Today card taller (renter name plus an action button) and added the departure group. The page body was a lazy `ListView`. On the default 800×600 widget-test surface the last group sat below the viewport and cache, so it was never built and `find.text('تأمينات بانتظار التسوية')` saw 0 widgets. The body is now a `SingleChildScrollView` with a `Column`, so every non-empty section is built and the existing `800 ر.س` / `300 ر.س` checks still apply.

### Failure 2 — overdue row test hung for 10 minutes

The overdue seed is valid: checkout four days ago, 900 unpaid, no deposit. Today already paints the terracotta amount and the late chip for that path.

The hang was in the test harness. The overdue case awaited `insertRenter` / `insertBooking` in the `testWidgets` fake-async zone, then entered `tester.runAsync`. SQLite work started in fake time can leave a transaction that never completes, which matches the 10-minute timeout rather than the 5-second `waitForText` cap. Those inserts now run inside the same `runAsync` block as the pump and assertions. The amount key, terracotta colour, and `overdueChip-<bookingId>` checks are unchanged.

### Failure 3 — month/week toggle finder matched too many calendars

`currentFormat()` located the calendar with `runtimeType.toString().startsWith('TableCalendar')`. `TableCalendar.build` returns a `TableCalendarBase`, whose type name also starts with `TableCalendar`, so `tester.widget` threw `Too many elements`. The week strip is a `Row` of day cells, not a second calendar. The main calendar is keyed `ValueKey('mainCalendar')`, and the test reads `calendarFormat` from that widget. The toggle still asserts `CalendarFormat.month` ↔ `CalendarFormat.week`.

### Files changed

- `lib/pages/today_page.dart`
- `lib/pages/booking_manager_page.dart`
- `test/today_page_test.dart`
- `test/calendar_week_strip_test.dart`
- `FIX12-NOTES.md`

### Incomplete / follow-up

- Tests and `flutter analyze` were not run in this sandbox because Flutter is unavailable. Eve re-runs the suite.

## FIX 12d

Owner accounting rule: the security deposit is always accounted separately from rent. In the financial report, charts, and tables, deposits and rent are never combined into one figure. A deposit may be collected, deducted, or refunded; its accounting stays its own. SQLite schema, backup format, and palette tokens were left unchanged.

### Rule applied

- `netCash` is now `netReceived - expenses` only.
- `deductedDeposits` stays its own exposed figure.
- `totalCashOnHand` was removed. It had no legitimate use: its only job was adding held deposits onto net cash.
- Held deposits remain a liability shown only as their own line, marked `أمانة • خارج الإيرادات`.

### Where the blending existed

1. `lib/services/financial_summary_service.dart`
   - Header comments defined deducted deposits as income in net cash, and defined `إجمالي النقد لديك = الصافي بعد المصروفات + تأمينات العملاء المحتجزة`.
   - `netCashMinor = netReceived + deductedDeposits - expenseTotal`.
   - `totalCashOnHand = netCashMinor + heldDeposits`.
2. `lib/pages/finance_page.dart`
   - Net caption said the net figure included deducted deposits (`المقبوض زائد خصومات التأمين ناقص المصروفات` and the refunds variant).
   - Deducted-deposit card caption said `ويدخل في صافي النقد`.
   - Combined cash line: `إجمالي النقد لديك = الصافي بعد المصروفات + تأمينات العملاء` and the numeric equation `_totalCashOnHand = _netCash + _totalSecurityDeposit`.
3. `lib/pages/ultimate_dashboard_page.dart`
   - Comment said net cash included deducted deposits. The KPI itself used `summary.netCash`, so the blended service figure was what the dashboard showed.
4. `lib/services/document_service.dart`
   - PDF summary used the blended `summary.netCash` and also listed held deposits in the rent summary block.
5. `README.md`
   - Documented that deducted deposits enter net cash, and that total cash on hand equals net cash plus held deposits.

Charts were already rent-only: dashboard and finance bar series use `monthlyNetReceived`, `monthlyExpenses`, and (when the cash-basis chip is off) `monthlyBookingsValue`. No deposit series was added or present.

### Behaviour after the fix

- Dashboard and Finance show `تأمينات مخصومة` as a separate tile/line when `deductedDeposits > 0`, next to the net figure and outside it. The net caption is rent-only (`المقبوض ناقص المصروفات`, or with refunds).
- Finance comparison adds a separate `تأمينات مخصومة` row when either period has deductions, so the comparison net stays rent-only.
- Held deposits stay on the existing quarantined `أمانة • خارج الإيرادات` line.
- PDF summary is rent-only: bookings value, total received, refunds, net received, expenses, net cash. Deposits appear only in their own section: collected / deducted / refunded / still held. There is no combined total in the document.

### Files changed

- `lib/services/financial_summary_service.dart`
- `lib/pages/finance_page.dart`
- `lib/pages/ultimate_dashboard_page.dart`
- `lib/services/document_service.dart`
- `README.md`
- `test/financial_summary_service_test.dart`
- `test/deposit_ledger_integrity_test.dart`
- `test/deposit_settlement_ui_test.dart`
- `test/document_service_test.dart`
- `test/deposit_accounting_ui_test.dart` (new)
- `FIX12-NOTES.md`

### Tests whose expectations changed

- `test/financial_summary_service_test.dart`
  - `خصم التأمين يدخل الصافي ولا يدخل المقبوض أو المحتجز` renamed to `خصم التأمين يُعرض مستقلاً ولا يدخل الصافي أو المقبوض أو المحتجز`. `netCash` is now `160` (`200 - 40`), not `240`. The `totalCashOnHand == 460` assertion was removed.
  - Added `مع خصم تأمين حاضر يبقى صافي النقد إيجاراً فقط ويُبلَّغ الخصم مستقلاً`: with an 80 deducted deposit present, `netCash` is `350` (`400 - 50`) and `deductedDeposits` is `80`.
- `test/deposit_ledger_integrity_test.dart`
  - `deducted deposit enters net cash in its period and held stays out of received` renamed to `deducted deposit stays out of net cash in its period and held stays out of received`. October `netCash` is now `-20` (`0 - 20`), not `50`. The `totalCashOnHand` assertion was replaced with `heldDeposits == 230`.
  - `cross-month deposit keeps deduction income once and reconciles cash` renamed to `cross-month deposit keeps deduction once and leaves net cash rent-only`. February `netCash` is now `0`, not `300`. All-period `netCash` is now `0`, not `300`. Both `totalCashOnHand` assertions were removed. `deductedDeposits` still reports `300`.
- `test/deposit_settlement_ui_test.dart`
  - `finance held card is quarantined and opens the settlement list` no longer expects the deducted-deposit card or the combined cash line on a seed with no deduction. It now expects `تأمينات مخصومة` and the combined cash equation to be absent, while the held `أمانة • خارج الإيرادات` line remains.
- `test/document_service_test.dart`
  - Seeded financial report now asserts `netCash == 450` (`650 - 200`), which excludes the 40 deducted deposit.
- `test/deposit_accounting_ui_test.dart` (new)
  - Dashboard and Finance each seed a 400 payment, 50 expense, and 80 deduction. The net card must show `350 ر.س` and must not show the blended `430 ر.س`. The separate `تأمينات مخصومة` card must show `80 ر.س`.

### Incomplete / follow-up

- Tests and `flutter analyze` were not run in this sandbox because Flutter is unavailable. Eve runs the suite.
