import 'package:flutter/material.dart';

import '../database_helper.dart';
import '../theme/app_theme.dart';
import '../utils/money.dart';
import '../utils/money_input.dart';
import '../utils/phone_layout.dart';
import '../widgets/money_amount_field.dart';

String arabicDayAge(int days) {
  if (days <= 0) return 'منذ اليوم';
  if (days == 1) return 'منذ يوم';
  if (days == 2) return 'منذ يومين';
  if (days >= 3 && days <= 10) return 'منذ $days أيام';
  return 'منذ $days يوماً';
}

int daysSinceCheckout(Object? endDate, {DateTime? now}) {
  final parsed = DateTime.tryParse(endDate?.toString() ?? '');
  if (parsed == null) return 0;
  final today = now ?? DateTime.now();
  final checkout = DateTime(parsed.year, parsed.month, parsed.day);
  final current = DateTime(today.year, today.month, today.day);
  return current.difference(checkout).inDays;
}

/// Lists ended bookings whose deposit is still held, without a blocking modal queue.
class DepositSettlementsPage extends StatefulWidget {
  const DepositSettlementsPage({super.key, this.bookingId});

  /// When set, the list focuses that booking's settlement card.
  final int? bookingId;

  @override
  State<DepositSettlementsPage> createState() => _DepositSettlementsPageState();
}

class _DepositSettlementsPageState extends State<DepositSettlementsPage> {
  final _helper = DatabaseHelper.instance;
  final _focusedCardKey = GlobalKey();
  bool _showHistory = false;
  List<Map<String, dynamic>> _pending = [];
  List<Map<String, dynamic>> _history = [];
  Map<String, String> _renterNames = {};
  Map<String, dynamic>? _focusedBooking;
  bool _loading = true;
  String? _error;
  bool _didScrollToFocus = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final pending = await _helper.queryEndedBookingsWithPendingDeposit();
      if (!mounted) return;
      final history = await _helper.queryBookingsWithDepositHistory();
      if (!mounted) return;
      final renters = await _helper.queryAllRenters();
      if (!mounted) return;
      Map<String, dynamic>? focused;
      final focusId = widget.bookingId;
      if (focusId != null) {
        final bookings = await _helper.queryAllBookings();
        if (!mounted) return;
        for (final booking in bookings) {
          if (booking['id'] == focusId) {
            final summary = await _helper.queryDepositSummary(focusId);
            if (!mounted) return;
            focused = {
              ...booking,
              'held_deposit': summary['held'] ?? 0,
            };
            break;
          }
        }
      }
      final inPending = pending.any((row) => row['id'] == focusId);
      final inHistory = history.any((row) => row['id'] == focusId);
      setState(() {
        _pending = pending;
        _history = history;
        _focusedBooking = focused;
        _renterNames = {
          for (final renter in renters)
            renter['phone'].toString(): renter['full_name'].toString(),
        };
        if (focusId != null && !inPending && inHistory) {
          _showHistory = true;
        }
        _loading = false;
        _error = null;
      });
      _scheduleScrollToFocus();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذر تحميل تأمينات بانتظار التسوية.';
      });
    }
  }

  void _scheduleScrollToFocus() {
    if (widget.bookingId == null || _didScrollToFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _focusedCardKey.currentContext;
      if (target == null) return;
      _didScrollToFocus = true;
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 250),
        alignment: 0.1,
      );
    });
  }

  List<Map<String, dynamic>> _visibleBookings({
    required List<Map<String, dynamic>> bookings,
    required bool pending,
  }) {
    final focusId = widget.bookingId;
    if (focusId == null) return bookings;
    final matched = bookings.where((row) => row['id'] == focusId).toList();
    if (matched.isNotEmpty) return matched;
    if (!pending && _showHistory) return matched;
    if (pending && !_showHistory && _focusedBooking != null) {
      return [_focusedBooking!];
    }
    return matched;
  }

  Future<void> _openLedger(int bookingId) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DepositLedgerPage(bookingId: bookingId),
      ),
    );
    await _load();
  }

  Widget _bookingTile(Map<String, dynamic> booking, {required bool pending}) {
    final name =
        _renterNames[booking['phone']?.toString()] ?? 'مستأجر غير معروف';
    final held = booking['held_deposit'] ?? booking['security_deposit'];
    final age = arabicDayAge(daysSinceCheckout(booking['end_date']));
    final amountStyle = tabularAmountStyle(
      Theme.of(context).textTheme.bodyMedium,
    );
    final focused = widget.bookingId != null && booking['id'] == widget.bookingId;
    return Card(
      key: focused ? _focusedCardKey : ValueKey('settlementCard-${booking['id']}'),
      margin: EdgeInsets.zero,
      color: focused ? context.colors.selectedSurface : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: focused
            ? BorderSide(color: context.colors.primary, width: 2)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openLedger(booking['id'] as int),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'مبلغ التأمين: ${Money.format((booking['security_deposit'] as num?) ?? 0, withCurrency: true)}',
                      style: amountStyle,
                    ),
                    if (pending)
                      Text(
                        'المحتجز: ${Money.format((held as num?) ?? 0, withCurrency: true)}',
                        style: amountStyle,
                      ),
                    Text('من ${booking['start_date']} إلى ${booking['end_date']}'),
                    if (pending) Text(age),
                    if (!pending) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: context.colors.successSurface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text('مسوّى • سجل التأمين'),
                      ),
                    ],
                  ],
                ),
              ),
              const DisclosureChevron(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list({
    required List<Map<String, dynamic>> bookings,
    required String emptyText,
    required bool pending,
  }) {
    final visible = _visibleBookings(bookings: bookings, pending: pending);
    if (visible.isEmpty) {
      return Center(child: Text(emptyText));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: visible.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) =>
          _bookingTile(visible[index], pending: pending),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تأمينات بانتظار التسوية')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: SizedBox(
              height: (48 * MediaQuery.textScalerOf(context).scale(1)).clamp(
                48,
                88,
              ),
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment<bool>(
                    value: false,
                    label: Text('معلقة'),
                  ),
                  ButtonSegment<bool>(
                    value: true,
                    label: Text('السجل'),
                  ),
                ],
                selected: {_showHistory},
                onSelectionChanged: (selection) {
                  setState(() => _showHistory = selection.first);
                },
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(child: Text(_error!))
                : _showHistory
                ? _list(
                    bookings: _history,
                    emptyText: 'لا يوجد سجل تأمين بعد.',
                    pending: false,
                  )
                : _list(
                    bookings: _pending,
                    emptyText: 'لا توجد تأمينات بانتظار التسوية.',
                    pending: true,
                  ),
          ),
        ],
      ),
    );
  }
}

class DepositLedgerPage extends StatefulWidget {
  const DepositLedgerPage({super.key, required this.bookingId});

  final int bookingId;

  @override
  State<DepositLedgerPage> createState() => _DepositLedgerPageState();
}

class _DepositLedgerPageState extends State<DepositLedgerPage> {
  final _helper = DatabaseHelper.instance;
  Map<String, dynamic>? _booking;
  Map<String, double>? _summary;
  List<Map<String, dynamic>> _events = [];
  bool _busy = false;
  String? _error;

  static const _reasonChips = ['تلفيات', 'تنظيف إضافي', 'مفقودات'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bookings = await _helper.queryAllBookings();
      if (!mounted) return;
      final booking = bookings.cast<Map<String, dynamic>?>().firstWhere(
        (row) => row?['id'] == widget.bookingId,
        orElse: () => null,
      );
      final summary = await _helper.queryDepositSummary(widget.bookingId);
      if (!mounted) return;
      final events = await _helper.queryDepositEventsForBooking(
        widget.bookingId,
      );
      if (!mounted) return;
      setState(() {
        _booking = booking;
        _summary = summary;
        _events = events;
        _error = booking == null ? 'الحجز غير موجود.' : null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر تحميل سجل التأمين.');
    }
  }

  String _money(num value) => Money.format(value, withCurrency: true);

  String _typeLabel(String? type) {
    switch (type) {
      case DatabaseHelper.depositCollected:
        return 'مبلغ التأمين';
      case DatabaseHelper.depositEventDeducted:
        return 'خصم من التأمين';
      case DatabaseHelper.depositEventRefunded:
        return 'رد التأمين';
      default:
        return type ?? '';
    }
  }

  Future<bool> _confirmNoTransfer({
    required String title,
    required String message,
    required String confirmLabel,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _settle({required bool deduct}) async {
    if (_busy || _summary == null) return;
    final held = _summary!['held'] ?? 0;
    if (held <= 0) return;
    final amountController = TextEditingController(
      text: deduct ? '' : MoneyInput.format(held),
    );
    final reasonController = TextEditingController();
    String? amountError;
    String? reasonError;
    DateTime eventDate = DateTime.now();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final parsedPreview = MoneyInput.parse(amountController.text);
          final previewAmount = parsedPreview.riyals;
          final preview =
              deduct &&
                  previewAmount != null &&
                  previewAmount > 0 &&
                  previewAmount <= held + 0.0001
              ? 'سيُخصم ${_money(previewAmount)}، ويتبقى للعميل ${_money(held - previewAmount)}'
              : null;
          return AlertDialog(
            scrollable: true,
            title: Text(deduct ? 'خصم من التأمين' : 'رد التأمين'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('المحتجز: ${_money(held)}'),
                const SizedBox(height: 12),
                MoneyAmountField(
                  controller: amountController,
                  labelText: deduct ? 'مبلغ الخصم (ر.س)' : 'مبلغ الرد (ر.س)',
                  errorText: amountError,
                  onChanged: (_) => setDialogState(() {}),
                ),
                if (preview != null) ...[
                  const SizedBox(height: 8),
                  Text(preview),
                ],
                if (deduct) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final chip in _reasonChips)
                        ActionChip(
                          label: Text(chip),
                          onPressed: () {
                            reasonController.text = chip;
                            setDialogState(() => reasonError = null);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: reasonController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: 'سبب الخصم',
                      errorText: reasonError,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final today = DateTime.now();
                    final todayDate = DateTime(
                      today.year,
                      today.month,
                      today.day,
                    );
                    final date = await showDatePicker(
                      context: dialogContext,
                      initialDate: eventDate.isAfter(todayDate)
                          ? todayDate
                          : eventDate,
                      firstDate: DateTime(2020),
                      lastDate: todayDate,
                    );
                    if (!dialogContext.mounted) return;
                    if (date != null) setDialogState(() => eventDate = date);
                  },
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text(
                    'التاريخ: ${eventDate.year.toString().padLeft(4, '0')}-'
                    '${eventDate.month.toString().padLeft(2, '0')}-'
                    '${eventDate.day.toString().padLeft(2, '0')}',
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () async {
                  applyMoneyFieldFormat(amountController);
                  final parsedAmount = MoneyInput.parse(amountController.text);
                  final parsed = parsedAmount.riyals;
                  final reason = reasonController.text.trim();
                  var hasError = false;
                  if (!parsedAmount.isValid) {
                    amountError = parsedAmount.error;
                    hasError = true;
                  } else if (parsed! > held + 0.0001) {
                    amountError =
                        'المبلغ أكبر من المحتجز. المتبقي ${_money(held)}.';
                    hasError = true;
                  } else {
                    amountError = null;
                  }
                  if (deduct && reason.isEmpty) {
                    reasonError = 'سبب الخصم مطلوب.';
                    hasError = true;
                  } else {
                    reasonError = null;
                  }
                  if (hasError) {
                    setDialogState(() {});
                    return;
                  }
                  if (!deduct) {
                    final confirmed = await _confirmNoTransfer(
                      title: 'رد التأمين',
                      message:
                          'هل سلّمت المبلغ للعميل؟ التطبيق يسجل العملية فقط ولا يحوّل المبلغ.',
                      confirmLabel: 'تسجيل الرد',
                    );
                    if (!confirmed) return;
                  }
                  try {
                    await _helper.insertDepositEvent({
                      'booking_id': widget.bookingId,
                      'type': deduct
                          ? DatabaseHelper.depositEventDeducted
                          : DatabaseHelper.depositEventRefunded,
                      'amount': parsedAmount.riyals!,
                      'event_date':
                          '${eventDate.year.toString().padLeft(4, '0')}-'
                          '${eventDate.month.toString().padLeft(2, '0')}-'
                          '${eventDate.day.toString().padLeft(2, '0')}',
                      'reason': deduct ? reason : 'رد التأمين',
                    });
                    if (deduct) {
                      final remaining = await _helper.queryDepositSummary(
                        widget.bookingId,
                      );
                      final leftover = remaining['held'] ?? 0;
                      if (leftover > 0 && dialogContext.mounted) {
                        final refundRest = await showDialog<bool>(
                          context: dialogContext,
                          builder: (confirmContext) => AlertDialog(
                            title: const Text('رد المتبقي من التأمين'),
                            content: Text(
                              'المحتجز بعد الخصم: ${_money(leftover)}. هل سلّمت المبلغ للعميل؟ التطبيق يسجل العملية فقط ولا يحوّل المبلغ.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.pop(confirmContext, false),
                                child: const Text('لاحقاً'),
                              ),
                              FilledButton(
                                onPressed: () =>
                                    Navigator.pop(confirmContext, true),
                                child: const Text('رد التأمين'),
                              ),
                            ],
                          ),
                        );
                        if (refundRest == true) {
                          await _helper.insertDepositEvent({
                            'booking_id': widget.bookingId,
                            'type': DatabaseHelper.depositEventRefunded,
                            'amount': leftover,
                            'event_date':
                                '${eventDate.year.toString().padLeft(4, '0')}-'
                                '${eventDate.month.toString().padLeft(2, '0')}-'
                                '${eventDate.day.toString().padLeft(2, '0')}',
                            'reason': 'رد المتبقي من التأمين',
                          });
                        }
                      }
                    }
                    if (dialogContext.mounted) {
                      Navigator.pop(dialogContext, true);
                    }
                  } on ArgumentError catch (error) {
                    if (!dialogContext.mounted) return;
                    setDialogState(() {
                      amountError =
                          error.message?.toString() ?? 'تعذر حفظ حركة التأمين.';
                    });
                  }
                },
                child: const Text('حفظ'),
              ),
            ],
          );
        },
      ),
    );
    amountController.dispose();
    reasonController.dispose();
    if (saved == true) await _load();
  }

  Future<void> _voidEvent(Map<String, dynamic> event) async {
    if (_busy) return;
    var reasonText = '';
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تراجع عن التسجيل'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'التطبيق يسجل التراجع فقط ولا يحوّل أي مبلغ.',
            ),
            const SizedBox(height: 12),
            TextField(
              onChanged: (value) => reasonText = value,
              decoration: const InputDecoration(labelText: 'سبب التراجع'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () {
              if (reasonText.trim().isEmpty) return;
              Navigator.pop(dialogContext, reasonText.trim());
            },
            child: const Text('تأكيد التراجع'),
          ),
        ],
      ),
    );
    if (reason == null) return;
    setState(() => _busy = true);
    try {
      await _helper.voidDepositEvent(event['id'] as int, reason: reason);
      await _load();
    } on ArgumentError catch (error) {
      if (mounted) {
        setState(() => _error = error.message?.toString());
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    return Scaffold(
      appBar: AppBar(title: const Text('سجل التأمين')),
      body: summary == null && _error == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_error != null) Text(_error!),
                if (_booking != null)
                  Text(
                    'مبلغ التأمين: ${_money((_booking!['security_deposit'] as num?) ?? 0)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                if (summary != null) ...[
                  const SizedBox(height: 8),
                  Text('المحتجز: ${_money(summary['held'] ?? 0)}'),
                  Text('خصم من التأمين: ${_money(summary['deducted'] ?? 0)}'),
                  Text('رد التأمين: ${_money(summary['refunded'] ?? 0)}'),
                  const SizedBox(height: 12),
                  Builder(
                    builder: (context) {
                      final deductButton = FilledButton(
                        onPressed: (summary['held'] ?? 0) > 0
                            ? () => _settle(deduct: true)
                            : null,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(40, 40),
                        ),
                        child: const Text(
                          'خصم من التأمين',
                          textAlign: TextAlign.center,
                        ),
                      );
                      final refundButton = OutlinedButton(
                        onPressed: (summary['held'] ?? 0) > 0
                            ? () => _settle(deduct: false)
                            : null,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(40, 40),
                        ),
                        child: const Text(
                          'رد التأمين',
                          textAlign: TextAlign.center,
                        ),
                      );
                      final stackButtons =
                          isPhoneLayout(context) &&
                          MediaQuery.textScalerOf(context).scale(1) >= 1.5;
                      if (stackButtons) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            deductButton,
                            const SizedBox(height: 8),
                            refundButton,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: deductButton),
                          const SizedBox(width: 8),
                          Expanded(child: refundButton),
                        ],
                      );
                    },
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  'سجل التأمين',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (_events.isEmpty) const Text('لا توجد حركات تأمين.'),
                for (final event in _events)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '${_typeLabel(event['type']?.toString())}: ${_money(event['amount'] as num)}',
                            style: tabularAmountStyle(
                              Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            [
                              'التاريخ: ${event['event_date']}',
                              if ((event['reason'] ?? '').toString().isNotEmpty)
                                'السبب: ${event['reason']}',
                              if ((event['voided'] ?? 0) == 1)
                                'ملغاة: ${event['void_reason']}',
                            ].join('\n'),
                          ),
                          if ((event['voided'] ?? 0) == 1) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: context.colors.neutralSurface,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text('ملغاة'),
                            ),
                          ] else
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => _voidEvent(event),
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(40, 40),
                                ),
                                child: const Text('تراجع عن التسجيل'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
