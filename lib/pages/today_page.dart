import 'package:flutter/material.dart';

import '../database_helper.dart';
import '../services/operations_task_service.dart';
import '../theme/app_theme.dart';
import '../utils/money_input.dart';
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
      final tasks = OperationsTaskService.calculate(
        bookings: bookings,
        payments: payments,
        refunds: refunds,
        depositEvents: depositEvents,
      );
      setState(() {
        _tasks = tasks;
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

  Future<void> _openTask(OperationsTask task) async {
    if (task.type == OperationsTaskType.pendingDeposit) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const DepositSettlementsPage(),
        ),
      );
    } else {
      await showDialog<void>(
        context: context,
        builder: (_) => BookingPaymentsDialog(bookingId: task.bookingId),
      );
    }
    if (!mounted) return;
    await _loadToday();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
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
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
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
                decoration: const BoxDecoration(
                  color: AppColors.selectedSurface,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.wb_sunny_outlined,
                  size: 36,
                  color: AppColors.primaryPressed,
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

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildSection('وصول اليوم', OperationsTaskType.arrivalToday),
        _buildSection('مغادرة اليوم', OperationsTaskType.departureToday),
        _buildSection('أرصدة مستحقة', OperationsTaskType.outstandingBalance),
        _buildSection(
          'تأمينات بانتظار التسوية',
          OperationsTaskType.pendingDeposit,
        ),
      ],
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
            Card(
              child: ListTile(
                title: Text(task.title),
                subtitle: Text(
                  '${MoneyInput.format(task.amount, fractionDigits: 0)} ريال',
                ),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => _openTask(task),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}
