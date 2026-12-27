import 'package:flutter/material.dart';

import '../database_helper.dart';
import '../services/document_share.dart';
import '../theme/app_theme.dart';
import '../utils/money_input.dart';
import '../widgets/money_amount_field.dart';
import '../widgets/overflow_safe_dialog_actions.dart';

/// Shows the complete receipt history, including corrections, for one booking.
class BookingPaymentsDialog extends StatefulWidget {
  const BookingPaymentsDialog({super.key, required this.bookingId});

  final int bookingId;

  @override
  State<BookingPaymentsDialog> createState() => _BookingPaymentsDialogState();
}

class _BookingPaymentsDialogState extends State<BookingPaymentsDialog> {
  List<Map<String, dynamic>> _payments = [];
  List<Map<String, dynamic>> _refunds = [];
  Map<String, double>? _summary;
  String? _error;
  bool _busy = false;

  String _money(num value) => MoneyInput.format(value, withCurrency: true);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final helper = DatabaseHelper.instance;
      final rows = await helper.queryPaymentsForBooking(
        widget.bookingId,
        includeVoided: true,
      );
      final refunds = await helper.queryRefundsForBooking(widget.bookingId);
      final summary = await helper.queryPaymentSummary(widget.bookingId);
      if (!mounted) return;
      setState(() {
        _payments = rows;
        _refunds = refunds;
        _summary = summary;
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر تحميل سجل الدفعات.');
    }
  }

  Future<void> _voidPayment(Map<String, dynamic> payment) async {
    if (_busy) return;
    setState(() => _busy = true);
    var reasonText = '';
    final formKey = GlobalKey<FormState>();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('إلغاء دفعة خاطئة'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const StatusBadge.warning(label: 'تصحيح سجل دفعة'),
              const SizedBox(height: AppSpacing.md),
              const Text(
                'سيُحتفظ بالدفعة وسبب إلغائها في السجل. هذه العملية تصحح التسجيل ولا تنفذ استرداداً مالياً للعميل.',
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                onChanged: (value) => reasonText = value,
                maxLines: 3,
                minLines: 2,
                decoration: const InputDecoration(
                  labelText: 'سبب الإلغاء',
                  hintText: 'اكتب سبب تصحيح هذه الدفعة',
                ),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? 'اكتب سبب إلغاء الدفعة.'
                    : null,
              ),
            ],
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        actions: [
          overflowSafeDialogActions(
            children: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('رجوع'),
          ),
          FilledButton.icon(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, reasonText.trim());
              }
            },
            icon: const Icon(Icons.undo),
            label: const Text('تأكيد إلغاء الدفعة'),
          ),
            ],
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (reason == null) {
      setState(() => _busy = false);
      return;
    }
    try {
      await DatabaseHelper.instance.voidPayment(
        payment['id'] as int,
        reason: reason,
      );
      await _load();
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر إلغاء الدفعة. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareReceipt(Map<String, dynamic> payment) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await DocumentShare.sharePaymentReceipt(
        bookingId: widget.bookingId,
        paymentId: payment['id'] as int,
      );
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذر مشاركة الإيصال.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _isoDate(DateTime date) {
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  Future<void> _recordRefund({int? paymentId}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final amountController = TextEditingController();
    final reasonController = TextEditingController();
    DateTime refundedAt = DateTime.now();
    var saving = false;
    String? amountError;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          scrollable: true,
          title: const Text('تسجيل استرداد'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'الاسترداد يعيد مبلغاً للمستأجر ويُخصم من المقبوض. إلغاء الحجز لا ينشئ استرداداً تلقائياً.',
              ),
              const SizedBox(height: 12),
              MoneyAmountField(
                controller: amountController,
                labelText: 'قيمة الاسترداد (ر.س)',
                errorText: amountError,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final today = DateTime.now();
                  final todayDate = DateTime(today.year, today.month, today.day);
                  final date = await showDatePicker(
                    context: dialogContext,
                    initialDate: refundedAt.isAfter(todayDate)
                        ? todayDate
                        : refundedAt,
                    firstDate: DateTime(2020),
                    lastDate: todayDate,
                  );
                  if (!dialogContext.mounted) return;
                  if (date != null) setDialogState(() => refundedAt = date);
                },
                icon: const Icon(Icons.calendar_today, size: 18),
                label: Text('تاريخ الاسترداد: ${_isoDate(refundedAt)}'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: reasonController,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'سبب الاسترداد'),
              ),
            ],
          ),
          actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          actions: [
            overflowSafeDialogActions(
              children: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      applyMoneyFieldFormat(amountController);
                      final amountParsed = MoneyInput.parse(
                        amountController.text,
                      );
                      final reason = reasonController.text.trim();
                      if (!amountParsed.isValid) {
                        setDialogState(
                          () => amountError = amountParsed.error,
                        );
                        return;
                      }
                      final amount = amountParsed.riyals!;
                      if (reason.isEmpty) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          const SnackBar(
                            content: Text('سبب الاسترداد مطلوب.'),
                          ),
                        );
                        return;
                      }
                      setDialogState(() => saving = true);
                      try {
                        await DatabaseHelper.instance.insertRefund({
                          'booking_id': widget.bookingId,
                          if (paymentId != null) 'payment_id': paymentId,
                          'amount': amount,
                          'refunded_at': _isoDate(refundedAt),
                          'reason': reason,
                        });
                        if (dialogContext.mounted) {
                          Navigator.pop(dialogContext, true);
                        }
                      } on ArgumentError catch (error) {
                        if (!dialogContext.mounted) return;
                        setDialogState(() => saving = false);
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          SnackBar(
                            content: Text(
                              error.message?.toString() ??
                                  'تعذر تسجيل الاسترداد.',
                            ),
                          ),
                        );
                      } on StateError catch (error) {
                        if (!dialogContext.mounted) return;
                        setDialogState(() => saving = false);
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          SnackBar(content: Text(error.message)),
                        );
                      }
                    },
              child: const Text('حفظ الاسترداد'),
            ),
              ],
            ),
          ],
        ),
      ),
    );
    try {
      if (saved == true) await _load();
    } finally {
      amountController.dispose();
      reasonController.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final maxContentHeight =
        (media.size.height - media.padding.vertical - 168).clamp(280.0, 640.0);

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text('دفعات الحجز #${widget.bookingId}'),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: maxContentHeight,
        ),
        child: _summary == null && _error == null
              ? const SizedBox(
                  height: 96,
                  child: Center(child: CircularProgressIndicator()),
                )
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null) ...[
                        StatusBadge.error(label: _error!),
                        const SizedBox(height: AppSpacing.sm),
                      ],
                      if (_summary != null) ...[
                        _SummaryAmount(
                          label: 'المسدد',
                          value: _money(_summary!['paid']!),
                          foreground: context.colors.successText,
                          background: context.colors.successSurface,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        _SummaryAmount(
                          label: 'المسترد',
                          value: _money(_summary!['refunded'] ?? 0),
                          foreground: context.colors.errorText,
                          background: context.colors.warningSurface,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        _SummaryAmount(
                          label: 'المتبقي',
                          value: _money(_summary!['remaining']!),
                          foreground: _summary!['remaining']! > 0
                              ? context.colors.warningText
                              : context.colors.successText,
                          background: _summary!['remaining']! > 0
                              ? context.colors.warningSurface
                              : context.colors.successSurface,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        const Divider(),
                        const SizedBox(height: AppSpacing.sm),
                        if (_payments.isEmpty)
                          const StatusBadge.neutral(
                            label: 'لا توجد دفعات لهذا الحجز.',
                          ),
                        for (final payment in _payments) ...[
                          Card(
                            margin: EdgeInsets.zero,
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.sm),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _money(payment['amount'] as num),
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleMedium,
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      if (payment['status'] == 'voided')
                                        const StatusBadge.error(label: 'ملغاة')
                                      else
                                        const StatusBadge.success(
                                          label: 'مؤكدة',
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Align(
                                      alignment:
                                          AlignmentDirectional.centerEnd,
                                      child: Text(
                                        '${payment['paid_at']}',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodySmall,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    'طريقة الدفع: ${const {'cash': 'نقدي', 'transfer': 'تحويل بنكي', 'card': 'بطاقة'}[payment['method']] ?? payment['method']}',
                                  ),
                                  if ((payment['note'] ?? '')
                                      .toString()
                                      .isNotEmpty) ...[
                                    const SizedBox(height: AppSpacing.xs),
                                    Text('ملاحظة: ${payment['note']}'),
                                  ],
                                  if (payment['status'] == 'voided') ...[
                                    const SizedBox(height: AppSpacing.xs),
                                    Text(
                                      'السبب: ${payment['void_reason']}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: context.colors.errorText,
                                          ),
                                    ),
                                    Directionality(
                                      textDirection: TextDirection.ltr,
                                      child: Align(
                                        alignment:
                                            AlignmentDirectional.centerEnd,
                                        child: Text(
                                          'تاريخ الإلغاء: ${payment['voided_at']}',
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodySmall,
                                        ),
                                      ),
                                    ),
                                  ] else ...[
                                    const SizedBox(height: AppSpacing.xs),
                                    Align(
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: Wrap(
                                        spacing: 8,
                                        children: [
                                          TextButton.icon(
                                            onPressed: _busy
                                                ? null
                                                : () => _voidPayment(payment),
                                            icon: const Icon(Icons.undo),
                                            label: const Text('إلغاء الدفعة'),
                                            style: TextButton.styleFrom(
                                              foregroundColor:
                                                  context.colors.errorText,
                                            ),
                                          ),
                                          TextButton.icon(
                                            onPressed: _busy
                                                ? null
                                                : () => _recordRefund(
                                                    paymentId:
                                                        payment['id'] as int,
                                                  ),
                                            icon: const Icon(Icons.replay),
                                            label: const Text('استرداد'),
                                          ),
                                          TextButton.icon(
                                            onPressed: _busy
                                                ? null
                                                : () => _shareReceipt(payment),
                                            icon: const Icon(Icons.share_outlined),
                                            label: const Text('مشاركة الإيصال'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                        ],
                        const SizedBox(height: AppSpacing.sm),
                        const Divider(),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          'سجل الاسترداد',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        if (_refunds.isEmpty)
                          Text(
                            'لا توجد استردادات لهذا الحجز.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: context.colors.secondaryText),
                          ),
                        for (final refund in _refunds) ...[
                          Card(
                            margin: EdgeInsets.zero,
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.sm),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    _money(refund['amount'] as num),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                  Text('التاريخ: ${refund['refunded_at']}'),
                                  Text('السبب: ${refund['reason']}'),
                                  if (refund['payment_id'] != null)
                                    Text(
                                      'مرتبط بالدفعة #${refund['payment_id']}',
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                        ],
                        const SizedBox(height: AppSpacing.xs),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: FilledButton.icon(
                            onPressed: _busy ? null : () => _recordRefund(),
                            icon: const Icon(Icons.replay),
                            label: const Text('تسجيل استرداد'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('إغلاق'),
        ),
      ],
    );
  }
}

class _SummaryAmount extends StatelessWidget {
  const _SummaryAmount({
    required this.label,
    required this.value,
    required this.foreground,
    required this.background,
  });

  final String label;
  final String value;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.medium),
        border: Border.all(color: foreground.withValues(alpha: 0.35)),
      ),
      child: Text(
        '$label: $value',
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: foreground,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
