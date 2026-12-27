import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/responsive.dart';
import 'package:fl_chart/fl_chart.dart';
import '../database_helper.dart';
import '../services/document_service.dart';
import '../services/document_share.dart';
import '../services/financial_summary_service.dart';
import '../services/statistics_service.dart';
import '../utils/money.dart';
import '../utils/money_input.dart';
import '../utils/phone_layout.dart';
import '../widgets/money_amount_field.dart';
import 'deposit_settlement_page.dart';

/// In-memory finance year selection for the current app session.
/// MainShell recreates FinancePage on tab changes, so instance state alone
/// cannot keep the chosen years after leaving and re-entering the page.
class _FinanceYearSession {
  static bool _initialized = false;
  static int selectedYear = DateTime.now().year;
  static int comparisonYear = DateTime.now().year;
  static int compMonthYear = DateTime.now().year;
  static int compYear1 = DateTime.now().year;
  static int compYear2 = DateTime.now().year;

  static void ensureInitialized() {
    if (_initialized) return;
    final year = DateTime.now().year;
    selectedYear = year;
    comparisonYear = year;
    compMonthYear = year;
    compYear1 = year;
    compYear2 = year;
    _initialized = true;
  }

  static void resetForTesting() {
    _initialized = false;
  }
}

class FinancePage extends StatefulWidget {
  const FinancePage({super.key});

  @visibleForTesting
  static void resetRememberedYearsForTesting() {
    _FinancePageState.resetRememberedYearsForTesting();
  }

  @override
  State<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends State<FinancePage> {
  @visibleForTesting
  static void resetRememberedYearsForTesting() {
    _FinanceYearSession.resetForTesting();
  }

  final dbHelper = DatabaseHelper.instance;
  double _bookingsValue = 0.0;
  double _pendingBookingsValue = 0.0;
  double _received = 0.0;
  double _refundsTotal = 0.0;
  double _outstanding = 0.0;
  double _pendingOutstanding = 0.0;
  double _outstandingAllPeriods = 0.0;
  double _netCash = 0.0;
  double _totalSecurityDeposit = 0.0;
  double _deductedDeposits = 0.0;
  int _pendingDepositCount = 0;
  double _totalExpenses = 0.0;
  List<Map<String, dynamic>> _expenses = []; // Filtered expenses
  List<Map<String, dynamic>> _filteredBookings = []; // Filtered bookings
  List<Map<String, dynamic>> _allBookings = [];
  List<Map<String, dynamic>> _allExpenses = [];
  List<Map<String, dynamic>> _allPayments = [];
  List<Map<String, dynamic>> _allRefunds = [];
  List<Map<String, dynamic>> _allDepositEvents = [];
  List<Map<String, dynamic>> _allRenters = [];
  bool _cashBasisChart = true;
  List<int> _availableYears = [DateTime.now().year];
  bool _isLoaded = false;
  bool _exportingReport = false;
  bool _exportingStats = false;
  String? _loadError;

  List<int> _getYearRange() {
    final currentYear = DateTime.now().year;
    final earliestAvailable = _availableYears.isEmpty
        ? currentYear
        : _availableYears.reduce((a, b) => a < b ? a : b);
    final startYear =
        earliestAvailable < currentYear ? earliestAvailable : currentYear;
    return [for (var year = 2100; year >= startYear; year--) year];
  }

  bool _isActiveBooking(Map<String, dynamic> booking) {
    return booking['status'] != DatabaseHelper.statusCancelled;
  }

  Set<int> _activeMonths() => _fullYearSelected
      ? <int>{1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12}
      : _selectedMonths;

  FinancialSummary _summaryFor({int? year, Set<int>? months}) {
    return FinancialSummaryService.calculate(
      bookings: _allBookings,
      expenses: _allExpenses,
      payments: _allPayments,
      refunds: _allRefunds,
      depositEvents: _allDepositEvents,
      year: year,
      months: months,
    );
  }

  List<int> _collectAvailableYears(
    List<Map<String, dynamic>> bookings,
    List<Map<String, dynamic>> expenses,
  ) {
    final years = <int>{DateTime.now().year};
    for (final booking in bookings) {
      final date = DateTime.tryParse(booking['start_date']?.toString() ?? '');
      if (date != null) years.add(date.year);
    }
    for (final expense in expenses) {
      final date = DateTime.tryParse(expense['date']?.toString() ?? '');
      if (date != null) years.add(date.year);
    }
    for (final payment in _allPayments) {
      final date = DateTime.tryParse(payment['paid_at']?.toString() ?? '');
      if (date != null) years.add(date.year);
    }
    for (final refund in _allRefunds) {
      final date = DateTime.tryParse(refund['refunded_at']?.toString() ?? '');
      if (date != null) years.add(date.year);
    }
    for (final event in _allDepositEvents) {
      final date = DateTime.tryParse(event['event_date']?.toString() ?? '');
      if (date != null) years.add(date.year);
    }
    final sortedYears = years.toList()..sort((a, b) => b.compareTo(a));
    return sortedYears;
  }

  void _normalizeSelectedYears() {
    final years = _getYearRange();
    final fallback = years.contains(DateTime.now().year)
        ? DateTime.now().year
        : years.first;
    if (!years.contains(_selectedYear)) _selectedYear = fallback;
    if (!years.contains(_comparisonYear)) _comparisonYear = fallback;
    if (!years.contains(_compMonthYear)) _compMonthYear = fallback;
    if (!years.contains(_compYear1)) _compYear1 = fallback;
    if (!years.contains(_compYear2)) _compYear2 = fallback;
    _persistSelectedYears();
  }

  void _persistSelectedYears() {
    _FinanceYearSession.selectedYear = _selectedYear;
    _FinanceYearSession.comparisonYear = _comparisonYear;
    _FinanceYearSession.compMonthYear = _compMonthYear;
    _FinanceYearSession.compYear1 = _compYear1;
    _FinanceYearSession.compYear2 = _compYear2;
  }

  void _restoreSelectedYears() {
    _FinanceYearSession.ensureInitialized();
    _selectedYear = _FinanceYearSession.selectedYear;
    _comparisonYear = _FinanceYearSession.comparisonYear;
    _compMonthYear = _FinanceYearSession.compMonthYear;
    _compYear1 = _FinanceYearSession.compYear1;
    _compYear2 = _FinanceYearSession.compYear2;
  }

  // Advanced filter state
  int _selectedYear = DateTime.now().year;
  Set<int> _selectedMonths = {DateTime.now().month};
  bool _fullYearSelected = false;

  // Comparison state
  bool _showComparison = false;
  int _comparisonYear = DateTime.now().year;

  // Comparison tab state
  int _activeTab = 0; // 0 for report, 1 for comparison
  String _comparisonType = 'months'; // 'months' or 'years'
  int _compMonthYear = DateTime.now().year;
  int _compMonth1 = DateTime.now().month;
  int _compMonth2 = (DateTime.now().month == 1) ? 12 : DateTime.now().month - 1;
  int _compYear1 = DateTime.now().year;
  int _compYear2 = DateTime.now().year;

  final List<String> _categories = [
    'راتب عامل',
    'فواتير كهرباء وماء',
    'صيانة',
    'مصاريف تشغيلية أخرى',
  ];

  Map<String, Color> _getCategoryColors() {
    return {
      'راتب عامل': context.colors.categorySalary,
      'فواتير كهرباء وماء': context.colors.categoryUtilities,
      'صيانة': context.colors.categoryMaintenance,
      'مصاريف تشغيلية أخرى': context.colors.categoryOther,
    };
  }

  List<String> _distinctDescriptions = [];

  @override
  void initState() {
    super.initState();
    _restoreSelectedYears();
    _loadFinance();
  }

  Future<void> _loadFinance() async {
    if (mounted) {
      setState(() {
        _loadError = null;
        _isLoaded = false;
      });
    }
    try {
      final bookings = await dbHelper.queryAllBookings();
      if (!mounted) return;
      final expenses = await dbHelper.queryAllExpenses();
      if (!mounted) return;
      final payments = await dbHelper.queryAllPayments();
      if (!mounted) return;
      final refunds = await dbHelper.queryAllRefunds();
      if (!mounted) return;
      final depositEvents = await dbHelper.queryAllDepositEvents();
      if (!mounted) return;
      final renters = await dbHelper.queryAllRenters();
      if (!mounted) return;
      final pendingDeposits = await dbHelper
          .queryEndedBookingsWithPendingDeposit();
      if (!mounted) return;
      final distinctDescs = await dbHelper.getDistinctExpenseDescriptions();
      if (!mounted) return;
      setState(() {
        _allBookings = bookings;
        _allExpenses = expenses;
        _allPayments = payments;
        _allRefunds = refunds;
        _allDepositEvents = depositEvents;
        _allRenters = renters;
        _pendingDepositCount = pendingDeposits.length;
        _distinctDescriptions = distinctDescs;
        _availableYears = _collectAvailableYears(bookings, expenses);
        _normalizeSelectedYears();
        _applyFilter();
        _isLoaded = true;
        _loadError = null;
      });
    } catch (error) {
      debugPrint('FinancePage load failed: $error');
      if (!mounted) return;
      setState(() {
        _isLoaded = false;
        _loadError = 'تعذر تحميل البيانات';
      });
    }
  }

  void _applyFilter() {
    final months = _activeMonths();
    final summary = _summaryFor(year: _selectedYear, months: months);

    final filteredBookings = _allBookings.where((booking) {
      final date = DateTime.tryParse(booking['start_date']?.toString() ?? '');
      return date != null &&
          date.year == _selectedYear &&
          months.contains(date.month) &&
          _isActiveBooking(booking);
    }).toList();
    final filteredExpenses = _allExpenses.where((expense) {
      final date = DateTime.tryParse(expense['date']?.toString() ?? '');
      return date != null &&
          date.year == _selectedYear &&
          months.contains(date.month);
    }).toList();

    _filteredBookings = filteredBookings;
    _expenses = filteredExpenses;
    _bookingsValue = summary.bookingsValue;
    _pendingBookingsValue = summary.pendingBookingsValue;
    _received = summary.netReceived;
    _refundsTotal = summary.refundsTotal;
    _outstanding = summary.outstandingBalance;
    _pendingOutstanding = summary.pendingOutstanding;
    _outstandingAllPeriods = summary.outstandingAllPeriods;
    _totalSecurityDeposit = summary.heldDeposits;
    _deductedDeposits = summary.deductedDeposits;
    _totalExpenses = summary.expenses;
    _netCash = summary.netCash;
  }

  String _periodLabel() {
    const monthNames = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    if (_fullYearSelected) return 'السنة كاملة $_selectedYear';
    final months = _selectedMonths.toList()..sort();
    if (months.length == 1) {
      return '${monthNames[months.first - 1]} $_selectedYear';
    }
    return '${months.map((month) => monthNames[month - 1]).join('، ')} $_selectedYear';
  }

  FinancialReportData _financialReportData() {
    return FinancialReportData.fromPeriod(
      bookings: _allBookings,
      expenses: _allExpenses,
      payments: _allPayments,
      refunds: _allRefunds,
      depositEvents: _allDepositEvents,
      renters: _allRenters,
      year: _selectedYear,
      months: _activeMonths(),
      periodLabel: _periodLabel(),
    );
  }

  Future<void> _exportFinancialReportPdf() async {
    if (_exportingReport) return;
    setState(() => _exportingReport = true);
    try {
      final data = _financialReportData();
      await DocumentShare.shareFinancialReport(
        data: data,
        filename: 'financial-report-$_selectedYear.pdf',
      );
    } catch (error) {
      debugPrint('Finance PDF export failed: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('تعذر تصدير التقرير المالي.'),
          backgroundColor: context.colors.errorText,
        ),
      );
    } finally {
      if (mounted) setState(() => _exportingReport = false);
    }
  }

  StatisticsReportData _statisticsReportData() {
    return StatisticsReportData.fromPeriod(
      bookings: _allBookings,
      expenses: _allExpenses,
      payments: _allPayments,
      refunds: _allRefunds,
      depositEvents: _allDepositEvents,
      renters: _allRenters,
      year: _selectedYear,
      months: _activeMonths(),
    );
  }

  Future<void> _exportStatisticsReportPdf() async {
    if (_exportingStats) return;
    setState(() => _exportingStats = true);
    try {
      final data = _statisticsReportData();
      await DocumentShare.shareStatisticsReport(
        data: data,
        filename: 'statistics-report-$_selectedYear.pdf',
      );
    } catch (error) {
      debugPrint('Finance statistics PDF export failed: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('تعذر تصدير تقرير الإحصائيات.'),
          backgroundColor: context.colors.errorText,
        ),
      );
    } finally {
      if (mounted) setState(() => _exportingStats = false);
    }
  }

  Widget _buildExportReportButton() {
    final financial = FilledButton.icon(
      onPressed: _exportingReport ? null : _exportFinancialReportPdf,
      icon: const Icon(Icons.picture_as_pdf_outlined),
      label: Text(
        _exportingReport ? 'جاري التصدير…' : 'تصدير التقرير PDF',
      ),
    );
    final statistics = OutlinedButton.icon(
      onPressed: _exportingStats ? null : _exportStatisticsReportPdf,
      icon: const Icon(Icons.insights_outlined),
      label: Text(
        _exportingStats ? 'جاري التصدير…' : 'تقرير الإحصائيات',
      ),
    );
    if (isPhoneLayout(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          financial,
          const SizedBox(height: 8),
          statistics,
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: financial),
        const SizedBox(width: 8),
        Expanded(child: statistics),
      ],
    );
  }

  void _showAddExpenseDialog() {
    final descController = TextEditingController();
    final amountController = TextEditingController();
    DateTime selectedDate = DateTime.now();
    String selectedCategory = 'مصاريف تشغيلية أخرى';
    String? amountError;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          scrollable: true,
          title: const Text(
            'تسجيل مصروف جديد',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Autocomplete<String>(
                optionsBuilder: (TextEditingValue textEditingValue) {
                  if (textEditingValue.text.isEmpty) {
                    return const Iterable<String>.empty();
                  }
                  return _distinctDescriptions.where((String option) {
                    return option.toLowerCase().contains(
                      textEditingValue.text.toLowerCase(),
                    );
                  });
                },
                onSelected: (String selection) {
                  descController.text = selection;
                },
                fieldViewBuilder:
                    (
                      context,
                      textEditingController,
                      focusNode,
                      onFieldSubmitted,
                    ) {
                      if (textEditingController.text.isEmpty &&
                          descController.text.isNotEmpty) {
                        textEditingController.text = descController.text;
                      }
                      return TextField(
                        controller: textEditingController,
                        focusNode: focusNode,
                        onChanged: (value) {
                          descController.text = value;
                        },
                        onSubmitted: (value) => onFieldSubmitted(),
                        decoration: const InputDecoration(
                          labelText: 'وصف المصروف',
                          icon: Icon(Icons.description_outlined),
                        ),
                      );
                    },
              ),
              const SizedBox(height: 8),
              MoneyAmountField(
                controller: amountController,
                labelText: 'المبلغ (ر.س)',
                icon: Icons.attach_money,
                errorText: amountError,
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'تصنيف المصروف',
                  icon: Icon(Icons.category_outlined),
                ),
                initialValue: selectedCategory,
                items: _categories.map((cat) {
                  return DropdownMenuItem<String>(value: cat, child: Text(cat));
                }).toList(),
                onChanged: (value) => setDialogState(
                  () => selectedCategory = value ?? 'مصاريف تشغيلية أخرى',
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(
                    Icons.calendar_today,
                    size: 20,
                    color: context.colors.secondaryText,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final date = await showDatePicker(
                          context: dialogContext,
                          initialDate: selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2050),
                        );
                        if (!dialogContext.mounted) return;
                        if (date != null) {
                          setDialogState(() => selectedDate = date);
                        }
                      },
                      child: Text(
                        'التاريخ: ${selectedDate.toString().split(' ')[0]}',
                      ),
                    ),
                  ),
                ],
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
                  'date': selectedDate.toString().split(' ')[0],
                  'category': selectedCategory,
                });

                await _loadFinance();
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
              child: const Text('إضافة'),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditExpenseDialog(Map<String, dynamic> expense) {
    final descController = TextEditingController(text: expense['description']);
    final amountController = TextEditingController(
      text: MoneyInput.format(expense['amount'] as num),
    );
    DateTime selectedDate =
        DateTime.tryParse(expense['date']) ?? DateTime.now();
    String selectedCategory =
        expense['category']?.toString() ?? 'مصاريف تشغيلية أخرى';
    String? amountError;

    if (!_categories.contains(selectedCategory)) {
      selectedCategory = 'مصاريف تشغيلية أخرى';
    }

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          scrollable: true,
          title: const Text(
            'تعديل المصروف',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Autocomplete<String>(
                optionsBuilder: (TextEditingValue textEditingValue) {
                  if (textEditingValue.text.isEmpty) {
                    return const Iterable<String>.empty();
                  }
                  return _distinctDescriptions.where((String option) {
                    return option.toLowerCase().contains(
                      textEditingValue.text.toLowerCase(),
                    );
                  });
                },
                onSelected: (String selection) {
                  descController.text = selection;
                },
                fieldViewBuilder:
                    (
                      context,
                      textEditingController,
                      focusNode,
                      onFieldSubmitted,
                    ) {
                      if (textEditingController.text.isEmpty &&
                          descController.text.isNotEmpty) {
                        textEditingController.text = descController.text;
                      }
                      return TextField(
                        controller: textEditingController,
                        focusNode: focusNode,
                        onChanged: (value) {
                          descController.text = value;
                        },
                        onSubmitted: (value) => onFieldSubmitted(),
                        decoration: const InputDecoration(
                          labelText: 'وصف المصروف',
                          icon: Icon(Icons.description_outlined),
                        ),
                      );
                    },
              ),
              const SizedBox(height: 8),
              MoneyAmountField(
                controller: amountController,
                labelText: 'المبلغ (ر.س)',
                icon: Icons.attach_money,
                errorText: amountError,
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'تصنيف المصروف',
                  icon: Icon(Icons.category_outlined),
                ),
                initialValue: selectedCategory,
                items: _categories.map((cat) {
                  return DropdownMenuItem<String>(value: cat, child: Text(cat));
                }).toList(),
                onChanged: (value) => setDialogState(
                  () => selectedCategory = value ?? 'مصاريف تشغيلية أخرى',
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(
                    Icons.calendar_today,
                    size: 20,
                    color: context.colors.secondaryText,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final date = await showDatePicker(
                          context: dialogContext,
                          initialDate: selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2050),
                        );
                        if (!dialogContext.mounted) return;
                        if (date != null) {
                          setDialogState(() => selectedDate = date);
                        }
                      },
                      child: Text(
                        'التاريخ: ${selectedDate.toString().split(' ')[0]}',
                      ),
                    ),
                  ),
                ],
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

                await dbHelper.updateExpense({
                  'id': expense['id'],
                  'description': desc,
                  'amount': amount,
                  'date': selectedDate.toString().split(' ')[0],
                  'category': selectedCategory,
                });

                await _loadFinance();
                if (!dialogContext.mounted) return;
                Navigator.pop(dialogContext);
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(content: Text('تم تحديث المصروف بنجاح')),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: context.colors.primary,
                foregroundColor: context.colors.onPrimary,
              ),
              child: const Text('حفظ التعديلات'),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteExpense(int id) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('تأكيد حذف المصروف'),
        content: const Text('هل أنت متأكد من رغبتك في حذف هذا المصروف؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () async {
              await dbHelper.deleteExpense(id);
              await _loadFinance();
              if (!dialogContext.mounted) return;
              Navigator.pop(dialogContext);
              ScaffoldMessenger.of(dialogContext).showSnackBar(
                const SnackBar(content: Text('تم حذف المصروف بنجاح')),
              );
            },
            child: Text(
              'حذف',
              style: TextStyle(color: context.colors.errorText),
            ),
          ),
        ],
      ),
    );
  }

  Map<String, double> _getCategoryTotals() {
    final Map<String, double> totals = {};
    for (var e in _expenses) {
      final cat = e['category']?.toString() ?? 'مصاريف تشغيلية أخرى';
      final amt = (e['amount'] as num).toDouble();
      totals[cat] = (totals[cat] ?? 0.0) + amt;
    }
    return totals;
  }

  List<PieChartSectionData> _buildPieSections() {
    final catTotals = _getCategoryTotals();
    if (catTotals.isEmpty) return [];

    final totalExp = catTotals.values.fold(0.0, (sum, val) => sum + val);
    final colorsMap = _getCategoryColors();

    return catTotals.entries.map((entry) {
      final percentage = totalExp > 0 ? (entry.value / totalExp) * 100 : 0.0;
      final color = colorsMap[entry.key] ?? context.colors.fieldBorder;
      return PieChartSectionData(
        color: color,
        value: entry.value,
        title: '${percentage.toStringAsFixed(0)}%',
        radius: 35,
        titleStyle: TextStyle(
          fontSize: 10.sp(context),
          fontWeight: FontWeight.bold,
          color: context.colors.pieLabel,
        ),
      );
    }).toList();
  }

  Widget _buildPieLegend() {
    final catTotals = _getCategoryTotals();
    final colorsMap = _getCategoryColors();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: catTotals.entries.map((entry) {
        final color = colorsMap[entry.key] ?? context.colors.fieldBorder;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${entry.key}: ${Money.format(entry.value, withCurrency: true)}',
                  style: TextStyle(
                    fontSize: 11.sp(context),
                    fontWeight: FontWeight.w600,
                    color: context.colors.secondaryText,
                  ),
                  softWrap: true,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  List<BarChartGroupData> _buildComparativeBarGroups() {
    final Set<int> activeMonths = _fullYearSelected
        ? {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12}
        : _selectedMonths;
    final sortedMonths = activeMonths.toList()..sort();

    final summary = _summaryFor(year: _selectedYear, months: activeMonths);

    return List.generate(sortedMonths.length, (index) {
      final monthNum = sortedMonths[index];
      final key =
          '$_selectedYear-${monthNum.toString().padLeft(2, '0')}';
      final received = summary.monthlyNetReceived[key] ?? 0.0;
      final bookings = summary.monthlyBookingsValue[key] ?? 0.0;
      final exp = summary.monthlyExpenses[key] ?? 0.0;

      return BarChartGroupData(
        x: monthNum,
        barRods: [
          BarChartRodData(
            toY: received,
            color: context.colors.chartReceived,
            width: sortedMonths.length > 6 ? 6 : 12,
            borderRadius: BorderRadius.circular(2),
          ),
          BarChartRodData(
            toY: exp,
            color: context.colors.chartExpenses,
            width: sortedMonths.length > 6 ? 6 : 12,
            borderRadius: BorderRadius.circular(2),
          ),
          if (!_cashBasisChart)
            BarChartRodData(
              toY: bookings,
              color: context.colors.chartBookings,
              width: sortedMonths.length > 6 ? 4 : 8,
              borderRadius: BorderRadius.circular(2),
            ),
        ],
      );
    });
  }

  // Financial comparison: build grouped bar chart data for two years
  List<BarChartGroupData> _buildComparisonBarGroups() {
    final Set<int> activeMonths = _fullYearSelected
        ? {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12}
        : _selectedMonths;
    final sortedMonths = activeMonths.toList()..sort();

    final summary1 = _summaryFor(year: _selectedYear, months: activeMonths);
    final summary2 = _summaryFor(year: _comparisonYear, months: activeMonths);

    String monthKey(int year, int month) =>
        '$year-${month.toString().padLeft(2, '0')}';

    return List.generate(sortedMonths.length, (index) {
      final m = sortedMonths[index];
      return BarChartGroupData(
        x: m,
        barRods: [
          BarChartRodData(
            toY: summary1.monthlyNetReceived[monthKey(_selectedYear, m)] ?? 0.0,
            color: context.colors.chartReceived,
            width: 5,
            borderRadius: BorderRadius.circular(1),
          ),
          BarChartRodData(
            toY: summary1.monthlyExpenses[monthKey(_selectedYear, m)] ?? 0.0,
            color: context.colors.chartExpenses,
            width: 5,
            borderRadius: BorderRadius.circular(1),
          ),
          BarChartRodData(
            toY:
                summary2.monthlyNetReceived[monthKey(_comparisonYear, m)] ??
                0.0,
            color: context.colors.chartComparisonBReceived,
            width: 5,
            borderRadius: BorderRadius.circular(1),
          ),
          BarChartRodData(
            toY: summary2.monthlyExpenses[monthKey(_comparisonYear, m)] ?? 0.0,
            color: context.colors.chartComparisonBExpenses,
            width: 5,
            borderRadius: BorderRadius.circular(1),
          ),
        ],
      );
    });
  }

  Widget _getBarBottomTitles(double value, TitleMeta meta) {
    const months = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    int monthNum = value.toInt(); // 1-indexed month number
    if (monthNum >= 1 && monthNum <= 12) {
      final monthCount = _fullYearSelected ? 12 : _selectedMonths.length;
      final slotWidth = monthCount <= 0
          ? meta.parentAxisSize
          : (meta.parentAxisSize / monthCount) - 2;
      return SideTitleWidget(
        meta: meta,
        child: SizedBox(
          width: slotWidth.clamp(16.0, 72.0),
          height: 28,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              months[monthNum - 1],
              key: ValueKey('financeBarMonthLabel-$monthNum'),
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 9.sp(context),
                fontWeight: FontWeight.bold,
                color: context.colors.secondaryText,
              ),
            ),
          ),
        ),
      );
    }
    return SideTitleWidget(meta: meta, child: const Text(''));
  }

  // Build the advanced filter UI widget
  Widget _buildAdvancedFilterPanel() {
    const monthNames = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Row 1: Title + Year dropdown + Comparison toggle
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'التقرير المالي للعمليات',
              style: TextStyle(
                fontSize: 18.sp(context),
                fontWeight: FontWeight.bold,
                color: context.colors.heading,
              ),
            ),
            // Year dropdown
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              decoration: BoxDecoration(
                color: context.colors.primary.withAlpha(20),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: context.colors.primary.withAlpha(60)),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: _selectedYear,
                  icon: Icon(
                    Icons.keyboard_arrow_down,
                    color: context.colors.primary,
                    size: 20,
                  ),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: context.colors.primary,
                    fontSize: 14.sp(context),
                  ),
                  items: _getYearRange().map((year) {
                    return DropdownMenuItem<int>(
                      value: year,
                      child: Text('$year'),
                    );
                  }).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        _selectedYear = value;
                        _persistSelectedYears();
                        _applyFilter();
                      });
                    }
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Comparison toggle
            FilterChip(
              label: Text(
                'مقارنة مالية',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12.sp(context),
                  color: _showComparison
                      ? context.colors.onPrimary
                      : context.colors.comparisonAccent,
                ),
              ),
              avatar: Icon(
                Icons.compare_arrows,
                size: 16,
                color: _showComparison ? context.colors.onPrimary : context.colors.comparisonAccent,
              ),
              selected: _showComparison,
              selectedColor: context.colors.comparisonAccent,
              backgroundColor: context.colors.comparisonAccent.withAlpha(20),
              checkmarkColor: context.colors.onPrimary,
              onSelected: (val) {
                setState(() {
                  _showComparison = val;
                });
              },
            ),
            if (_showComparison) ...[
              const SizedBox(width: 8),
              Text(
                'مقابل',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: context.colors.secondaryText,
                  fontSize: 12.sp(context),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: context.colors.comparisonAccent.withAlpha(20),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: context.colors.comparisonAccent.withAlpha(60),
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: _comparisonYear,
                    icon: Icon(
                      Icons.keyboard_arrow_down,
                      color: context.colors.comparisonAccent,
                      size: 20,
                    ),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: context.colors.comparisonAccent,
                      fontSize: 14.sp(context),
                    ),
                    items: _getYearRange().map((year) {
                      return DropdownMenuItem<int>(
                        value: year,
                        child: Text('$year'),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() {
                          _comparisonYear = value;
                          _persistSelectedYears();
                        });
                      }
                    },
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        // Row 2: Full Year chip + Month chips
        SizedBox(
          height: (38 * MediaQuery.textScalerOf(context).scale(1)).clamp(38, 76),
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              // Full year chip
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: FilterChip(
                  label: Text(
                    'السنة كاملة',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12.sp(context),
                      color: _fullYearSelected
                          ? context.colors.onPrimary
                          : context.colors.primary,
                    ),
                  ),
                  selected: _fullYearSelected,
                  selectedColor: context.colors.primary,
                  backgroundColor: context.colors.primary.withAlpha(15),
                  checkmarkColor: context.colors.onPrimary,
                  onSelected: (val) {
                    setState(() {
                      _fullYearSelected = val;
                      if (val) {
                        _selectedMonths = {
                          1,
                          2,
                          3,
                          4,
                          5,
                          6,
                          7,
                          8,
                          9,
                          10,
                          11,
                          12,
                        };
                      } else {
                        _selectedMonths = {DateTime.now().month};
                      }
                      _applyFilter();
                    });
                  },
                ),
              ),
              const SizedBox(width: 6),
              const VerticalDivider(
                width: 16,
                thickness: 1,
                indent: 6,
                endIndent: 6,
              ),
              // Month chips
              ...List.generate(12, (i) {
                final monthNum = i + 1;
                final isSelected = _selectedMonths.contains(monthNum);
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: FilterChip(
                    label: Text(
                      monthNames[i],
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 11.sp(context),
                        color: isSelected
                            ? context.colors.onPrimary
                            : context.colors.secondaryText,
                      ),
                    ),
                    selected: isSelected,
                    selectedColor: context.colors.primary,
                    backgroundColor: context.colors.background,
                    checkmarkColor: context.colors.onPrimary,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    onSelected: _fullYearSelected
                        ? null
                        : (val) {
                            setState(() {
                              if (val) {
                                _selectedMonths.add(monthNum);
                              } else {
                                if (_selectedMonths.length > 1) {
                                  _selectedMonths.remove(monthNum);
                                }
                              }
                              _applyFilter();
                            });
                          },
                  ),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loadError != null) {
      return Scaffold(
        backgroundColor: context.colors.background,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_loadError!),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _loadFinance,
                child: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      );
    }
    if (!_isLoaded) {
      return Scaffold(
        backgroundColor: context.colors.background,
        body: Center(
          child: CircularProgressIndicator(color: context.colors.primary),
        ),
      );
    }

    final hasFinancialData =
        _allBookings.isNotEmpty ||
        _allExpenses.isNotEmpty ||
        _allPayments.isNotEmpty ||
        _allRefunds.isNotEmpty ||
        _allDepositEvents.isNotEmpty;
    return Scaffold(
      backgroundColor: context.colors.background,
      // [تعديل] تم تغليف المحتوى الرئيسي بـ SingleChildScrollView للسماح بالتمرير على الشاشات الصغيرة
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 950;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasFinancialData) ...[
                  _buildSubTabSelector(),
                  const SizedBox(height: 16),
                  _activeTab == 0
                      ? _buildReportTabContent(isWide)
                      : _buildComparisonTabContent(isWide),
                ] else
                  _buildFinancialEmptyState(),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildFinancialEmptyState() {
    return Card(
      color: context.colors.surface,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 52),
        child: Column(
          children: [
            Icon(
              Icons.account_balance_wallet_outlined,
              color: context.colors.primary,
              size: 52,
            ),
            const SizedBox(height: 16),
            Text(
              'لا توجد بيانات مالية لعرض تقرير بعد',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18.sp(context),
                color: context.colors.heading,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'أضف حجزًا من شاشة الحجوزات أو سجّل أول مصروف. ستظهر التقارير والمقارنات تلقائيًا بعد حفظ بياناتك.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.colors.secondaryText,
                height: 1.5,
                fontSize: 13.sp(context),
              ),
            ),
            const SizedBox(height: 20),
            _buildExportReportButton(),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _showAddExpenseDialog,
              icon: const Icon(Icons.add_circle_outline),
              label: const Text('تسجيل أول مصروف'),
              style: ElevatedButton.styleFrom(
                backgroundColor: context.colors.primary,
                foregroundColor: context.colors.onPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubTabSelector() {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: context.colors.shadow,
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => setState(() => _activeTab = 0),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _activeTab == 0
                      ? context.colors.primary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'التقرير والتحليل المالي العام',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _activeTab == 0
                        ? context.colors.onPrimary
                        : context.colors.secondaryText,
                    fontWeight: FontWeight.bold,
                    fontSize: 14.sp(context),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: InkWell(
              onTap: () => setState(() => _activeTab = 1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _activeTab == 1
                      ? context.colors.primary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'المقارنة المالية المتقدمة',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _activeTab == 1
                        ? context.colors.onPrimary
                        : context.colors.secondaryText,
                    fontWeight: FontWeight.bold,
                    fontSize: 14.sp(context),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReportTabContent(bool isWide) {
    // الصافي بعد المصروفات من المحرك المالي: صافي المقبوض ناقص المصروفات فقط.
    final netIncome = _netCash;
    final bookingsDetails = <String>[
      if (_pendingBookingsValue > 0)
        'منها ${Money.format(_pendingBookingsValue, withCurrency: true)} حجوزات قيد الانتظار',
    ];
    final outstandingDetails = <String>[
      if (_pendingOutstanding > 0)
        'منه ${Money.format(_pendingOutstanding, withCurrency: true)} على حجوزات قيد الانتظار',
      'إجمالي المتبقي لكل الفترات: ${Money.format(_outstandingAllPeriods, withCurrency: true)}',
    ];
    final netCaption = _refundsTotal > 0
        ? 'المقبوض ناقص المسترد والمصروفات'
        : 'المقبوض ناقص المصروفات';
    // [تعديل] تم إزالة Expanded من Column لأن المحتوى الآن داخل SingleChildScrollView
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildAdvancedFilterPanel(),
        const SizedBox(height: 12),
        _buildExportReportButton(),
        const SizedBox(height: 16),
        _buildCard(
          'الصافي بعد المصروفات',
          netIncome,
          context.colors.netTeal,
          Icons.account_balance_wallet,
          caption: netCaption,
        ),
        if (_deductedDeposits > 0) ...[
          const SizedBox(height: 12),
          _buildCard(
            'تأمينات مخصومة',
            _deductedDeposits,
            context.colors.primary,
            Icons.remove_circle_outline,
            caption: 'خصم من التأمين، خارج إيراد الإيجار والصافي',
          ),
        ],
        const SizedBox(height: 12),
        _kpiPair(
          _buildCard(
            'المقبوض',
            _received,
            context.colors.receivedEmerald,
            Icons.payments_outlined,
            caption: 'حسب تاريخ الدفع، ويشمل دفعات الحجوزات الملغاة',
          ),
          _buildCard(
            'المتبقي على المستأجرين',
            _outstanding,
            context.colors.outstandingOchre,
            Icons.pending_actions,
            caption: 'لحجوزات هذه الفترة',
            details: outstandingDetails,
            backgroundColor: context.colors.outstandingBackground,
          ),
        ),
        const SizedBox(height: 12),
        _kpiPair(
          _buildCard(
            'قيمة الحجوزات',
            _bookingsValue,
            context.colors.bookingsSlate,
            Icons.receipt_long_outlined,
            caption: 'حسب تاريخ بداية الحجز، دون الملغاة',
            details: bookingsDetails,
          ),
          _buildCard(
            'المصروفات',
            _totalExpenses,
            context.colors.expensesTerracotta,
            Icons.payment,
            caption: 'حسب تاريخ المصروف',
          ),
        ),
        const SizedBox(height: 12),
        _buildCard(
          'المسترد',
          _refundsTotal,
          context.colors.errorText,
          Icons.undo,
          caption: 'حسب تاريخ الاسترداد',
        ),
        const SizedBox(height: 12),
        if (isPhoneLayout(context))
          _buildHeldDepositBanner()
        else
          _buildHeldDepositCard(),
        const SizedBox(height: 12),
        Text(
          'قد تُدفع مبالغ الحجز في شهر مختلف عن شهر بدايته، لذلك قد لا يساوي المقبوض والمتبقي قيمة الحجوزات في الفترة نفسها.',
          style: TextStyle(
            color: context.colors.secondaryText,
            fontSize: 12.sp(context),
            height: 1.45,
          ),
        ),
        const SizedBox(height: 24),
        // [تعديل] تم إزالة Expanded واستخدام isScrollable: true لعرض المحتوى بارتفاع ثابت
        // بدلاً من الاعتماد على Expanded الذي لا يعمل مع SingleChildScrollView
        if (isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: _buildExpensesSection(isScrollable: true),
              ),
              const SizedBox(width: 16),
              Expanded(flex: 2, child: _buildChartsSection(isScrollable: true)),
            ],
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildChartsSection(isScrollable: true),
              const SizedBox(height: 24),
              _buildExpensesSection(isScrollable: true),
            ],
          ),
      ],
    );
  }

  Map<String, double> _summaryMap(FinancialSummary summary) {
    return {
      'revenue': summary.bookingsValue,
      'received': summary.netReceived,
      'refunds': summary.refundsTotal,
      'outstanding': summary.outstandingBalance,
      'security': summary.heldDeposits,
      'deductedDeposits': summary.deductedDeposits,
      'expenses': summary.expenses,
      'net': summary.netCash,
      'bookings': summary.activeBookings.toDouble(),
    };
  }

  Map<String, double> _getMonthFinancials(int year, int month) {
    return _summaryMap(_summaryFor(year: year, months: {month}));
  }

  Map<String, double> _getYearFinancials(int year) {
    return _summaryMap(
      _summaryFor(year: year, months: {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12}),
    );
  }

  Widget _buildComparisonControls() {
    const monthNames = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    return Card(
      color: context.colors.surface,
      elevation: 2,
      shadowColor: context.colors.dropShadow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(Icons.compare_arrows, color: context.colors.primary),
                Text(
                  'تحديد خيارات المقارنة',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16.sp(context),
                    color: context.colors.heading,
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: context.colors.background,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.all(2),
                  child: Wrap(
                    children: [
                      _buildComparisonTypeButton('months', 'مقارنة بين الأشهر'),
                      _buildComparisonTypeButton('years', 'مقارنة بين السنوات'),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            if (_comparisonType == 'months') ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Text(
                      'السنة: ',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: context.colors.secondaryText,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildDropdown<int>(
                      value: _compMonthYear,
                      items: _getYearRange(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _compMonthYear = val;
                            _persistSelectedYears();
                          });
                        }
                      },
                    ),
                    const SizedBox(width: 24),
                    Text(
                      'الشهر الأول: ',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: context.colors.secondaryText,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildDropdown<int>(
                      value: _compMonth1,
                      items: List.generate(12, (i) => i + 1),
                      itemToString: (m) => monthNames[m - 1],
                      onChanged: (val) {
                        if (val != null) setState(() => _compMonth1 = val);
                      },
                    ),
                    const SizedBox(width: 24),
                    Text(
                      'الشهر الثاني: ',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: context.colors.secondaryText,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildDropdown<int>(
                      value: _compMonth2,
                      items: List.generate(12, (i) => i + 1),
                      itemToString: (m) => monthNames[m - 1],
                      onChanged: (val) {
                        if (val != null) setState(() => _compMonth2 = val);
                      },
                    ),
                  ],
                ),
              ),
            ] else ...[
              Row(
                children: [
                  Text(
                    'السنة الأولى: ',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: context.colors.secondaryText,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _buildDropdown<int>(
                    value: _compYear1,
                    items: _getYearRange(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _compYear1 = val;
                          _persistSelectedYears();
                        });
                      }
                    },
                  ),
                  const SizedBox(width: 32),
                  Text(
                    'السنة الثانية: ',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: context.colors.secondaryText,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _buildDropdown<int>(
                    value: _compYear2,
                    items: _getYearRange(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _compYear2 = val;
                          _persistSelectedYears();
                        });
                      }
                    },
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildComparisonTypeButton(String type, String label) {
    final isSelected = _comparisonType == type;
    return InkWell(
      onTap: () => setState(() => _comparisonType = type),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? context.colors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? context.colors.onPrimary : context.colors.secondaryText,
            fontWeight: FontWeight.bold,
            fontSize: 12.sp(context),
          ),
        ),
      ),
    );
  }

  Widget _buildDropdown<T>({
    required T value,
    required List<T> items,
    String Function(T)? itemToString,
    required ValueChanged<T?> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: context.colors.primary.withAlpha(15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.colors.primary.withAlpha(40)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          icon: Icon(Icons.arrow_drop_down, color: context.colors.primary),
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: context.colors.primary,
            fontSize: 13.sp(context),
          ),
          items: items.map((item) {
            return DropdownMenuItem<T>(
              value: item,
              child: Text(
                itemToString != null ? itemToString(item) : item.toString(),
              ),
            );
          }).toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildComparisonChart(
    Map<String, double> dataA,
    Map<String, double> dataB,
    String labelA,
    String labelB,
  ) {
    final double maxVal = [
      dataA['revenue']!,
      dataA['expenses']!,
      dataB['revenue']!,
      dataB['expenses']!,
    ].reduce((curr, next) => curr > next ? curr : next);

    final double maxBarHeight = maxVal > 0 ? maxVal * 1.25 : 100.0;

    final groups = [
      BarChartGroupData(
        x: 0,
        barRods: [
          BarChartRodData(
            toY: dataA['revenue']!,
            color: context.colors.chartReceived,
            width: 14,
            borderRadius: BorderRadius.circular(3),
          ),
          BarChartRodData(
            toY: dataA['expenses']!,
            color: context.colors.chartExpenses,
            width: 14,
            borderRadius: BorderRadius.circular(3),
          ),
        ],
      ),
      BarChartGroupData(
        x: 1,
        barRods: [
          BarChartRodData(
            toY: dataB['revenue']!,
            color: context.colors.chartAdvancedBReceived,
            width: 14,
            borderRadius: BorderRadius.circular(3),
          ),
          BarChartRodData(
            toY: dataB['expenses']!,
            color: context.colors.chartAdvancedBExpenses,
            width: 14,
            borderRadius: BorderRadius.circular(3),
          ),
        ],
      ),
    ];

    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.spaceAround,
        maxY: maxBarHeight,
        barTouchData: context.colors.isDark
            ? BarTouchData(
                enabled: true,
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => context.colors.chartTooltip,
                ),
              )
            : const BarTouchData(enabled: true),
        titlesData: FlTitlesData(
          show: true,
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
                    reservedSize: 45,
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
                : const SideTitles(showTitles: true, reservedSize: 45),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (val, meta) {
                if (val.toInt() == 0) {
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(
                      labelA,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 10.sp(context),
                        color: context.colors.isDark
                            ? context.colors.chartAxis
                            : null,
                      ),
                    ),
                  );
                } else if (val.toInt() == 1) {
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(
                      labelB,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 10.sp(context),
                        color: context.colors.isDark
                            ? context.colors.chartAxis
                            : null,
                      ),
                    ),
                  );
                }
                return SideTitleWidget(meta: meta, child: const Text(''));
              },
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
            : const FlGridData(show: true, drawVerticalLine: false),
        barGroups: groups,
      ),
    );
  }

  Widget _buildComparisonStats(
    Map<String, double> dataA,
    Map<String, double> dataB,
    String labelA,
    String labelB,
  ) {
    return Column(
      children: [
        _buildComparisonRow(
          'قيمة الحجوزات',
          dataA['revenue']!,
          dataB['revenue']!,
          context.colors.bookingsSlate,
          Icons.receipt_long_outlined,
        ),
        const SizedBox(height: 12),
        _buildComparisonRow(
          'المقبوض',
          dataA['received'] ?? 0.0,
          dataB['received'] ?? 0.0,
          context.colors.receivedEmerald,
          Icons.payments_outlined,
        ),
        const SizedBox(height: 12),
        _buildComparisonRow(
          'المتبقي',
          dataA['outstanding'] ?? 0.0,
          dataB['outstanding'] ?? 0.0,
          context.colors.outstandingOchre,
          Icons.pending_actions,
        ),
        const SizedBox(height: 12),
        _buildComparisonRow(
          'تأمينات العملاء لديك',
          dataA['security'] ?? 0.0,
          dataB['security'] ?? 0.0,
          context.colors.primaryPressed,
          Icons.security_outlined,
        ),
        const SizedBox(height: 12),
        _buildComparisonRow(
          'إجمالي المصروفات',
          dataA['expenses']!,
          dataB['expenses']!,
          context.colors.expensesTerracotta,
          Icons.payment,
        ),
        const SizedBox(height: 12),
        _buildComparisonRow(
          'الصافي بعد المصروفات',
          dataA['net']!,
          dataB['net']!,
          context.colors.netTeal,
          Icons.account_balance_wallet,
        ),
        if ((dataA['deductedDeposits'] ?? 0) > 0 ||
            (dataB['deductedDeposits'] ?? 0) > 0) ...[
          const SizedBox(height: 12),
          _buildComparisonRow(
            'تأمينات مخصومة',
            dataA['deductedDeposits'] ?? 0.0,
            dataB['deductedDeposits'] ?? 0.0,
            context.colors.primary,
            Icons.remove_circle_outline,
          ),
        ],
        const SizedBox(height: 12),
        _buildComparisonRow(
          'عدد الحجوزات',
          dataA['bookings']!,
          dataB['bookings']!,
          context.colors.indigoAccent,
          Icons.calendar_month,
          isCurrency: false,
        ),
      ],
    );
  }

  Widget _buildComparisonRow(
    String title,
    double valA,
    double valB,
    Color color,
    IconData icon, {
    bool isCurrency = true,
  }) {
    final diff = valB - valA;
    final percentDiff = valA > 0 ? (diff / valA) * 100 : 0.0;

    String diffText = '';
    Color diffColor = context.colors.secondaryText;
    IconData diffIcon = Icons.remove;

    String formatCompare(double value) => isCurrency
        ? Money.format(value, withCurrency: true)
        : value.toStringAsFixed(0);

    if (diff > 0) {
      diffText =
          '+${formatCompare(diff)} (${percentDiff.toStringAsFixed(1)}%)';
      diffColor = context.colors.successText;
      diffIcon = Icons.trending_up;
    } else if (diff < 0) {
      diffText =
          '${formatCompare(diff)} (${percentDiff.toStringAsFixed(1)}%)';
      diffColor = context.colors.errorText;
      diffIcon = Icons.trending_down;
    } else {
      diffText = 'لا يوجد اختلاف (0%)';
      diffColor = context.colors.secondaryText;
      diffIcon = Icons.trending_flat;
    }

    return Card(
      color: context.colors.surface,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: color.withAlpha(20),
              foregroundColor: color,
              radius: 18,
              child: Icon(icon, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: context.colors.secondaryText,
                      fontSize: 11.sp(context),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        formatCompare(valA),
                        style: tabularAmountStyle(
                          TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.sp(context),
                          ),
                        ),
                      ),
                      Text(
                        '–',
                        style: TextStyle(color: context.colors.secondaryText),
                      ),
                      Text(
                        formatCompare(valB),
                        style: tabularAmountStyle(
                          TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.sp(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: diffColor.withAlpha(15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(diffIcon, size: 14, color: diffColor),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        diffText,
                        style: TextStyle(
                          color: diffColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 11.sp(context),
                        ),
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComparisonInsights(
    Map<String, double> dataA,
    Map<String, double> dataB,
    String labelA,
    String labelB,
  ) {
    final netDiff = dataB['net']! - dataA['net']!;
    final revDiff = dataB['revenue']! - dataA['revenue']!;
    final expDiff = dataB['expenses']! - dataA['expenses']!;

    String title = '';
    String description = '';
    Color highlightColor = context.colors.secondaryText;

    if (netDiff > 0) {
      title = 'أداء مالي أفضل لـ $labelB';
      description =
          'حقق $labelB صافياً بعد المصروفات أعلى بقيمة ${Money.format(netDiff, withCurrency: true)} مقارنة بـ $labelA. ';
      if (revDiff > 0) {
        description +=
            'وكان هذا الارتفاع مدفوعاً بزيادة قيمة الحجوزات بقيمة ${Money.format(revDiff, withCurrency: true)}. ';
      }
      if (expDiff < 0) {
        description +=
            'بالإضافة إلى نجاحك في خفض المصروفات التشغيلية بقيمة ${Money.format(-expDiff, withCurrency: true)}. ';
      }
      highlightColor = context.colors.primary;
    } else if (netDiff < 0) {
      title = 'أداء مالي أفضل لـ $labelA';
      description =
          'حقق $labelA صافياً بعد المصروفات أعلى بقيمة ${Money.format(-netDiff, withCurrency: true)} مقارنة بـ $labelB. ';
      if (revDiff < 0) {
        description +=
            'حيث انخفضت قيمة الحجوزات في $labelB بقيمة ${Money.format(-revDiff, withCurrency: true)}. ';
      }
      if (expDiff > 0) {
        description +=
            'بالإضافة إلى ارتفاع المصاريف التشغيلية في $labelB بقيمة ${Money.format(expDiff, withCurrency: true)}. ';
      }
      highlightColor = context.colors.errorText;
    } else {
      title = 'أداء مالي متطابق';
      description =
          'لا يوجد اختلاف في الصافي بعد المصروفات بين الفترتين المحددتين. ';
      highlightColor = context.colors.secondaryText;
    }

    return Card(
      color: highlightColor.withAlpha(15),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: highlightColor.withAlpha(51), width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.lightbulb_outline, color: highlightColor, size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15.sp(context),
                      color: highlightColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              description,
              style: TextStyle(
                fontSize: 13.sp(context),
                color: context.colors.text,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComparisonTabContent(bool isWide) {
    const monthNames = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];

    String labelA = '';
    String labelB = '';
    Map<String, double> dataA = {};
    Map<String, double> dataB = {};

    if (_comparisonType == 'months') {
      labelA = monthNames[_compMonth1 - 1];
      labelB = monthNames[_compMonth2 - 1];
      dataA = _getMonthFinancials(_compMonthYear, _compMonth1);
      dataB = _getMonthFinancials(_compMonthYear, _compMonth2);
      labelA += ' $_compMonthYear';
      labelB += ' $_compMonthYear';
    } else {
      labelA = 'سنة $_compYear1';
      labelB = 'سنة $_compYear2';
      dataA = _getYearFinancials(_compYear1);
      dataB = _getYearFinancials(_compYear2);
    }

    final controls = _buildComparisonControls();
    final stats = _buildComparisonStats(dataA, dataB, labelA, labelB);
    final insights = _buildComparisonInsights(dataA, dataB, labelA, labelB);

    final chartWidget = Card(
      color: context.colors.surface,
      elevation: 2,
      shadowColor: context.colors.dropShadow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'التحليل المقارن للمبيعات والمصاريف',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15.sp(context),
                color: context.colors.heading,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 16,
              runSpacing: 4,
              children: [
                _buildLegendItem(context.colors.chartReceived, 'إيرادات $labelA'),
                _buildLegendItem(context.colors.chartExpenses, 'مصاريف $labelA'),
                _buildLegendItem(context.colors.chartAdvancedBReceived, 'إيرادات $labelB'),
                _buildLegendItem(context.colors.chartAdvancedBExpenses, 'مصاريف $labelB'),
              ],
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 220,
              child: _buildComparisonChart(dataA, dataB, labelA, labelB),
            ),
          ],
        ),
      ),
    );

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          controls,
          const SizedBox(height: 16),
          if (isWide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    children: [
                      chartWidget,
                      const SizedBox(height: 16),
                      insights,
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(flex: 2, child: stats),
              ],
            )
          else
            Column(
              children: [
                chartWidget,
                const SizedBox(height: 16),
                stats,
                const SizedBox(height: 16),
                insights,
              ],
            ),
        ],
      ),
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
          await _loadFinance();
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
                      'تأمينات العملاء لديك',
                      style: TextStyle(
                        color: context.colors.secondaryText,
                        fontSize: 13.sp(context),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      Money.format(
                        _totalSecurityDeposit,
                        withCurrency: true,
                      ),
                      style: tabularAmountStyle(
                        TextStyle(
                          fontSize: 16.sp(context),
                          fontWeight: FontWeight.bold,
                          color: context.colors.text,
                        ),
                      ),
                    ),
                    if (_pendingDepositCount > 0)
                      Text(
                        'بانتظار التسوية: $_pendingDepositCount',
                        style: TextStyle(
                          color: context.colors.warningText,
                          fontSize: 12.sp(context),
                          fontWeight: FontWeight.bold,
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

  Widget _buildHeldDepositCard() {
    return Material(
      color: context.colors.warningSurface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const DepositSettlementsPage(),
            ),
          );
          if (!mounted) return;
          await _loadFinance();
        },
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: context.colors.depositAvatarFill,
                foregroundColor: context.colors.warningText,
                radius: 24,
                child: Icon(Icons.security_outlined, size: 24),
              ),
              const SizedBox(width: 16),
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
                    const SizedBox(height: 4),
                    Text(
                      'تأمينات العملاء لديك',
                      style: TextStyle(
                        color: context.colors.secondaryText,
                        fontSize: 13.sp(context),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      Money.format(
                        _totalSecurityDeposit,
                        withCurrency: true,
                      ),
                      style: TextStyle(
                        fontSize: 20.sp(context),
                        fontWeight: FontWeight.bold,
                        color: context.colors.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'مبالغ تُرد للعملاء، وليست من دخلك',
                      style: TextStyle(
                        color: context.colors.secondaryText,
                        fontSize: 11.sp(context),
                        height: 1.35,
                      ),
                    ),
                    if (_pendingDepositCount > 0) ...[
                      const SizedBox(height: 4),
                      Text(
                        'بانتظار التسوية: $_pendingDepositCount',
                        style: TextStyle(
                          color: context.colors.warningText,
                          fontSize: 11.sp(context),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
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

  Widget _kpiPair(Widget left, Widget right) {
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

  Widget _buildCard(
    String title,
    double amount,
    Color color,
    IconData icon, {
    String? caption,
    List<String> details = const [],
    Color? backgroundColor,
  }) {
    final detailsColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: context.colors.secondaryText,
            fontSize: 13.sp(context),
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            Money.format(
              amount,
              withCurrency: true,
            ),
            style: tabularAmountStyle(
              TextStyle(
                fontSize: 20.sp(context),
                fontWeight: FontWeight.bold,
                color: context.colors.text,
              ),
            ),
          ),
        ),
        if (caption != null) ...[
          const SizedBox(height: 4),
          Text(
            caption,
            style: TextStyle(
              color: context.colors.secondaryText,
              fontSize: 11.sp(context),
              height: 1.35,
            ),
          ),
        ],
        for (final detail in details) ...[
          const SizedBox(height: 2),
          Text(
            detail,
            style: TextStyle(
              color: context.colors.secondaryText,
              fontSize: 11.sp(context),
              height: 1.35,
            ),
          ),
        ],
      ],
    );
    final iconAvatar = CircleAvatar(
      backgroundColor: color.withAlpha(26),
      foregroundColor: color,
      radius: 24,
      child: Icon(icon, size: 24),
    );

    final resolvedBackground = backgroundColor ?? context.colors.surface;
    final outstandingCard =
        resolvedBackground == context.colors.outstandingBackground;
    return Card(
      color: resolvedBackground,
      elevation: 2,
      shadowColor: context.colors.dropShadow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(
          color: outstandingCard
              ? context.colors.outstandingBorder
              : context.colors.divider,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: isPhoneLayout(context)
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  iconAvatar,
                  const SizedBox(height: 8),
                  detailsColumn,
                ],
              )
            : Row(
                children: [
                  iconAvatar,
                  const SizedBox(width: 16),
                  Expanded(child: detailsColumn),
                ],
              ),
      ),
    );
  }

  Widget _buildExpensesSection({bool isScrollable = false}) {
    // [تعديل] تم استخدام SizedBox بارتفاع ثابت دائماً لأن الصفحة كلها أصبحت قابلة للتمرير
    final listWidget = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isPhoneLayout(context))
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.list_alt, color: context.colors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'سجل المصروفات التشغيلية',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16.sp(context),
                        color: context.colors.heading,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                onPressed: _showAddExpenseDialog,
                icon: const Icon(Icons.add_circle_outline, size: 18),
                label: const Text('تسجيل مصروف جديد'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.colors.primary,
                  foregroundColor: context.colors.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          )
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(Icons.list_alt, color: context.colors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'سجل المصروفات التشغيلية',
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16.sp(context),
                          color: context.colors.heading,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                onPressed: _showAddExpenseDialog,
                icon: const Icon(Icons.add_circle_outline, size: 18),
                label: const Text('تسجيل مصروف جديد'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.colors.primary,
                  foregroundColor: context.colors.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        const SizedBox(height: 12),
        SizedBox(height: 400, child: _buildExpensesList()),
      ],
    );
    return listWidget;
  }

  Widget _buildChartsSection({bool isScrollable = false}) {
    if (_expenses.isEmpty && _filteredBookings.isEmpty && _received == 0) {
      return Card(
        color: context.colors.surface,
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.pie_chart_outline,
                  size: 48,
                  color: context.colors.secondaryText,
                ),
                const SizedBox(height: 12),
                Text(
                  'لا توجد عمليات مالية مسجلة للفترة المحددة',
                  style: TextStyle(
                    color: context.colors.secondaryText,
                    fontSize: 13.sp(context),
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }

    double maxRod = 0.0;
    final groups = _showComparison
        ? _buildComparisonBarGroups()
        : _buildComparativeBarGroups();
    for (var g in groups) {
      for (var r in g.barRods) {
        if (r.toY > maxRod) {
          maxRod = r.toY;
        }
      }
    }
    final double maxBarHeight = maxRod > 0 ? maxRod * 1.25 : 100.0;

    final mainContent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.analytics_outlined, color: context.colors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'التحليل البياني المالي',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16.sp(context),
                  color: context.colors.heading,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          color: context.colors.surface,
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!_showComparison)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilterChip(
                      label: const Text('الأساس النقدي'),
                      selected: _cashBasisChart,
                      onSelected: (value) =>
                          setState(() => _cashBasisChart = value),
                    ),
                  ),
                Text(
                  _showComparison
                      ? 'مقارنة مالية: $_selectedYear مقابل $_comparisonYear'
                      : 'المقبوض والمصروفات',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14.sp(context),
                    color: context.colors.secondaryText,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 188,
                  child: BarChart(
                    BarChartData(
                      alignment: BarChartAlignment.spaceAround,
                      maxY: maxBarHeight > 0 ? maxBarHeight : 100,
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
                        show: true,
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 42,
                            getTitlesWidget: _getBarBottomTitles,
                          ),
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      gridData: const FlGridData(show: false),
                      barGroups: groups,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (_showComparison)
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 16,
                    runSpacing: 4,
                    children: [
                      _buildLegendItem(
                        context.colors.chartReceived,
                        'مقبوض $_selectedYear',
                      ),
                      _buildLegendItem(
                        context.colors.chartExpenses,
                        'مصروفات $_selectedYear',
                      ),
                      _buildLegendItem(
                        context.colors.chartComparisonBReceived,
                        'مقبوض $_comparisonYear',
                      ),
                      _buildLegendItem(
                        context.colors.chartComparisonBExpenses,
                        'مصروفات $_comparisonYear',
                      ),
                    ],
                  )
                else
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 16,
                    children: [
                      _buildLegendItem(context.colors.chartReceived, 'المقبوض'),
                      _buildLegendItem(context.colors.chartExpenses, 'المصروفات'),
                      if (!_cashBasisChart)
                        _buildLegendItem(
                          context.colors.chartBookings,
                          'قيمة الحجوزات',
                        ),
                    ],
                  ),
                const SizedBox(height: 20),
                const Divider(),
                const SizedBox(height: 12),
                Text(
                  'توزيع المصاريف حسب التصنيف',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14.sp(context),
                    color: context.colors.secondaryText,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                if (_expenses.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'لا توجد مصروفات مسجلة لعرض تصنيفاتها للفترة المحددة',
                        style: TextStyle(
                          color: context.colors.secondaryText,
                          fontSize: 12.sp(context),
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                else if (isPhoneLayout(context))
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 110,
                        child: PieChart(
                          PieChartData(
                            sectionsSpace: 2,
                            centerSpaceRadius: 18,
                            sections: _buildPieSections(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _buildPieLegend(),
                    ],
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: SizedBox(
                          height: 110,
                          child: PieChart(
                            PieChartData(
                              sectionsSpace: 2,
                              centerSpaceRadius: 18,
                              sections: _buildPieSections(),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(flex: 6, child: _buildPieLegend()),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );

    // [تعديل] تم إزالة الشرط وإرجاع المحتوى مباشرة لأن الصفحة كلها أصبحت قابلة للتمرير
    return mainContent;
  }

  Widget _buildLegendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.sp(context),
            fontWeight: FontWeight.bold,
            color: context.colors.secondaryText,
          ),
        ),
      ],
    );
  }

  Widget _buildExpensesList() {
    if (_expenses.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.colors.divider),
        ),
        child: Center(
          child: Text(
            'لا توجد مصروفات مسجلة بعد',
            style: TextStyle(
              color: context.colors.secondaryText,
              fontSize: 14.sp(context),
            ),
          ),
        ),
      );
    }

    final colorsMap = _getCategoryColors();
    final sorted = List<Map<String, dynamic>>.from(_expenses)
      ..sort((a, b) => b['date'].toString().compareTo(a['date'].toString()));

    return Card(
      color: context.colors.surface,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListView.separated(
        itemCount: sorted.length,
        separatorBuilder: (context, index) =>
            Divider(height: 1, color: context.colors.background),
        itemBuilder: (context, index) {
          final expense = sorted[index];
          final category =
              expense['category']?.toString() ?? 'مصاريف تشغيلية أخرى';
          final categoryColor = colorsMap[category] ?? context.colors.fieldBorder;

          final amountText = Text(
            '-${Money.format(expense['amount'] as num, withCurrency: true)}',
            style: tabularAmountStyle(
              TextStyle(
                fontWeight: FontWeight.bold,
                color: context.colors.chartExpenses,
                fontSize: 14.sp(context),
              ),
            ),
          );
          final editButton = IconButton(
            icon: Icon(
              Icons.edit_outlined,
              color: context.colors.primaryPressed,
              size: 20,
            ),
            onPressed: () => _showEditExpenseDialog(expense),
          );
          final deleteButton = IconButton(
            icon: Icon(
              Icons.delete_outline,
              color: context.colors.errorText,
              size: 20,
            ),
            onPressed: () => _confirmDeleteExpense(expense['id']),
          );

          if (isPhoneLayout(context)) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    expense['description'].toString(),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14.sp(context),
                      color: context.colors.heading,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    category,
                    style: TextStyle(
                      fontSize: 12.sp(context),
                      color: categoryColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    expense['date'].toString(),
                    style: TextStyle(
                      fontSize: 12.sp(context),
                      color: context.colors.secondaryText,
                    ),
                  ),
                  const SizedBox(height: 4),
                  amountText,
                  Wrap(
                    spacing: 4,
                    children: [editButton, deleteButton],
                  ),
                ],
              ),
            );
          }

          return ListTile(
            leading: CircleAvatar(
              backgroundColor: categoryColor.withAlpha(26),
              foregroundColor: categoryColor,
              child: const Icon(Icons.receipt, size: 18),
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    expense['description'].toString(),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14.sp(context),
                      color: context.colors.heading,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: categoryColor.withAlpha(26),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: categoryColor.withAlpha(51)),
                  ),
                  child: Text(
                    category,
                    style: TextStyle(
                      fontSize: 10.sp(context),
                      color: categoryColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            subtitle: Text(
              expense['date'].toString(),
              style: TextStyle(
                fontSize: 12.sp(context),
                color: context.colors.secondaryText,
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                amountText,
                const SizedBox(width: 8),
                editButton,
                deleteButton,
              ],
            ),
          );
        },
      ),
    );
  }
}
