import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

import '../utils/responsive.dart';

import 'package:fl_chart/fl_chart.dart';

import '../database_helper.dart';
import '../services/financial_summary_service.dart';
import '../services/operations_task_service.dart';
import '../utils/money.dart';
import '../utils/money_input.dart';
import '../utils/phone_input.dart';
import '../utils/phone_layout.dart';
import '../widgets/money_amount_field.dart';
import '../widgets/phone_field.dart';
import 'booking_manager_page.dart';
import 'deposit_settlement_page.dart';
import 'settings_page.dart';
import 'today_page.dart';

class UltimateDashboardPage extends StatefulWidget {
  const UltimateDashboardPage({super.key, this.onOpenRenters});

  /// Opens the bookings shell on the renters directory. When omitted, the
  /// dashboard pushes [BookingManagerPage] on the renters tab itself.
  final VoidCallback? onOpenRenters;

  @override
  State<UltimateDashboardPage> createState() => _UltimateDashboardPageState();
}

class DashboardActivity {
  final String type; // 'booking' or 'expense'
  final String title;
  final String date;
  final double amount;

  DashboardActivity({
    required this.type,
    required this.title,
    required this.date,
    required this.amount,
  });
}

class _UltimateDashboardPageState extends State<UltimateDashboardPage> {
  final dbHelper = DatabaseHelper.instance;
  double _bookingsValue = 0.0;
  double _received = 0.0;
  double _refundsTotal = 0.0;
  double _outstanding = 0.0;
  double _overdueOutstanding = 0.0;
  double _totalExpenses = 0.0;
  double _netCash = 0.0;
  double _deductedDeposits = 0.0;
  double _heldDeposits = 0.0;
  int _pendingDepositCount = 0;
  int _todayTaskCount = 0;
  DateTime? _lastBackupAt;
  int _bookingsSinceBackup = 0;
  int _bookingsCount = 0;
  int _rentersCount = 0;
  int _activeBookingsCount = 0;
  bool _hasRecordedData = false;
  bool _isLoading = true;
  String? _loadError;

  List<DashboardActivity> _recentActivities = [];
  List<String> _sortedMonths = [];
  Map<String, double> _monthlyRevenue = {};
  Map<String, double> _monthlyExpenses = {};

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      await _readDashboardData();
    } catch (_) {
      if (mounted) {
        setState(() => _loadError = 'تعذر تحميل بيانات لوحة التحكم.');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _readDashboardData() async {
    final bookings = await dbHelper.queryAllBookings();
    final expenses = await dbHelper.queryAllExpenses();
    final payments = await dbHelper.queryAllPayments();
    final refunds = await dbHelper.queryAllRefunds();
    final depositEvents = await dbHelper.queryAllDepositEvents();
    final renters = await dbHelper.queryAllRenters();
    final pendingDeposits = await dbHelper.queryEndedBookingsWithPendingDeposit();
    final freshness = await dbHelper.backupFreshness();
    final todayTasks = OperationsTaskService.calculate(
      bookings: bookings,
      payments: payments,
      refunds: refunds,
      depositEvents: depositEvents,
    );
    final summary = FinancialSummaryService.calculate(
      bookings: bookings,
      expenses: expenses,
      payments: payments,
      refunds: refunds,
      depositEvents: depositEvents,
    );
    final overdueOutstanding = OperationsTaskService.overdueOutstandingAmount(
      bookings: bookings,
      payments: payments,
      refunds: refunds,
    );

    // حساب الحجوزات النشطة (التي تنتهي اليوم أو مستقبلاً)
    final todayStr = DateTime.now().toString().split(' ')[0];
    int activeCount = 0;
    for (var b in bookings) {
      if (b['status'] == DatabaseHelper.statusConfirmed &&
          b['end_date'].toString().compareTo(todayStr) >= 0) {
        activeCount++;
      }
    }

    // تجميع الإحصائيات الشهرية للرسم البياني
    final mRevenue = summary.monthlyNetReceived;
    final mExpenses = summary.monthlyExpenses;

    List<String> months = {...mRevenue.keys, ...mExpenses.keys}.toList()
      ..sort();
    if (months.isEmpty) {
      final now = DateTime.now();
      months.add("${now.year}-${now.month.toString().padLeft(2, '0')}");
    }
    if (months.length > 5) {
      months = months.sublist(months.length - 5);
    }

    // تجميع الأنشطة الأخيرة
    final List<DashboardActivity> acts = [];
    for (var b in bookings) {
      final renter = renters.firstWhere(
        (r) => r['phone'] == b['phone'],
        orElse: () => {'full_name': 'مستأجر غير معروف'},
      );
      acts.add(
        DashboardActivity(
          type: 'booking',
          title: 'حجز جديد: ${renter['full_name']}',
          date: b['start_date'].toString(),
          amount: (b['total_price'] as num).toDouble(),
        ),
      );
    }
    for (var e in expenses) {
      acts.add(
        DashboardActivity(
          type: 'expense',
          title: 'مصروف: ${e['description']}',
          date: e['date'].toString(),
          amount: (e['amount'] as num).toDouble(),
        ),
      );
    }

    acts.sort((a, b) => b.date.compareTo(a.date));

    if (!mounted) return;
    setState(() {
      _bookingsValue = summary.bookingsValue;
      _received = summary.netReceived;
      _refundsTotal = summary.refundsTotal;
      _outstanding = summary.outstandingBalance;
      _overdueOutstanding = overdueOutstanding;
      _totalExpenses = summary.expenses;
      _netCash = summary.netCash;
      _deductedDeposits = summary.deductedDeposits;
      _heldDeposits = summary.heldDeposits;
      _pendingDepositCount = pendingDeposits.length;
      _todayTaskCount = todayTasks.length;
      _lastBackupAt = freshness.lastBackupAt;
      _bookingsSinceBackup = freshness.bookingsSinceBackup;
      _bookingsCount = bookings.length;
      _rentersCount = renters.length;
      _activeBookingsCount = activeCount;
      _hasRecordedData =
          bookings.isNotEmpty ||
          renters.isNotEmpty ||
          expenses.isNotEmpty ||
          payments.isNotEmpty ||
          refunds.isNotEmpty ||
          depositEvents.isNotEmpty;
      _sortedMonths = months;
      _monthlyRevenue = mRevenue;
      _monthlyExpenses = mExpenses;
      _recentActivities = acts.take(4).toList();
    });
  }

  void _showQuickAddRenter() {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text(
          'إضافة مستأجر سريع',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'الاسم الكامل'),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'الرجاء إدخال الاسم الكامل';
                  }
                  return null;
                },
              ),
              PhoneField(
                controller: phoneController,
                labelText: 'رقم الهاتف',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) {
                return;
              }
              applyPhoneFieldFormat(phoneController);
              final parsedPhone = PhoneInput.parse(phoneController.text);
              if (!parsedPhone.isValid) {
                return;
              }
              final phone = parsedPhone.canonical!;
              final existing = await dbHelper.queryAllRenters();
              Map<String, dynamic>? duplicate;
              for (final renter in existing) {
                if (PhoneInput.sameNumber(renter['phone'], phone)) {
                  duplicate = renter;
                  break;
                }
              }
              if (duplicate != null) {
                if (!dialogContext.mounted) return;
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  SnackBar(
                    content: Text(
                      'هذا الرقم مسجل باسم ${duplicate['full_name']}',
                    ),
                    backgroundColor: context.colors.errorText,
                  ),
                );
                return;
              }
              try {
                await dbHelper.insertRenter({
                  'full_name': nameController.text.trim(),
                  'phone': phone,
                  'notes': '',
                  'rating': 5,
                  'rental_count': 0,
                });
                await _loadDashboardData();
                if (!dialogContext.mounted) return;
                Navigator.pop(dialogContext);
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(content: Text('تمت إضافة المستأجر بنجاح')),
                );
              } catch (e) {
                if (!dialogContext.mounted) return;
                final message = e is DuplicateRenterPhoneException
                    ? e.message
                    : 'هذا الرقم مسجل باسم مستأجر آخر';
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  SnackBar(
                    content: Text(message),
                    backgroundColor: context.colors.errorText,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: context.colors.primary,
              foregroundColor: context.colors.onPrimary,
            ),
            child: const Text('إضافة'),
          ),
        ],
      ),
    );
  }

  void _showRenterWarningDialog(BuildContext context, String notes) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        backgroundColor: context.colors.errorSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: context.colors.errorText,
              size: 28,
            ),
            SizedBox(width: 8),
            Text(
              'تنبيه هام!',
              style: TextStyle(
                color: context.colors.errorText,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Text(
          'تنبيه: هذا العميل لديه ملاحظات سابقة:\n\n$notes',
          style: TextStyle(
            color: context.colors.errorText,
            fontSize: 16.sp(context),
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: context.colors.errorText,
              foregroundColor: context.colors.onError,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('فهمت ذلك'),
          ),
        ],
      ),
    );
  }

  void _showQuickAddBooking() async {
    final renters = await dbHelper.queryAllRenters();
    if (renters.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('الرجاء إضافة مستأجر أولاً قبل حجز الاستراحة'),
        ),
      );
      return;
    }

    if (!mounted) return;
    String? selectedPhone;
    String? selectedRenterNotes;
    DateTime? startDate = DateTime.now();
    DateTime? endDate = DateTime.now();
    final priceController = TextEditingController();
    final securityDepositController = TextEditingController();
    String? priceError;
    String? depositError;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          scrollable: true,
          title: const Text(
            'تسجيل حجز سريع',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  decoration: const InputDecoration(labelText: 'المستأجر'),
                  initialValue: selectedPhone,
                  items: renters.map((renter) {
                    return DropdownMenuItem<String>(
                      value: renter['phone'].toString(),
                      child: Text(
                        '${renter['full_name']} (${PhoneInput.display(renter['phone'])})',
                      ),
                    );
                  }).toList(),
                  onChanged: (value) {
                    String? notes;
                    if (value != null) {
                      final renter = renters.firstWhere(
                        (r) => r['phone'].toString() == value,
                      );
                      notes = renter['notes'] as String?;
                    }
                    setDialogState(() {
                      selectedPhone = value;
                      selectedRenterNotes =
                          (notes != null && notes.trim().isNotEmpty)
                          ? notes
                          : null;
                    });
                    if (selectedRenterNotes != null) {
                      _showRenterWarningDialog(
                        dialogContext,
                        selectedRenterNotes!,
                      );
                    }
                  },
                ),
                if (selectedRenterNotes != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: context.colors.errorSurface,
                      border: Border.all(color: context.colors.errorText),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.warning, color: context.colors.errorText),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'تنبيه: هذا العميل لديه ملاحظات سابقة: $selectedRenterNotes',
                            style: TextStyle(
                              color: context.colors.errorText,
                              fontWeight: FontWeight.bold,
                              fontSize: 12.sp(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () async {
                    final date = await showDatePicker(
                      context: dialogContext,
                      initialDate: startDate ?? DateTime.now(),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2050),
                    );
                    if (!dialogContext.mounted) return;
                    if (date != null) {
                      setDialogState(() {
                        startDate = date;
                        if (endDate == null || endDate!.isBefore(startDate!)) {
                          endDate = startDate;
                        }
                      });
                    }
                  },
                  child: Text('البداية: ${startDate.toString().split(' ')[0]}'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () async {
                    final initialDate =
                        (endDate != null &&
                            startDate != null &&
                            !endDate!.isBefore(startDate!))
                        ? endDate!
                        : (startDate ?? DateTime.now());
                    final firstDate = startDate ?? DateTime(2020);

                    final date = await showDatePicker(
                      context: dialogContext,
                      initialDate: initialDate,
                      firstDate: firstDate,
                      lastDate: DateTime(2050),
                    );
                    if (!dialogContext.mounted) return;
                    if (date != null) {
                      setDialogState(() {
                        endDate = date;
                      });
                    }
                  },
                  child: Text('النهاية: ${endDate.toString().split(' ')[0]}'),
                ),
                MoneyAmountField(
                  controller: priceController,
                  labelText: 'سعر الحجز (ر.س)',
                  errorText: priceError,
                ),
                MoneyAmountField(
                  controller: securityDepositController,
                  labelText: 'قيمة التأمين (ر.س)',
                  helperText: 'التأمين يُرد للعميل بعد الخروج، وهو غير العربون',
                  allowZero: true,
                  required: false,
                  errorText: depositError,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () async {
                applyMoneyFieldFormat(priceController);
                applyMoneyFieldFormat(
                  securityDepositController,
                  allowZero: true,
                  required: false,
                );
                final priceParsed = MoneyInput.parse(priceController.text);
                final depositParsed = MoneyInput.parse(
                  securityDepositController.text,
                  required: false,
                  allowZero: true,
                );
                if (!priceParsed.isValid || !depositParsed.isValid) {
                  setDialogState(() {
                    priceError = priceParsed.error;
                    depositError = depositParsed.error;
                  });
                  return;
                }
                final price = priceParsed.riyals!;
                final securityDeposit = depositParsed.riyals ?? 0.0;
                if (selectedPhone == null ||
                    startDate == null ||
                    endDate == null) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(content: Text('الرجاء التحقق من المدخلات')),
                  );
                  return;
                }

                // فحص تعارض المواعيد
                final conflict = await dbHelper.hasBookingConflict(
                  startDate!.toString().split(' ')[0],
                  endDate!.toString().split(' ')[0],
                );
                if (conflict) {
                  if (!dialogContext.mounted) return;
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    SnackBar(
                      content: Text(
                        'عذراً، الاستراحة محجوزة بالفعل في هذه الفترة!',
                      ),
                      backgroundColor: context.colors.errorText,
                    ),
                  );
                  return;
                }

                try {
                  await dbHelper.insertBooking({
                    'phone': selectedPhone,
                    'start_date': startDate!.toString().split(' ')[0],
                    'end_date': endDate!.toString().split(' ')[0],
                    'total_price': price,
                    'security_deposit': securityDeposit,
                    'status': DatabaseHelper.statusConfirmed,
                  });
                  await _loadDashboardData();
                  if (!dialogContext.mounted) return;
                  Navigator.pop(dialogContext);
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(content: Text('تمت إضافة الحجز بنجاح')),
                  );
                } on StateError catch (error) {
                  if (!dialogContext.mounted) return;
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    SnackBar(
                      content: Text(error.message),
                      backgroundColor: context.colors.errorText,
                    ),
                  );
                } on ArgumentError catch (error) {
                  if (!dialogContext.mounted) return;
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    SnackBar(
                      content: Text(
                        error.message?.toString() ?? 'بيانات الحجز غير صالحة.',
                      ),
                      backgroundColor: context.colors.errorText,
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: context.colors.primary,
                foregroundColor: context.colors.onPrimary,
              ),
              child: const Text('حفظ الحجز'),
            ),
          ],
        ),
      ),
    );
  }

  void _showQuickAddExpense() {
    final descController = TextEditingController();
    final amountController = TextEditingController();
    String? amountError;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
        scrollable: true,
        title: const Text(
          'تسجيل مصروف سريع',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: descController,
              decoration: const InputDecoration(labelText: 'وصف المصروف'),
            ),
            MoneyAmountField(
              controller: amountController,
              labelText: 'المبلغ',
              errorText: amountError,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () async {
              final desc = descController.text.trim();
              applyMoneyFieldFormat(amountController);
              final amountParsed = MoneyInput.parse(amountController.text);

              if (desc.isEmpty) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  SnackBar(
                    content: Text('الرجاء إدخال وصف للمصروف'),
                    backgroundColor: context.colors.errorText,
                  ),
                );
                return;
              }
              if (!amountParsed.isValid) {
                setDialogState(() => amountError = amountParsed.error);
                return;
              }
              final amount = amountParsed.riyals!;

              await dbHelper.insertExpense({
                'description': desc,
                'amount': amount,
                'date': DateTime.now().toString().split(' ')[0],
              });
              await _loadDashboardData();
              if (!dialogContext.mounted) return;
              Navigator.pop(dialogContext);
              ScaffoldMessenger.of(dialogContext).showSnackBar(
                const SnackBar(content: Text('تم تسجيل المصروف بنجاح')),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: context.colors.primary,
              foregroundColor: context.colors.onPrimary,
            ),
            child: const Text('حفظ'),
          ),
        ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadError != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_loadError!),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _loadDashboardData,
                child: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      );
    }
    // صافي النقد من المحرك المالي: صافي المقبوض ناقص المصروفات فقط.

    return Scaffold(
      backgroundColor: context.colors.background,
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // أزرار العمليات السريعة: صف مرن على الشاشات الواسعة،
              // وعمود بعرض كامل على الهواتف أو عند تكبير النص.
              LayoutBuilder(
                builder: (context, constraints) {
                  final isLargeText =
                      MediaQuery.textScalerOf(context).scale(14) >= 20;
                  final stackActions =
                      constraints.maxWidth < 520 || isLargeText;

                  Widget actionContent(IconData icon, String label) {
                    if (stackActions) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 20),
                          const SizedBox(height: 4),
                          Text(label, textAlign: TextAlign.center),
                        ],
                      );
                    }
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 18),
                        const SizedBox(width: 8),
                        Text(label),
                      ],
                    );
                  }

                  final actions = <Widget>[
                    ElevatedButton(
                      onPressed: _showQuickAddBooking,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.colors.primary,
                        foregroundColor: context.colors.onPrimary,
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: actionContent(Icons.add, 'تسجيل حجز سريع'),
                    ),
                    OutlinedButton(
                      onPressed: _showQuickAddExpense,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.colors.primaryPressed,
                        side: BorderSide(color: context.colors.fieldBorder),
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: actionContent(Icons.money, 'تسجيل مصروف سريع'),
                    ),
                    OutlinedButton(
                      onPressed: _showQuickAddRenter,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.colors.primaryPressed,
                        side: BorderSide(color: context.colors.fieldBorder),
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: actionContent(
                        Icons.person_add_outlined,
                        'عميل جديد',
                      ),
                    ),
                  ];

                  if (stackActions) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (
                          var index = 0;
                          index < actions.length;
                          index++
                        ) ...[
                          if (index > 0) const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: actions[index],
                          ),
                        ],
                      ],
                    );
                  }

                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.end,
                    children: actions,
                  );
                },
              ),
              const SizedBox(height: 16),
              if (_shouldShowBackupWarning) ...[
                _buildBackupWarningBanner(),
                const SizedBox(height: 12),
              ],
              _buildTodayTasksCard(),
              const SizedBox(height: 16),

              if (!_hasRecordedData)
                _buildDashboardEmptyState()
              else ...[
                _buildDashboardKpis(),
                if (isPhoneLayout(context)) ...[
                  const SizedBox(height: 12),
                  _buildHeldDepositBanner(),
                ],
                const SizedBox(height: 24),

                // القسم السفلي: الرسم البياني ثم الأنشطة على الهاتف، وجنبًا إلى جنب على العرض الأوسع
                if (isPhoneLayout(context))
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildDashboardChartCard(),
                      const SizedBox(height: 16),
                      _buildDashboardActivitiesCard(),
                    ],
                  )
                else
                  Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // الرسم البياني (المقبوض والمصروفات شهرياً)
                    Expanded(
                      flex: 3,
                      child: Card(
                        color: context.colors.surface,
                        elevation: 1,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'المقبوض والمصروفات (آخر 5 أشهر)',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15.sp(context),
                                  color: context.colors.heading,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 16,
                                runSpacing: 4,
                                children: [
                                  _buildLegendIndicator(
                                    context.colors.chartReceived,
                                    'المقبوض',
                                  ),
                                  _buildLegendIndicator(
                                    context.colors.chartExpenses,
                                    'المصروفات',
                                  ),
                                ],
                              ),
                              const SizedBox(height: 24),
                              SizedBox(
                                height: 250,
                                child: BarChart(
                                  BarChartData(
                                    barGroups: _buildBarChartGroups(),
                                    barTouchData: context.colors.isDark
                                        ? BarTouchData(
                                            enabled: true,
                                            touchTooltipData:
                                                BarTouchTooltipData(
                                              getTooltipColor: (_) => context
                                                  .colors.chartTooltip,
                                            ),
                                          )
                                        : const BarTouchData(enabled: true),
                                    titlesData: FlTitlesData(
                                      topTitles: const AxisTitles(
                                        sideTitles: SideTitles(
                                          showTitles: false,
                                        ),
                                      ),
                                      rightTitles: const AxisTitles(
                                        sideTitles: SideTitles(
                                          showTitles: false,
                                        ),
                                      ),
                                    leftTitles: AxisTitles(
                                      sideTitles: context.colors.isDark
                                          ? SideTitles(
                                              showTitles: true,
                                              reservedSize: 40,
                                              getTitlesWidget: (value, meta) {
                                                return SideTitleWidget(
                                                  meta: meta,
                                                  child: Text(
                                                    meta.formattedValue,
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      color: context
                                                          .colors.chartAxis,
                                                    ),
                                                  ),
                                                );
                                              },
                                            )
                                          : const SideTitles(
                                              showTitles: true,
                                              reservedSize: 40,
                                            ),
                                    ),
                                    bottomTitles: AxisTitles(
                                      sideTitles: SideTitles(
                                        showTitles: true,
                                        getTitlesWidget:
                                            _getBottomTitlesWidget,
                                      ),
                                    ),
                                  ),
                                  borderData: FlBorderData(show: false),
                                  gridData: context.colors.isDark
                                      ? FlGridData(
                                          show: true,
                                          drawVerticalLine: false,
                                          getDrawingHorizontalLine: (value) =>
                                              FlLine(
                                            color: context.colors.chartGrid,
                                            strokeWidth: 1,
                                          ),
                                        )
                                      : const FlGridData(
                                          show: true,
                                          drawVerticalLine: false,
                                        ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    // قائمة الأنشطة الأخيرة
                    Expanded(
                      flex: 2,
                      child: Card(
                        color: context.colors.surface,
                        elevation: 1,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'الأنشطة والعمليات الأخيرة',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15.sp(context),
                                  color: context.colors.heading,
                                ),
                              ),
                              const SizedBox(height: 16),
                              _buildActivitiesList(),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _pairRow(Widget left, Widget right) {
    if (isLargeTextScale(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          left,
          const SizedBox(height: 12),
          right,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        const SizedBox(width: 12),
        Expanded(child: right),
      ],
    );
  }

  bool get _shouldShowBackupWarning {
    if (_bookingsCount < 1 && _lastBackupAt == null) return false;
    if (_lastBackupAt == null) return _bookingsCount >= 1;
    final age = DateTime.now().toUtc().difference(_lastBackupAt!.toUtc());
    return age > const Duration(days: 7) || _bookingsSinceBackup >= 5;
  }

  Widget _buildTodayTasksCard() {
    final subtitle = _todayTaskCount == 0
        ? 'لا مهام اليوم'
        : '$_todayTaskCount';
    return Material(
      color: context.colors.surface,
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.card),
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const TodayPage()),
          );
          if (!mounted) return;
          await _loadDashboardData();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: context.colors.divider),
          ),
          child: Row(
            children: [
              Icon(Icons.today_outlined, color: context.colors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'مهام اليوم',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: context.colors.heading,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(color: context.colors.secondaryText),
                    ),
                  ],
                ),
              ),
              DisclosureChevron(color: context.colors.secondaryText),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBackupWarningBanner() {
    final message = _lastBackupAt == null
        ? 'لا توجد نسخة احتياطية بعد — صدّر نسخة من الإعدادات'
        : 'النسخة الاحتياطية قديمة — صدّر نسخة جديدة من الإعدادات';
    return Material(
      color: context.colors.warningSurface,
      borderRadius: BorderRadius.circular(AppRadius.tile),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.tile),
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SettingsPage(
                onDatabaseRestored: () {
                  _loadDashboardData();
                },
              ),
            ),
          );
          if (!mounted) return;
          await _loadDashboardData();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(
                Icons.warning_amber_outlined,
                color: context.colors.warningText,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    color: context.colors.warningText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDashboardKpis() {
    final netCard = _buildMetricCard(
      title: 'الصافي بعد المصروفات',
      value: Money.format(_netCash, withCurrency: true),
      icon: Icons.account_balance_wallet,
      color: context.colors.netTeal,
    );
    final deductedDepositsCard = _deductedDeposits > 0
        ? _buildMetricCard(
            title: 'تأمينات مخصومة',
            value: Money.format(_deductedDeposits, withCurrency: true),
            icon: Icons.remove_circle_outline,
            color: context.colors.primary,
            subtitle: 'خارج إيراد الإيجار والصافي',
          )
        : null;
    final receivedCard = _buildMetricCard(
      title: 'المقبوض',
      value: Money.format(_received, withCurrency: true),
      icon: Icons.payments_outlined,
      color: context.colors.receivedEmerald,
    );
    final outstandingCard = _buildMetricCard(
      title: 'المتبقي على المستأجرين',
      value: Money.format(_outstanding, withCurrency: true),
      icon: Icons.pending_actions,
      color: context.colors.outstandingOchre,
      backgroundColor: context.colors.outstandingBackground,
      subtitle: _overdueOutstanding > 0
          ? 'منها متأخر: ${Money.format(_overdueOutstanding, withCurrency: true)}'
          : null,
      subtitleColor: context.colors.expensesTerracotta,
    );
    final bookingsValueCard = _buildMetricCard(
      title: 'قيمة الحجوزات',
      value: Money.format(_bookingsValue, withCurrency: true),
      icon: Icons.receipt_long_outlined,
      color: context.colors.bookingsSlate,
    );
    final expensesCard = _buildMetricCard(
      title: 'المصروفات',
      value: Money.format(_totalExpenses, withCurrency: true),
      icon: Icons.payment,
      color: context.colors.expensesTerracotta,
    );
    final refundsCard = _buildMetricCard(
      title: 'المسترد',
      value: Money.format(_refundsTotal, withCurrency: true),
      icon: Icons.undo,
      color: context.colors.errorText,
    );
    final countCards = [
      _buildMetricCard(
        title: 'عدد الحجوزات الكلي',
        value: '$_bookingsCount حجز',
        icon: Icons.calendar_month,
        color: context.colors.indigoAccent,
      ),
      _buildMetricCard(
        title: 'الحجوزات النشطة حالياً',
        value: '$_activeBookingsCount حجز نشط',
        icon: Icons.timer,
        color: context.colors.warningText,
      ),
      _buildMetricCard(
        title: 'العملاء المسجلين',
        value: '$_rentersCount مستأجر',
        icon: Icons.people,
        color: context.colors.secondaryText,
        cardKey: const ValueKey('dashboardRentersCard'),
        onTap: _openRentersDirectory,
      ),
    ];

    if (isPhoneLayout(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          netCard,
          if (deductedDepositsCard != null) ...[
            const SizedBox(height: 12),
            deductedDepositsCard,
          ],
          const SizedBox(height: 12),
          _pairRow(receivedCard, outstandingCard),
          const SizedBox(height: 12),
          _pairRow(bookingsValueCard, expensesCard),
          const SizedBox(height: 12),
          refundsCard,
          const SizedBox(height: 12),
          _pairRow(countCards[0], countCards[1]),
          const SizedBox(height: 12),
          countCards[2],
        ],
      );
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(child: netCard),
            const SizedBox(width: 12),
            Expanded(child: receivedCard),
            const SizedBox(width: 12),
            Expanded(child: outstandingCard),
          ],
        ),
        if (deductedDepositsCard != null) ...[
          const SizedBox(height: 12),
          deductedDepositsCard,
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: bookingsValueCard),
            const SizedBox(width: 12),
            Expanded(child: expensesCard),
            const SizedBox(width: 12),
            Expanded(child: refundsCard),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: countCards[0]),
            const SizedBox(width: 12),
            Expanded(child: countCards[1]),
            const SizedBox(width: 12),
            Expanded(child: countCards[2]),
          ],
        ),
      ],
    );
  }

  Widget _buildHeldDepositBanner() {
    return Material(
      color: context.colors.warningSurface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const DepositSettlementsPage(),
            ),
          );
          if (!mounted) return;
          await _loadDashboardData();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.security_outlined, color: context.colors.warningText),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'أمانة • خارج الإيرادات',
                      style: TextStyle(
                        color: context.colors.warningText,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'تأمينات العملاء لديك: ${Money.format(_heldDeposits, withCurrency: true)}',
                      style: tabularAmountStyle(
                        TextStyle(
                          color: context.colors.text,
                          fontWeight: FontWeight.bold,
                          fontSize: 13.sp(context),
                        ),
                      ),
                    ),
                    if (_pendingDepositCount > 0)
                      Text(
                        'بانتظار التسوية: $_pendingDepositCount',
                        style: TextStyle(
                          color: context.colors.warningText,
                          fontSize: 12.sp(context),
                        ),
                      ),
                  ],
                ),
              ),
              DisclosureChevron(color: context.colors.warningText),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDashboardChartCard() {
    return Card(
      color: context.colors.surface,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'المقبوض والمصروفات (آخر 5 أشهر)',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15.sp(context),
                color: context.colors.heading,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                _buildLegendIndicator(context.colors.chartReceived, 'المقبوض'),
                _buildLegendIndicator(context.colors.chartExpenses, 'المصروفات'),
              ],
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 250,
              child: BarChart(
                BarChartData(
                  barGroups: _buildBarChartGroups(),
                  barTouchData: context.colors.isDark
                      ? BarTouchData(
                          enabled: true,
                          touchTooltipData: BarTouchTooltipData(
                            getTooltipColor: (_) =>
                                context.colors.chartTooltip,
                          ),
                        )
                      : const BarTouchData(enabled: true),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: context.colors.isDark
                          ? SideTitles(
                              showTitles: true,
                              reservedSize: 48,
                              getTitlesWidget: (value, meta) {
                                return SideTitleWidget(
                                  meta: meta,
                                  child: Text(
                                    meta.formattedValue,
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: context.colors.chartAxis,
                                    ),
                                  ),
                                );
                              },
                            )
                          : const SideTitles(
                              showTitles: true,
                              reservedSize: 48,
                            ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: _getBottomTitlesWidget,
                      ),
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  gridData: context.colors.isDark
                      ? FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          getDrawingHorizontalLine: (value) => FlLine(
                            color: context.colors.chartGrid,
                            strokeWidth: 1,
                          ),
                        )
                      : const FlGridData(
                          show: true,
                          drawVerticalLine: false,
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDashboardActivitiesCard() {
    return Card(
      color: context.colors.surface,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'الأنشطة والعمليات الأخيرة',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15.sp(context),
                color: context.colors.heading,
              ),
            ),
            const SizedBox(height: 16),
            _buildActivitiesList(),
          ],
        ),
      ),
    );
  }

  Widget _buildDashboardEmptyState() {
    return Card(
      color: context.colors.surface,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 48),
        child: Column(
          children: [
            Icon(
              Icons.space_dashboard_outlined,
              size: 52,
              color: context.colors.primary,
            ),
            const SizedBox(height: 16),
            Text(
              'لا توجد بيانات لعرض لوحة التحكم بعد',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18.sp(context),
                color: context.colors.heading,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'ابدأ بإضافة مستأجر أو تسجيل حجز أو مصروف. ستظهر التقارير والأرقام تلقائيًا بعد إدخال بياناتك الفعلية.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.colors.secondaryText,
                height: 1.5,
                fontSize: 13.sp(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openRentersDirectory() async {
    final openRenters = widget.onOpenRenters;
    if (openRenters != null) {
      openRenters();
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('قائمة المستأجرين')),
          body: const BookingManagerPage(initialShowRentersTab: true),
        ),
      ),
    );
    if (!mounted) return;
    await _loadDashboardData();
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    Color? backgroundColor,
    String? subtitle,
    Color? subtitleColor,
    Key? cardKey,
    VoidCallback? onTap,
  }) {
    final valueText = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        value,
        style: tabularAmountStyle(
          TextStyle(
            fontSize: 15.sp(context),
            fontWeight: FontWeight.bold,
            color: context.colors.text,
          ),
        ),
      ),
    );
    final titleText = Text(
      title,
      style: TextStyle(
        color: context.colors.secondaryText,
        fontSize: 11.sp(context),
        fontWeight: FontWeight.bold,
      ),
    );
    final iconAvatar = CircleAvatar(
      backgroundColor: color.withValues(alpha: 0.1),
      foregroundColor: color,
      radius: 20,
      child: Icon(icon, size: 20),
    );

    final resolvedBackground = backgroundColor ?? context.colors.surface;
    final outstandingCard =
        resolvedBackground == context.colors.outstandingBackground;
    final content = Padding(
      padding: const EdgeInsets.all(16.0),
      child: isPhoneLayout(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                iconAvatar,
                const SizedBox(height: 8),
                titleText,
                const SizedBox(height: 4),
                valueText,
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: tabularAmountStyle(
                      TextStyle(
                        fontSize: 11.sp(context),
                        fontWeight: FontWeight.w700,
                        color: subtitleColor ?? context.colors.expensesTerracotta,
                      ),
                    ),
                  ),
                ],
              ],
            )
          : Row(
              children: [
                iconAvatar,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      titleText,
                      const SizedBox(height: 4),
                      valueText,
                      if (subtitle != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: tabularAmountStyle(
                            TextStyle(
                              fontSize: 11.sp(context),
                              fontWeight: FontWeight.w700,
                              color:
                                  subtitleColor ??
                                  context.colors.expensesTerracotta,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );

    return Card(
      key: cardKey,
      color: resolvedBackground,
      elevation: 1,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(
          color: outstandingCard
              ? context.colors.outstandingBorder
              : context.colors.divider,
        ),
      ),
      child: onTap == null
          ? content
          : InkWell(
              onTap: onTap,
              child: content,
            ),
    );
  }

  Widget _buildLegendIndicator(Color color, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(
            fontSize: 12.sp(context),
            color: context.colors.secondaryText,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  List<BarChartGroupData> _buildBarChartGroups() {
    final List<BarChartGroupData> groups = [];
    for (int i = 0; i < _sortedMonths.length; i++) {
      final month = _sortedMonths[i];
      final rev = _monthlyRevenue[month] ?? 0.0;
      final exp = _monthlyExpenses[month] ?? 0.0;

      groups.add(
        BarChartGroupData(
          x: i,
          barRods: [
            BarChartRodData(
              toY: rev,
              color: context.colors.chartReceived,
              width: 10,
              borderRadius: BorderRadius.circular(2),
            ),
            BarChartRodData(
              toY: exp,
              color: context.colors.chartExpenses,
              width: 10,
              borderRadius: BorderRadius.circular(2),
            ),
          ],
        ),
      );
    }
    return groups;
  }

  Widget _getBottomTitlesWidget(double value, TitleMeta meta) {
    int index = value.toInt();
    if (index >= 0 && index < _sortedMonths.length) {
      final monthStr = _sortedMonths[index];
      final parts = monthStr.split('-');
      if (parts.length > 1) {
        return SideTitleWidget(
          meta: meta,
          child: Text(
            '${parts[1]}/${parts[0].substring(2)}',
            style: TextStyle(
              fontSize: 10.sp(context),
              fontWeight: FontWeight.bold,
              color: context.colors.secondaryText,
            ),
          ),
        );
      }
      return SideTitleWidget(meta: meta, child: Text(monthStr));
    }
    return SideTitleWidget(meta: meta, child: const Text(''));
  }

  Widget _buildActivitiesList() {
    if (_recentActivities.isEmpty) {
      return SizedBox(
        height: 180,
        child: Center(
          child: Text(
            'لا توجد أنشطة مسجلة بعد',
            style: TextStyle(color: context.colors.secondaryText),
          ),
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _recentActivities.length,
      separatorBuilder: (context, index) =>
          Divider(height: 12, color: context.colors.background),
      itemBuilder: (context, index) {
        final act = _recentActivities[index];
        final isBooking = act.type == 'booking';

        return Row(
          children: [
            CircleAvatar(
              backgroundColor: isBooking
                  ? context.colors.activityBookingSurface
                  : context.colors.activityExpenseSurface,
              foregroundColor: isBooking
                  ? context.colors.chartReceived
                  : context.colors.chartExpenses,
              radius: 18,
              child: Icon(
                isBooking ? Icons.vpn_key_outlined : Icons.receipt_long,
                size: 16,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    act.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.sp(context),
                      color: context.colors.heading,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    act.date,
                    style: TextStyle(
                      fontSize: 10.sp(context),
                      color: context.colors.secondaryText,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                isBooking
                    ? '+${Money.format(act.amount)}'
                    : '-${Money.format(act.amount)}',
                textAlign: TextAlign.end,
                style: tabularAmountStyle(
                  TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.sp(context),
                    color: isBooking
                        ? context.colors.chartReceived
                        : context.colors.chartExpenses,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
