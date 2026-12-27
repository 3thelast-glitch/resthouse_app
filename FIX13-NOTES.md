# FIX 13 notes

Owner-approved resthouse_app V6 document redesign and statistics report. SQLite schema, backup format, and palette tokens were left unchanged. Rent and deposits stay separate: deducted deposits do not enter net cash, and held deposits stay a liability.

## Version

`pubspec.yaml` is now `1.0.5+6`. The sidebar string is `الإصدار 1.0.5`. README has no version line to update.

## Prototype access

The approved builders live in `../preview-dark/lib/services/document_samples_v2.dart` (`DocumentSamplesV2`, 64572 bytes). This sandbox can stat that file and `test/zz_docs_v2_test.dart`, but every read is denied (`EACCES` on the preview tree). The production layout follows the written FIX 13 spec: header logo from this repo’s `assets/icon/logo.png` (icon A, the house-and-key mark), IBM Plex Sans Arabic, teal chrome, and an amber deposit box. Phone, date, and amount values are painted in their own `TextDirection.ltr` widgets. Insight lines split digit runs into LTR fragments so a mixed Arabic sentence cannot reverse them the way the prototype footer reversed the phone.

The amber deposit copy used in production, because the prototype strings could not be copied verbatim:

- Title: `التأمين أمانة`
- Body: `مبلغ التأمين المحتجز أمانة للعميل، ولا يُعد إيراداً ولا يدخل في قيمة الإيجار أو المقبوض.`
- Disclaimer: `التأمين منفصل تماماً عن الإيجار: التحصيل والخصم والرد تُحسب في سجل التأمين وحده.`
- Stored-data line: `هذا المستند يعرض بيانات الحجز المسجّلة في التطبيق فقط.`
- Receipt extra: `هذا الإيصال يخص دفعة الإيجار فقط ولا يشمل مبلغ التأمين.`

## Stored fields the documents do not invent

| Document field | Stored? | Handling |
|---|---|---|
| Booking reference | `bookings.id` | Printed as the reference. |
| Booking created date | Not on `bookings`. Present on `audit_events` (`entity_type=booking`, `action=created`, `created_at`) when the event still exists. | Row is shown from that timestamp (local calendar day). The row is omitted when the event is missing. |
| Payment method | `payments.method` (`cash` / `transfer` / `card`) | Receipt shows نقدي / تحويل بنكي / بطاقة. The row is omitted when the stored value is empty. |
| Receipt number | `payments.id` | Printed as رقم الإيصال. |
| Rest-house phone or address | Not stored | No contact line is invented. Footer is the rest-house name and the page number, both direction-safe. |
| Amount in words | Computed | `AmountWords.tafqeet` from the stored payment amount. |

## Where each statistic is computed

All figures are in `lib/services/statistics_service.dart` (`StatisticsReportData.fromPeriod`). Finance loads the same live tables it already uses and passes them in, so the PDF matches the period on screen. `StatisticsReportData.fromDatabase` reads those tables directly for callers that do not already hold the rows.

A booking counts in the period when at least one occupied night falls in the selected months. Nights are `end_date - start_date`, with a same-day stay counted as one night, matching the confirmation document. Cancelled stays are excluded from active counts and occupancy.

| Statistic | Rule |
|---|---|
| Active bookings | Non-cancelled bookings with at least one night inside the period. |
| Occupied nights | Those nights, clipped to selected months. Nights before or after the period are dropped. |
| Occupancy % | `clipped nights / period days × 100`. Period days are the days in the selected months (June is 30, a full 2026 year is 365), not the calendar gap between the first and last selected month. Capped at 100. |
| Average booking value | Mean `total_price` of the active overlapping bookings. Rent only. |
| Monthly received | Confirmed payments minus refunds, by `paid_at` / `refunded_at`, months inside the period only. Voided payments are excluded. The last 12 month keys are kept if the list is longer. |
| Cancellations | Cancelled bookings that still have a clipped night in the period. Rate = `cancelled / (active + cancelled)`. Lost value is the sum of their `total_price`. |
| Top renters | Top 5 active overlapping bookings, grouped by canonical phone. Order: booking count descending, then total rent descending. Nights are clipped. Share is that renter’s booking count over active bookings. |
| Expenses | Sum by category for expenses whose `date` is in the period. Share is the category over the period expense total. |
| Deposits collected / deducted / refunded | Live (non-voided) deposit events whose `event_date` is in the period. |
| Deposits currently held | Current liability across all live events, not limited to the period. Same rule as the finance page. |
| Preset pill | `شهر` for one month, `3 أشهر` for three consecutive months, `6 أشهر` for six consecutive months, `سنة` for all twelve. Any other selection omits the pill and shows the range strip (`start — end` of the first and last selected month). |
| Insights | 3–5 templated bullets: occupancy, average booking value, cancellations, top renter when one exists, and either the largest expense category or the held-deposit trust line. |

## Files changed

- `pubspec.yaml` — `1.0.5+6`, and `assets/icon/logo.png` registered so PDFs can embed icon A.
- `lib/utils/amount_words.dart` (new)
- `lib/services/statistics_service.dart` (new)
- `lib/services/document_service.dart` — v2 confirmation, receipt, financial report, and statistics PDF builders.
- `lib/services/document_share.dart` — confirmation/receipt fields from stored rows; statistics share through the existing temp-file + `Share.shareXFiles` path.
- `lib/pages/finance_page.dart` — `تقرير الإحصائيات` beside `تصدير التقرير PDF`, same year and months.
- `lib/pages/main_shell.dart` — sidebar version.
- `test/amount_words_test.dart` (new)
- `test/statistics_service_test.dart` (new)
- `test/document_service_test.dart`
- `test/zz_docs_test.dart`
- `test/financial_report_export_test.dart`
- `test/widget_test.dart`
- `FIX13-NOTES.md`

## Incomplete / follow-up

- Tests and `flutter analyze` were not run in this sandbox because Flutter is unavailable. Eve runs the suite.
- The preview source could not be opened here, so spacing and the exact amber sentences may still differ from the approved sample PDFs. The accounting rules, fields, LTR isolation, logo, and statistics definitions follow this note.

## FIX 13b

Eve's visual QA of the FIX 13 PDFs found two layout failures. Confirmation, receipt, and the financial report were still the plain v1 key-value / bordered-table layouts. The statistics PDF was also that v1 table layout in this tree; the approved sample is the v2 editorial layout. The FIX 13 sandbox could not read the prototype (`EACCES` on `document_samples_v2.dart`), so the builders never received the owner-approved widgets.

### What changed

`PROTOTYPE-document_samples_v2.dart` is now readable in this repo. `lib/services/document_service.dart` ports `DocumentSamplesV2` onto the production data classes:

- Shared chrome: logo from `assets/icon/logo.png`, IBM Plex Sans Arabic (regular / medium / semi-bold / bold), two-tone amber+teal header rule, issue date, and the prototype footer with LTR page numbers.
- Confirmation: hero banner, check-in/out strip, guest card, rent ledger, amber deposit trust box, terms, signatures.
- Receipt: meta card, PAID seal, amount showcase with `AmountWords.tafqeet`, details grid, balance KPI tiles, signatures.
- Financial report: net-cash hero, KPI tiles, editorial bookings and cash tables, expense share bars, amber deposits section.
- Statistics: period strip and preset pills, KPI tiles with occupancy bar, monthly container bar chart, amber cancellations card, ranked top-renter rows, expense share bars, deposits section, insights box.

Layout uses containers, rows, tables, and the prototype occupancy `LinearProgressIndicator`. There are no rotations, no `Transform`s, and no decorative background shapes. Digit runs (phones, dates, amounts, percents) stay in LTR isolates.

FIX 13 stored-field handling is unchanged: `payments.method` maps to نقدي / تحويل بنكي / بطاقة; booking created date comes from `audit_events` when present and is omitted otherwise; `payments.id` is the receipt number; `bookings.id` is the reference. Rest-house phone and address are still not invented. `StatisticsReportData.fromPeriod` rules are unchanged. The finance-page statistics action is unchanged. Version stays `1.0.5+6`.

### Percent contract

`fromPeriod` stores `cancellationRate`, top-renter `share`, and expense `share` as fractions (`0.077`, `0.25`). `occupancyPercent` stays a 0–100 value (`clipped nights / period days × 100`). The statistics builder multiplies fractions by 100 for display, so `0.077` prints as `7.7%` and `0.25` prints as `25%`. Occupancy is shown from the 0–100 field and the progress bar uses `occupancyPercent / 100`.

`test/document_service_test.dart` seeds rows, builds statistics through `fromPeriod`, asserts those fraction values, asserts the formatted percents, and asserts the PDF builds. `test/zz_docs_test.dart` sample shares now use the same fraction contract so visual QA matches production.

### Files changed in 13b

- `lib/services/document_service.dart` — v2 builders ported from the prototype.
- `lib/services/document_share.dart` — receipt rent total and paid-to-date from stored booking and payment rows.
- `lib/services/statistics_service.dart` — comments documenting the fraction vs occupancy-percent contract. Computation rules unchanged.
- `test/document_service_test.dart` — fraction-contract PDF test.
- `test/zz_docs_test.dart` — sample data aligned with the fraction contract and stored receipt/confirmation fields.
- `FIX13-NOTES.md` — this section.

Tests and visual QA were not run here because Flutter is unavailable. Eve runs the suite.
