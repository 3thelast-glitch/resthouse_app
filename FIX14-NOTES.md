# FIX 14 notes

Owner phone QA of resthouse_app V6. Four items landed together: a dashboard shortcut into the renters directory, and three text-clipping defects. SQLite schema and backup format are unchanged.

## Version

`pubspec.yaml` is now `1.0.6+7`. The sidebar string is `الإصدار 1.0.6`. README has no version line to update.

## A. Dashboard renters card opens the renters list

**Root cause.** The KPI card `العملاء المسجلين` on `UltimateDashboardPage` was a static metric. It showed the renter count and did nothing on tap, so the owner could not jump from the dashboard to the directory.

**Fix.** The card is tappable. `MainShellPage` owns a destination callback: tapping the card selects the bookings tab and builds `BookingManagerPage` with `initialShowRentersTab: true`. That page opens on `قائمة المستأجرين` and, after load, scrolls the renters directory into view. Choosing الحجوزات from the sidebar or bottom bar still opens the bookings tab. If the dashboard is shown without the shell, the card pushes `BookingManagerPage` on the renters tab.

Each renter row already had the name. The subtitle now shows the displayed phone and `عدد الحجوزات` from the live `rental_count`.

`test/dashboard_renters_directory_test.dart` taps the dashboard card inside `MainShellPage` and asserts the renters list, name, phone, and booking count.

## B. Finance bar-chart month labels clipped

**Root cause.** The monthly comparison chart (`المقبوض والمصروفات`) painted Arabic month names in `SideTitleWidget`s with the default bottom `reservedSize` of 22 and no width constraint. On a 390 dp phone with twelve bars, names such as `ديسمبر` and `سبتمبر` overflowed the tile and were cut off at the axis.

**Fix.** Bottom titles reserve 42 px. Each label sits in a slot sized from the axis width and the number of visible months, then scales down inside a `FittedBox`. The chart box is 188 px tall so the extra axis room does not crush the bars.

`test/finance_chart_labels_test.dart` selects `السنة كاملة` at 390 dp and asserts all twelve month labels render without overflow.

## C. Pie legend text truncated

**Root cause.** `_buildPieLegend` used `TextOverflow.ellipsis` on a single line. Beside the pie, a 360 dp phone left too little width for `مصاريف تشغيلية أخرى: 100 ر.س`, so the amount was cut at the edge.

**Fix.** Legend lines wrap. Overflow ellipsis is gone. On phone layouts the pie sits above a full-width legend so each category row can use the card width.

The same test file seeds that category at 100 and asserts the full legend string at 360 dp with no overflow error.

## D. Bookings calendar last row hidden behind the action bar

**Root cause.** Compact bookings already scrolled, but the month grid (header, week strip, and up to six day rows) is taller than the viewport above the pinned `تسجيل حجز جديد` bar. The last week sat on the clip edge of the list, so the Gregorian numbers were covered by the bar. Bottom padding on the list was only 16 px.

**Fix.** The compact list keeps the pinned bar (still hidden while the keyboard is open) and uses 32 px bottom padding so the last day row can scroll fully into the area above the bar. Day cells carry stable keys for the visibility check.

`test/calendar_last_row_visible_test.dart` scrolls the last day of the focused month into view at 390×844 and at 844×390 and asserts that cell lies fully inside the list viewport and above the pinned bar.

## Files changed

- `pubspec.yaml`
- `lib/pages/main_shell.dart`
- `lib/pages/ultimate_dashboard_page.dart`
- `lib/pages/booking_manager_page.dart`
- `lib/pages/finance_page.dart`
- `test/widget_test.dart`
- `test/dashboard_renters_directory_test.dart` (new)
- `test/finance_chart_labels_test.dart` (new)
- `test/calendar_last_row_visible_test.dart` (new)
- `FIX14-NOTES.md`

## Incomplete / follow-up

Tests and `flutter analyze` were not run in this sandbox because Flutter is unavailable. Eve runs the suite.

## FIX 14b

Eve's suite run of FIX 14 left three failures: the dashboard renters landing test, and both size cases of the calendar last-row test. SQLite schema, backup format, and the dashboard test expectations are unchanged.

### Failure 1 — renters card lands on the tab, but the list stays below the fold

**Root cause.** Tapping `العملاء المسجلين` already selected الحجوزات and opened `BookingManagerPage` on `قائمة المستأجرين`. In the compact stacked layout the `ListView` still painted `calendarPanel` first and `directoryPanel` second. The month grid is taller than the phone viewport, so the directory header was not built until the owner scrolled, and `test/dashboard_renters_directory_test.dart` timed out waiting for `قائمة المستأجرين`.

**Fix.** In the compact layout, when `_showRentersTab` is active, `directoryPanel` is the first `ListView` child and `calendarPanel` follows it. The bookings tab keeps the previous order: calendar first, directory second. The wide side-by-side layout is unchanged. The dashboard test is unchanged.

### Failures 2 and 3 — last-day finder matched two cells

**Root cause.** `test/calendar_last_row_visible_test.dart` looked up `calendarDay-YYYY-MM-DD` across the whole tree and then called `getRect`, which requires one widget. The week strip keys its cells `weekStripDay-…`. The second `calendarDay-2026-12-31` match is the same date painted as an outside day on the neighbouring month page that `TableCalendar`'s `PageView` keeps alive. Both of those cells sit under the widget keyed `ValueKey('mainCalendar')`.

**Fix.** Both size cases now resolve the last day as a descendant of `mainCalendar`, and keep the cell whose box overlaps the visible main calendar so the neighbouring-month duplicate is ignored. The above-the-bar assertions are unchanged: the cell stays inside the compact list viewport and fully above `bookingsPinnedActionBar` at 390×844 and at 844×390.

### Files changed

- `lib/pages/booking_manager_page.dart`
- `test/calendar_last_row_visible_test.dart`
- `FIX14-NOTES.md`

### Incomplete / follow-up

Tests and `flutter analyze` were not run in this sandbox because Flutter is unavailable. Eve runs the suite.
