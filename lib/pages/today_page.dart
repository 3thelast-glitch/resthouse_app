import 'package:flutter/material.dart';

import '../database_helper.dart';
import '../services/operations_task_service.dart';
import '../theme/app_theme.dart';
import '../utils/money.dart';
import '../utils/phone_input.dart';
import 'booking_manager_page.dart';
import 'booking_payments_dialog.dart';
import 'deposit_settlement_page.dart';

class TodayPage extends StatefulWidget {
  const TodayPage({super.key});

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  final _helper = DatabaseHelper.instance;
  bool _isLoaded = false;
  String? _loadError;
  List<OperationsTask> _tasks = [];
  Map<int, Map<String, dynamic>> _bookingsById = {};
  Map<String, String> _renterNames = {};

  @override
  void initState() {
    super.initState();
    _loadToday();
  }

  Future<void> _loadToday() async {
    if (mounted) {
      setState(() {
        _loadError = null;
        _isLoaded = false;
      });
    }
    try {
      final bookings = await _helper.queryAllBookings();
      if (!mounted) return;
      final payments = await _helper.queryAllPayments();
      if (!mounted) return;
      final refunds = await _helper.queryAllRefunds();
      if (!mounted) return;
      final depositEvents = await _helper.queryAllDepositEvents();
      if (!mounted) return;
      final renters = await _helper.queryAllRenters();
      if (!mounted) return;
      final tasks = OperationsTaskService.calculate(
        bookings: bookings,
        payments: payments,
        refunds: refunds,
        depositEvents: depositEvents,
      );
      setState(() {
        _tasks = tasks;
        _bookingsById = {
          for (final booking in bookings)
            if (booking['id'] is int) booking['id'] as int: booking,
        };
        _renterNames = {
          for (final renter in renters)
            renter['phone'].toString(): renter['full_name'].toString(),
        };
        _isLoaded = true;
        _loadError = null;
      });
    } catch (error) {
      debugPrint('TodayPage load failed: $error');
      if (!mounted) return;
      setState(() {
        _isLoaded = false;
        _loadError = 'تعذر تحميل البيانات';
      });
    }
  }

  List<OperationsTask> _tasksOf(OperationsTaskType type) =>
      _tasks.where((task) => task.type == type).toList();

  String _renterNameFor(OperationsTask task) {
    final booking = _bookingsById[task.bookingId];
    final phone = booking?['phone']?.toString();
    if (phone != null) {
      final exact = _renterNames[phone];
      if (exact != null && exact.trim().isNotEmpty) return exact;
      for (final entry in _renterNames.entries) {
        if (PhoneInput.sameNumber(entry.key, phone)) return entry.value;
      }
    }
    return 'مستأجر غير معروف';
  }

  Future<void> _openArrival(OperationsTask task) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('الحجز')),
          body: BookingManagerPage(openBookingId: task.bookingId),
        ),
      ),
    );
    if (!mounted) return;
    await _loadToday();
  }

  Future<void> _openSettlement(OperationsTask task) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DepositSettlementsPage(bookingId: task.bookingId),
      ),
    );
    if (!mounted) return;
    await _loadToday();
  }

  Future<void> _openPayment(OperationsTask task) async {
    await showDialog<void>(
      context: context,
      builder: (_) => BookingPaymentsDialog(bookingId: task.bookingId),
    );
    if (!mounted) return;
    await _loadToday();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.background,
      appBar: AppBar(title: const Text('اليوم')),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loadError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_loadError!),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _loadToday,
              child: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      );
    }
    if (!_isLoaded) {
      return Center(
        child: CircularProgressIndicator(color: context.colors.primary),
      );
    }
    if (_tasks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: context.colors.selectedSurface,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.wb_sunny_outlined,
                  size: 36,
                  color: context.colors.primaryPressed,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'لا مهام لليوم',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSection('وصول اليوم', OperationsTaskType.arrivalToday),
          _buildSection('مغادرة اليوم', OperationsTaskType.departureToday),
          _buildSection('أرصدة مستحقة', OperationsTaskType.outstandingBalance),
          _buildSection(
            'تأمينات بانتظار التسوية',
            OperationsTaskType.pendingDeposit,
          ),
        ],
      ),
    );
  }

  Widget _buildSection(String title, OperationsTaskType type) {
    final tasks = _tasksOf(type);
    if (tasks.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          for (final task in tasks) ...[
            _buildTaskCard(task),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildTaskCard(OperationsTask task) {
    final booking = _bookingsById[task.bookingId];
    final overdueDays = task.type == OperationsTaskType.outstandingBalance
        ? OperationsTaskService.daysPastCheckout(booking?['end_date'])
        : 0;
    final isOverdue = overdueDays >= 1;
    final amountColor = isOverdue
        ? context.colors.expensesTerracotta
        : context.colors.text;
    final action = _actionFor(task);

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _renterNameFor(task),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: context.colors.heading,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  Money.format(task.amount, withCurrency: true),
                  key: ValueKey('todayAmount-${task.id}'),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: amountColor,
                    fontWeight: isOverdue ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                if (isOverdue)
                  Container(
                    key: ValueKey('overdueChip-${task.bookingId}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: context.colors.errorSurface,
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                    ),
                    child: Text(
                      OperationsTaskService.overdueChipLabel(overdueDays),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: context.colors.expensesTerracotta,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton(
                key: ValueKey('todayAction-${task.id}'),
                onPressed: action.onPressed,
                child: Text(action.label),
              ),
            ),
          ],
        ),
      ),
    );
  }

  ({String label, VoidCallback onPressed}) _actionFor(OperationsTask task) {
    switch (task.type) {
      case OperationsTaskType.arrivalToday:
        return (label: 'فتح الحجز', onPressed: () => _openArrival(task));
      case OperationsTaskType.departureToday:
      case OperationsTaskType.pendingDeposit:
        return (label: 'تسوية التأمين', onPressed: () => _openSettlement(task));
      case OperationsTaskType.outstandingBalance:
        return (label: 'تسجيل دفعة', onPressed: () => _openPayment(task));
    }
  }
}
