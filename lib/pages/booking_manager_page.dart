import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

import '../utils/responsive.dart';

import 'package:table_calendar/table_calendar.dart';
import 'package:hijri/hijri_calendar.dart';

import '../database_helper.dart';
import '../services/booking_status_service.dart';
import '../utils/money_input.dart';
import '../utils/phone_input.dart';
import '../utils/phone_layout.dart';
import '../widgets/money_amount_field.dart';
import '../widgets/overflow_safe_dialog_actions.dart';
import '../widgets/phone_field.dart';
import '../services/document_share.dart';
import 'booking_payments_dialog.dart';
import 'deposit_settlement_page.dart';

String toArabicDigits(int number) {
  const arabicDigits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  return number
      .toString()
      .split('')
      .map((char) {
        int? val = int.tryParse(char);
        return val != null ? arabicDigits[val] : char;
      })
      .join('');
}

String getArabicHijriMonthName(int hMonth) {
  const months = [
    'محرم',
    'صفر',
    'ربيع الأول',
    'ربيع الآخر',
    'جمادى الأولى',
    'جمادى الآخرة',
    'رجب',
    'شعبان',
    'رمضان',
    'شوال',
    'ذو القعدة',
    'ذو الحجة',
  ];
  if (hMonth >= 1 && hMonth <= 12) {
    return months[hMonth - 1];
  }
  return '';
}

/// En dash supported by IBM Plex Sans Arabic. Used in dual-calendar ranges.
const dualCalendarRangeSeparator = ' – ';

class DualCalendarHeaderText {
  const DualCalendarHeaderText({
    required this.gregorianRange,
    required this.hijriRange,
  });

  final String gregorianRange;
  final String hijriRange;
}

/// Full Gregorian and Hijri ranges for the Hijri month that contains [focusedDay].
DualCalendarHeaderText dualCalendarHeaderText(DateTime focusedDay) {
  final focusedHijri = HijriCalendar.fromDate(focusedDay);
  final lastDayNum = HijriCalendar().getDaysInMonth(
    focusedHijri.hYear,
    focusedHijri.hMonth,
  );
  final firstDayGregorian = HijriCalendar().hijriToGregorian(
    focusedHijri.hYear,
    focusedHijri.hMonth,
    1,
  );
  final lastDayGregorian = HijriCalendar().hijriToGregorian(
    focusedHijri.hYear,
    focusedHijri.hMonth,
    lastDayNum,
  );
  final monthName = getArabicHijriMonthName(focusedHijri.hMonth);
  final hijriYear = toArabicDigits(focusedHijri.hYear);
  return DualCalendarHeaderText(
    gregorianRange:
        '${firstDayGregorian.day}-${firstDayGregorian.month}-${firstDayGregorian.year}$dualCalendarRangeSeparator${lastDayGregorian.day}-${lastDayGregorian.month}-${lastDayGregorian.year}',
    hijriRange:
        '${toArabicDigits(1)} $monthName $hijriYear$dualCalendarRangeSeparator${toArabicDigits(lastDayNum)} $monthName $hijriYear',
  );
}

String _duplicatePhoneMessage(Object error) {
  if (error is DuplicateRenterPhoneException) return error.message;
  return 'هذا الرقم مسجل باسم مستأجر آخر';
}

class BookingManagerPage extends StatefulWidget {
  const BookingManagerPage({
    super.key,
    this.openBookingId,
    this.initialShowRentersTab = false,
  });

  /// When set, the matching booking is selected and opened after load.
  final int? openBookingId;

  /// When true, the directory opens on the renters list.
  final bool initialShowRentersTab;

  @override
  State<BookingManagerPage> createState() => _BookingManagerPageState();
}

class _BookingManagerPageState extends State<BookingManagerPage> {
  final dbHelper = DatabaseHelper.instance;
  List<Map<String, dynamic>> _bookings = [];
  List<Map<String, dynamic>> _renters = [];
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;
  CalendarFormat _calendarFormat = CalendarFormat.month;
  bool _openedRequestedBooking = false;

  // للتبديل في القائمة الجانبية بين الحجوزات والمستأجرين
  bool _showRentersTab = false;
  String _bookingFilter = 'active'; // 'active' or 'archived'
  String _searchQuery = '';
  int _pendingDepositCount = 0;
  bool _isLoaded = false;
  String? _loadError;
  final GlobalKey _rentersDirectoryKey = GlobalKey();
  bool _didRevealRentersDirectory = false;

  @override
  void initState() {
    super.initState();
    _selectedDay = DateTime.now();
    _showRentersTab = widget.initialShowRentersTab;
    _loadData();
  }

  @override
  void didUpdateWidget(covariant BookingManagerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialShowRentersTab && !oldWidget.initialShowRentersTab) {
      setState(() => _showRentersTab = true);
      _didRevealRentersDirectory = false;
      _revealRentersDirectoryIfNeeded();
    }
  }

  void _revealRentersDirectoryIfNeeded() {
    if (!widget.initialShowRentersTab ||
        !_showRentersTab ||
        _didRevealRentersDirectory ||
        !_isLoaded) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _didRevealRentersDirectory) return;
      final target = _rentersDirectoryKey.currentContext;
      if (target == null) return;
      _didRevealRentersDirectory = true;
      Scrollable.ensureVisible(
        target,
        alignment: 0.05,
        duration: const Duration(milliseconds: 200),
      );
    });
  }

  Future<void> _loadData() async {
    if (mounted && !_isLoaded) {
      setState(() => _loadError = null);
    }
    try {
      final bookings = await dbHelper.queryAllBookings();
      if (!mounted) return;
      final renters = await dbHelper.queryAllRenters();
      if (!mounted) return;
      final pendingDeposits = await dbHelper
          .queryEndedBookingsWithPendingDeposit();
      if (!mounted) return;
      setState(() {
        _bookings = bookings;
        _renters = renters;
        _pendingDepositCount = pendingDeposits.length;
        _isLoaded = true;
        _loadError = null;
      });
      _openRequestedBookingIfNeeded();
      _revealRentersDirectoryIfNeeded();
    } catch (error) {
      debugPrint('BookingManagerPage load failed: $error');
      if (!mounted) return;
      if (!_isLoaded) {
        setState(() => _loadError = 'تعذر تحميل البيانات');
      }
    }
  }

  void _openRequestedBookingIfNeeded() {
    final bookingId = widget.openBookingId;
    if (bookingId == null || _openedRequestedBooking) return;
    Map<String, dynamic>? booking;
    for (final row in _bookings) {
      if (row['id'] == bookingId) {
        booking = row;
        break;
      }
    }
    if (booking == null) return;
    _openedRequestedBooking = true;
    final start = DateTime.tryParse(booking['start_date']?.toString() ?? '');
    if (start != null) {
      _selectedDay = start;
      _focusedDay = start;
    }
    final opened = booking;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {});
      _showEditBookingDialog(opened);
    });
  }

  DateTime _weekStart(DateTime day) {
    final local = DateTime(day.year, day.month, day.day);
    return local.subtract(Duration(days: local.weekday % 7));
  }

  void _selectCalendarDay(DateTime day) {
    setState(() {
      _selectedDay = day;
      _focusedDay = day;
    });
  }

  Future<void> _shareBookingConfirmation(Map<String, dynamic> booking) async {
    try {
      await DocumentShare.shareBookingConfirmation(
        bookingId: booking['id'] as int,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تعذر مشاركة تأكيد الحجز.'),
          backgroundColor: context.colors.errorText,
        ),
      );
      debugPrint('share booking confirmation failed: $error');
    }
  }

  Map<String, dynamic> _renterForPhone(
    Object? phone, {
    Map<String, dynamic>? orElse,
  }) {
    for (final renter in _renters) {
      if (renter['phone'] == phone) return renter;
    }
    for (final renter in _renters) {
      if (PhoneInput.sameNumber(renter['phone'], phone)) return renter;
    }
    return orElse ?? {'full_name': 'مستأجر غير معروف'};
  }

  /// Formats a date showing both Gregorian and Hijri side-by-side
  /// Example: "البداية: 2026-06-13 | ١٩ ذو الحجة ١٤٤٧"
  String _formatDualDate(DateTime? date, String label) {
    if (date == null) return label;
    final gregorian = date.toString().split(' ')[0];
    final hijri = HijriCalendar.fromDate(date);
    final hijriStr =
        '${toArabicDigits(hijri.hDay)} ${getArabicHijriMonthName(hijri.hMonth)} ${toArabicDigits(hijri.hYear)}';
    return '$label: $gregorian\n$hijriStr';
  }

  String _formatDateString(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '';
    final parsed = DateTime.tryParse(dateStr);
    if (parsed == null) return dateStr;

    const gMonths = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    const hMonths = [
      'Muharram',
      'Safar',
      'Rabi\' al-Awwal',
      'Rabi\' al-Thani',
      'Jumada al-Awwal',
      'Jumada al-Thani',
      'Rajab',
      'Sha\'ban',
      'Ramadan',
      'Shawwal',
      'Dhu al-Qi\'dah',
      'Dhu al-Hijjah',
    ];

    final gDay = parsed.day;
    final gMonth = gMonths[parsed.month - 1];
    final gYear = parsed.year;

    final hijri = HijriCalendar.fromDate(parsed);
    final hDay = hijri.hDay;
    final hMonthName = hMonths[hijri.hMonth - 1];
    final hYear = hijri.hYear;

    return '$gDay $gMonth $gYear | $hDay $hMonthName $hYear';
  }

  String _formatHijriDateOnlyArabic(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '';
    final parsed = DateTime.tryParse(dateStr);
    if (parsed == null) return dateStr;

    final hijri = HijriCalendar.fromDate(parsed);
    final hDay = hijri.hDay;
    final hMonthName = getArabicHijriMonthName(hijri.hMonth);
    final hYear = hijri.hYear;

    return '$hDay $hMonthName $hYear';
  }

  Future<DateTime?> _selectDateDual(
    BuildContext context,
    DateTime initialDate,
  ) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'اختر نوع التقويم',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16.sp(context),
          ),
          textAlign: TextAlign.center,
        ),
        content: Text(
          'هل ترغب في تحديد التاريخ بالتقويم الميلادي أم الهجري؟',
          style: TextStyle(fontSize: 13.sp(context)),
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actionsPadding: const EdgeInsets.only(bottom: 16, left: 16, right: 16),
        actions: [
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.pop(ctx, 'gregorian'),
                  icon: const Icon(Icons.calendar_month, size: 18),
                  label: const Text('ميلادي'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.colors.primary,
                    foregroundColor: context.colors.onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.pop(ctx, 'hijri'),
                  icon: const Icon(Icons.mosque, size: 18),
                  label: const Text('هجري'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.colors.primaryPressed,
                    foregroundColor: context.colors.onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (choice == 'gregorian') {
      if (!context.mounted) return null;
      return await showDatePicker(
        context: context,
        initialDate: initialDate,
        firstDate: DateTime(2020),
        lastDate: DateTime(2050),
      );
    } else if (choice == 'hijri') {
      if (!context.mounted) return null;
      return await showDialog<DateTime>(
        context: context,
        builder: (ctx) => HijriDatePickerDialog(
          initialDate: initialDate,
          firstDate: DateTime(2020),
          lastDate: DateTime(2050),
        ),
      );
    }
    return null;
  }

  Future<void> _openDepositSettlements() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const DepositSettlementsPage(),
      ),
    );
    if (!mounted) return;
    await _loadData();
  }

  // الحصول على الحجوزات المتقاطعة مع يوم معين (start_date <= day <= end_date)
  List<Map<String, dynamic>> _getBookingsForDay(DateTime day) {
    final dateStr =
        "${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}";
    return _bookings
        .where((b) => BookingStatusService.occupiesDay(b, dateStr))
        .toList();
  }

  void _showAddRenterDialog() {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text(
          'إضافة مستأجر جديد',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'الاسم الكامل',
                  icon: Icon(Icons.person_outline),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'الرجاء إدخال الاسم الكامل';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              PhoneField(
                controller: phoneController,
                labelText: 'الهاتف (مهم جداً فريد)',
                icon: Icons.phone_outlined,
                validator: (value) {
                  final parsed = PhoneInput.parse(value);
                  return parsed.isValid ? null : PhoneInput.invalidMessage;
                },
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
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) {
                return;
              }

              final name = nameController.text.trim();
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
                  'full_name': name,
                  'phone': phone,
                  'notes': '',
                  'rating': 5,
                  'rental_count': 0,
                });
                await _loadData();
                if (!dialogContext.mounted) return;
                Navigator.pop(dialogContext);
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(content: Text('تمت إضافة المستأجر بنجاح')),
                );
              } catch (e) {
                if (!dialogContext.mounted) return;
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  SnackBar(
                    content: Text(_duplicatePhoneMessage(e)),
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
        ],
      ),
    );
  }

  void _showEditRenterDialog(Map<String, dynamic> renter) {
    final nameController = TextEditingController(text: renter['full_name']);
    final phoneController = TextEditingController(
      text: PhoneInput.display(renter['phone']),
    );
    final notesController = TextEditingController(text: renter['notes'] ?? '');
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text(
          'تعديل بيانات المستأجر',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'الاسم الكامل',
                  icon: Icon(Icons.person_outline),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'الرجاء إدخال الاسم الكامل';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              PhoneField(
                controller: phoneController,
                labelText: 'رقم الهاتف',
                icon: Icons.phone_outlined,
                storedPhone: renter['phone'],
                validator: (value) {
                  if (PhoneInput.isUnchangedFromStored(value, renter['phone'])) {
                    return null;
                  }
                  final parsed = PhoneInput.parse(value);
                  return parsed.isValid ? null : PhoneInput.invalidMessage;
                },
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: notesController,
                decoration: const InputDecoration(
                  labelText: 'الملاحظات',
                  icon: Icon(Icons.notes),
                ),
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
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) {
                return;
              }

              final name = nameController.text.trim();
              final storedPhone = renter['phone']?.toString() ?? '';
              final phoneUnchanged = PhoneInput.isUnchangedFromStored(
                phoneController.text,
                storedPhone,
              );
              late final String phone;
              if (phoneUnchanged) {
                phone = storedPhone;
              } else {
                applyPhoneFieldFormat(phoneController);
                final parsedPhone = PhoneInput.parse(phoneController.text);
                if (!parsedPhone.isValid) {
                  return;
                }
                phone = parsedPhone.canonical!;
              }
              final notes = notesController.text.trim();
              final existing = await dbHelper.queryAllRenters();
              Map<String, dynamic>? duplicate;
              if (!phoneUnchanged) {
                for (final other in existing) {
                  if (other['phone'] != storedPhone &&
                      PhoneInput.sameNumber(other['phone'], phone)) {
                    duplicate = other;
                    break;
                  }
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
                await dbHelper.updateRenter({
                  'phone': phone,
                  'full_name': name,
                  'notes': notes,
                  'rating': renter['rating'] ?? 5,
                  'rental_count': renter['rental_count'] ?? 0,
                }, oldPhone: storedPhone);
                await _loadData();
                if (!dialogContext.mounted) return;
                Navigator.pop(dialogContext);
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(
                    content: Text('تم تحديث بيانات المستأجر بنجاح'),
                  ),
                );
              } catch (e) {
                if (!dialogContext.mounted) return;
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  SnackBar(
                    content: Text(_duplicatePhoneMessage(e)),
                    backgroundColor: context.colors.errorText,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: context.colors.primary,
              foregroundColor: context.colors.onPrimary,
            ),
            child: const Text('حفظ التعديلات'),
          ),
            ],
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
        actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        actions: [
          overflowSafeDialogActions(
            children: [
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
        ],
      ),
    );
  }

  void _showAddBookingDialog() {
    String? selectedPhone;
    String? selectedRenterNotes;
    DateTime? startDate = _selectedDay;
    DateTime? endDate = _selectedDay;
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
            'إضافة حجز جديد',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'اختر المستأجر',
                    icon: Icon(Icons.person_outline),
                  ),
                  initialValue: selectedPhone,
                  items: _renters.map((renter) {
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
                      final renter = _renters.firstWhere(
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
                          final date = await _selectDateDual(
                            dialogContext,
                            startDate ?? DateTime.now(),
                          );
                          if (!dialogContext.mounted) return;
                          if (date != null) {
                            setDialogState(() {
                              startDate = date;
                              // إصلاح الخلل: تحديث تاريخ النهاية تلقائياً إذا كان يسبق البداية
                              if (endDate == null ||
                                  endDate!.isBefore(startDate!)) {
                                endDate = startDate;
                              }
                            });
                          }
                        },
                        child: Text(
                          _formatDualDate(startDate, 'البداية'),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12.sp(context)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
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
                          // تحديد تاريخ البداية الحالي ليكون الحد الأدنى الآمن
                          final initialDate =
                              (endDate != null &&
                                  startDate != null &&
                                  !endDate!.isBefore(startDate!))
                              ? endDate!
                              : (startDate ?? DateTime.now());

                          final date = await _selectDateDual(
                            dialogContext,
                            initialDate,
                          );
                          if (!dialogContext.mounted) return;
                          if (date != null) {
                            setDialogState(() {
                              endDate = date;
                            });
                          }
                        },
                        child: Text(
                          _formatDualDate(endDate, 'النهاية'),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12.sp(context)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                MoneyAmountField(
                  controller: priceController,
                  labelText: 'سعر الحجز الإجمالي (ر.س)',
                  icon: Icons.attach_money,
                  errorText: priceError,
                ),
                const SizedBox(height: 16),
                MoneyAmountField(
                  controller: securityDepositController,
                  labelText: 'سعر التأمين (ر.س)',
                  helperText: 'التأمين يُرد للعميل بعد الخروج، وهو غير العربون',
                  icon: Icons.security,
                  allowZero: true,
                  required: false,
                  errorText: depositError,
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

                if (selectedPhone == null) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(content: Text('الرجاء اختيار مستأجر')),
                  );
                  return;
                }
                if (startDate == null || endDate == null) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(content: Text('الرجاء تحديد فترات الحجز')),
                  );
                  return;
                }
                if (endDate!.isBefore(startDate!)) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'تاريخ النهاية يجب أن يكون مساوياً أو بعد تاريخ البداية',
                      ),
                    ),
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

                  await _loadData();
                  if (!mounted) return;
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                  }
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم تسجيل الحجز بنجاح')),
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
          ],
        ),
      ),
    );
  }

  void _showEditBookingDialog(Map<String, dynamic> booking) {
    DateTime? startDate = DateTime.tryParse(booking['start_date']);
    DateTime? endDate = DateTime.tryParse(booking['end_date']);
    final priceController = TextEditingController(
      text: MoneyInput.format(booking['total_price'] as num),
    );
    final securityDepositController = TextEditingController(
      text: MoneyInput.format((booking['security_deposit'] as num?) ?? 0),
    );
    String? priceError;
    String? depositError;
    String selectedStatus = booking['status'] ?? 'confirmed';

    final renter = _renterForPhone(booking['phone']);

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          scrollable: true,
          title: const Text(
            'تعديل الحجز الحالي',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.person_outline,
                    color: context.colors.primary,
                  ),
                  title: Text(
                    'المستأجر',
                    style: TextStyle(
                      fontSize: 12.sp(context),
                      color: context.colors.secondaryText,
                    ),
                  ),
                  subtitle: Text(
                    '${renter['full_name']} (${PhoneInput.display(booking['phone'])})',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const Divider(),
                const SizedBox(height: 8),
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
                          final date = await _selectDateDual(
                            dialogContext,
                            startDate ?? DateTime.now(),
                          );
                          if (!dialogContext.mounted) return;
                          if (date != null) {
                            setDialogState(() {
                              startDate = date;
                              if (endDate == null ||
                                  endDate!.isBefore(startDate!)) {
                                endDate = startDate;
                              }
                            });
                          }
                        },
                        child: Text(
                          _formatDualDate(startDate, 'البداية'),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12.sp(context)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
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
                          final initialDate =
                              (endDate != null &&
                                  startDate != null &&
                                  !endDate!.isBefore(startDate!))
                              ? endDate!
                              : (startDate ?? DateTime.now());

                          final date = await _selectDateDual(
                            dialogContext,
                            initialDate,
                          );
                          if (!dialogContext.mounted) return;
                          if (date != null) {
                            setDialogState(() {
                              endDate = date;
                            });
                          }
                        },
                        child: Text(
                          _formatDualDate(endDate, 'النهاية'),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12.sp(context)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                MoneyAmountField(
                  controller: priceController,
                  labelText: 'سعر الحجز الإجمالي (ر.س)',
                  icon: Icons.attach_money,
                  errorText: priceError,
                ),
                const SizedBox(height: 16),
                MoneyAmountField(
                  controller: securityDepositController,
                  labelText: 'قيمة التأمين (ر.س)',
                  helperText: 'التأمين يُرد للعميل بعد الخروج، وهو غير العربون',
                  icon: Icons.security,
                  allowZero: true,
                  required: false,
                  errorText: depositError,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'حالة الحجز',
                    icon: Icon(Icons.info_outline),
                  ),
                  initialValue: selectedStatus,
                  items: const [
                    DropdownMenuItem(value: 'confirmed', child: Text('مؤكد')),
                    DropdownMenuItem(
                      value: 'pending',
                      child: Text('قيد الانتظار'),
                    ),
                    DropdownMenuItem(value: 'cancelled', child: Text('ملغي')),
                  ],
                  onChanged: (value) => setDialogState(
                    () => selectedStatus = value ?? 'confirmed',
                  ),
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

                if (startDate == null || endDate == null) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(content: Text('الرجاء تحديد فترات الحجز')),
                  );
                  return;
                }
                if (endDate!.isBefore(startDate!)) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'تاريخ النهاية يجب أن يكون مساوياً أو بعد تاريخ البداية',
                      ),
                    ),
                  );
                  return;
                }
                // فحص تعارض المواعيد فقط للحجوزات المؤكدة
                if (selectedStatus == 'confirmed') {
                  final conflict = await dbHelper.hasBookingConflict(
                    startDate!.toString().split(' ')[0],
                    endDate!.toString().split(' ')[0],
                    excludeId: booking['id'],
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
                }

                try {
                  await dbHelper.updateBooking({
                    'id': booking['id'],
                    'phone': booking['phone'],
                    'start_date': startDate!.toString().split(' ')[0],
                    'end_date': endDate!.toString().split(' ')[0],
                    'total_price': price,
                    'security_deposit': securityDeposit,
                    'status': selectedStatus,
                  });

                  await _loadData();
                  if (!dialogContext.mounted) return;
                  Navigator.pop(dialogContext);
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text('تم تعديل بيانات الحجز بنجاح'),
                    ),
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
              child: const Text('حفظ'),
            ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteBooking(int id) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('تأكيد الحذف'),
        content: const Text('هل تريد حذف هذا الحجز نهائياً من قاعدة البيانات؟'),
        actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        actions: [
          overflowSafeDialogActions(
            children: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () async {
              try {
                await dbHelper.deleteBooking(id);
                if (!dialogContext.mounted) return;
                Navigator.pop(dialogContext);
                await _loadData();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم حذف الحجز بنجاح')),
                );
              } on StateError catch (error) {
                if (!dialogContext.mounted) return;
                Navigator.pop(dialogContext);
                if (!mounted) return;
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text(error.message)));
              }
            },
            child: Text(
              'حذف الحجز',
              style: TextStyle(color: context.colors.errorText),
            ),
          ),
            ],
          ),
        ],
      ),
    );
  }

  void _confirmDeleteRenter(String phone) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('تأكيد حذف المستأجر'),
        content: const Text(
          'تحذير: سيؤدي حذف المستأجر إلى إزالة بياناته فقط. إذا كان لديه حجوزات مرتبطة فقد تظهر كـ "غير معروف". هل تريد الاستمرار؟',
        ),
        actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        actions: [
          overflowSafeDialogActions(
            children: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () async {
              try {
                await dbHelper.deleteRenter(phone);
                await _loadData();
                if (!dialogContext.mounted) return;
                Navigator.pop(dialogContext);
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(content: Text('تم حذف المستأجر بنجاح')),
                );
              } catch (e) {
                if (!dialogContext.mounted) return;
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(
                    content: Text('تعذر الحذف لوجود قيود على البيانات'),
                  ),
                );
              }
            },
            child: Text(
              'حذف المستأجر',
              style: TextStyle(color: context.colors.errorText),
            ),
          ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWeekStrip() {
    final anchor = _selectedDay ?? _focusedDay;
    final start = _weekStart(anchor);
    return Row(
      key: const ValueKey('calendarWeekStrip'),
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(child: _buildWeekStripDay(start.add(Duration(days: i)))),
      ],
    );
  }

  Widget _buildWeekStripDay(DateTime day) {
    final selected = isSameDay(_selectedDay, day);
    final booked = _getBookingsForDay(day).isNotEmpty;
    final hijri = HijriCalendar.fromDate(day);
    final keyDate =
        '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Material(
        color: selected ? context.colors.primary : context.colors.surface,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: ValueKey('weekStripDay-$keyDate'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => _selectCalendarDay(day),
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected
                    ? context.colors.primary
                    : context.colors.divider,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    toArabicDigits(hijri.hDay),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14.sp(context),
                      color: selected
                          ? context.colors.onPrimary
                          : context.colors.heading,
                    ),
                  ),
                  Text(
                    '${day.day}',
                    style: TextStyle(
                      fontSize: 11.sp(context),
                      color: selected
                          ? context.colors.onPrimary
                          : context.colors.secondaryText,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: booked
                          ? context.colors.bookedDayMarker
                          : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCalendarDayCell(
    DateTime day, {
    required bool isSelected,
    required bool isToday,
    required bool isOutside,
  }) {
    final hijri = HijriCalendar.fromDate(day);
    final hijriDayStr = toArabicDigits(hijri.hDay);
    final gregorianDayStr = day.day.toString();

    final hasBooking = _getBookingsForDay(day).isNotEmpty;
    final hijriColor = isSelected ? context.colors.onPrimary : context.colors.heading;
    final gregorianColor = isSelected ? context.colors.onPrimary : context.colors.secondaryText;

    BoxDecoration? decoration;
    if (isSelected) {
      decoration = BoxDecoration(
        color: context.colors.primary,
        shape: BoxShape.circle,
      );
    } else if (isToday) {
      decoration = BoxDecoration(
        color: context.colors.selectedSurface,
        shape: BoxShape.circle,
        border: Border.all(color: context.colors.primary, width: 2),
      );
    } else if (hasBooking) {
      decoration = BoxDecoration(
        color: context.colors.warningSurface,
        shape: BoxShape.circle,
        border: Border.all(color: context.colors.warningText, width: 1.5),
      );
    }

    final opacity = isOutside ? 0.55 : 1.0;
    final dayKey =
        '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

    return Opacity(
      key: ValueKey('calendarDay-$dayKey'),
      opacity: opacity,
      child: Container(
        margin: const EdgeInsets.all(3.0),
        alignment: Alignment.center,
        decoration: decoration,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                hijriDayStr,
                style: TextStyle(
                  fontSize: 16.sp(context),
                  fontWeight: FontWeight.bold,
                  color: hijriColor,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                gregorianDayStr,
                style: TextStyle(
                  fontSize: 10.sp(context),
                  color: gregorianColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loadError != null && !_isLoaded) {
      return Scaffold(
        backgroundColor: context.colors.background,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_loadError!),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _loadData,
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

    final todayStr = DateTime.now().toString().split(' ')[0];
    final activeBookingsCount = _bookings
        .where((b) => BookingStatusService.isActive(b, todayStr))
        .length;
    final archivedBookingsCount = _bookings
        .where((b) => !BookingStatusService.isActive(b, todayStr))
        .length;
    final hasDirectoryData = _bookings.isNotEmpty || _renters.isNotEmpty;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    // Keep both Hijri and Gregorian day labels readable at large system text sizes.
    // TableCalendar subtracts the cell margin from rowHeight, so leave enough
    // vertical room instead of shrinking or clipping either date label.
    final calendarRowHeight = (76.0 * textScale).clamp(52.0, 160.0).toDouble();
    final calendarDowHeight = (36.0 * textScale).clamp(28.0, 76.0).toDouble();
    final isCompact = isBookingsCompactLayout(context);

    final directoryPanel = _buildDirectoryPanel(
      activeBookingsCount: activeBookingsCount,
      archivedBookingsCount: archivedBookingsCount,
      hasDirectoryData: hasDirectoryData,
      expandList: !isCompact,
    );
    final calendarPanel = _buildCalendarPanel(
      calendarRowHeight: calendarRowHeight,
      calendarDowHeight: calendarDowHeight,
    );

    if (isCompact) {
      final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
      return Scaffold(
        backgroundColor: context.colors.background,
        resizeToAvoidBottomInset: true,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final columnWidth =
                constraints.maxWidth < bookingsCompactMaxWidth
                ? constraints.maxWidth
                : bookingsCompactMaxWidth;
            return Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                key: const ValueKey('bookingsCompactColumn'),
                width: columnWidth,
                height: constraints.maxHeight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ListView(
                        key: const ValueKey('bookingsCompactScroll'),
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
                        children: [
                          if (_showRentersTab) directoryPanel else calendarPanel,
                          const SizedBox(height: 12),
                          if (_showRentersTab) calendarPanel else directoryPanel,
                        ],
                      ),
                    ),
                    if (!keyboardOpen)
                      Material(
                        key: const ValueKey('bookingsPinnedActionBar'),
                        color: context.colors.background,
                        child: SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                            child: _buildBookingActionButtons(),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    }

    return Scaffold(
      backgroundColor: context.colors.background,
      body: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: MediaQuery.sizeOf(context).width,
          child: Row(
            children: [
              // القسم الأيمن (تيل/سليت) - قائمة البيانات الإجمالية (الحجوزات أو المستأجرين)
              Expanded(
                flex: 2,
                child: directoryPanel,
              ),
              VerticalDivider(
                width: 1,
                thickness: 1,
                color: context.colors.neutralSurface,
              ),
              Expanded(
                flex: 3,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildBookingActionButtons(),
                      const SizedBox(height: 16),
                      calendarPanel,
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBookingActionButtons() {
    final isCompact = isBookingsCompactLayout(context);
    final addBooking = ElevatedButton.icon(
      key: const ValueKey('addBookingButton'),
      onPressed: _showAddBookingDialog,
      icon: const Icon(Icons.add, size: 20),
      label: const Text(
        'تسجيل حجز جديد',
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: context.colors.primary,
        foregroundColor: context.colors.onPrimary,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
    final addRenter = OutlinedButton.icon(
      onPressed: _showAddRenterDialog,
      icon: const Icon(Icons.person_add_outlined, size: 20),
      label: const Text(
        'مستأجر جديد',
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: context.colors.primary,
        side: BorderSide(color: context.colors.primary),
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
    if (isCompact) {
      // Landscape and the 600-wide column can keep both actions on one row.
      // Narrow portrait stays stacked so scale-2 labels still fit.
      if (MediaQuery.sizeOf(context).width >= bookingsCompactMaxWidth) {
        return Row(
          children: [
            Expanded(child: addBooking),
            const SizedBox(width: 12),
            Expanded(child: addRenter),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: double.infinity, child: addBooking),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: addRenter),
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: addBooking),
        const SizedBox(width: 12),
        Expanded(child: addRenter),
      ],
    );
  }

  Widget _buildDirectoryPanel({
    required int activeBookingsCount,
    required int archivedBookingsCount,
    required bool hasDirectoryData,
    required bool expandList,
  }) {
    final list = _showRentersTab ? _buildRentersList() : _buildBookingsList();
    return Container(
      key: _showRentersTab ? _rentersDirectoryKey : null,
      color: context.colors.surface,
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
                      // أزرار التبديل
                      Container(
                        decoration: BoxDecoration(
                          color: context.colors.background,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        padding: const EdgeInsets.all(4),
                        child: Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () =>
                                    setState(() => _showRentersTab = false),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: !_showRentersTab
                                        ? context.colors.primary
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    'الحجوزات (${_bookings.length})',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: !_showRentersTab
                                          ? context.colors.onPrimary
                                          : context.colors.secondaryText,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13.sp(context),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: InkWell(
                                onTap: () =>
                                    setState(() => _showRentersTab = true),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _showRentersTab
                                        ? context.colors.primary
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    'قائمة المستأجرين (${_renters.length})',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: _showRentersTab
                                          ? context.colors.onPrimary
                                          : context.colors.secondaryText,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13.sp(context),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_pendingDepositCount > 0) ...[
                        const SizedBox(height: 8),
                        Material(
                          color: context.colors.warningSurface,
                          borderRadius: BorderRadius.circular(10),
                          child: ListTile(
                            leading: Badge(
                              label: Text('$_pendingDepositCount'),
                              child: Icon(
                                Icons.security,
                                color: context.colors.warningText,
                              ),
                            ),
                            title: const Text('تسوية التأمينات'),
                            subtitle: const Text(
                              'تأمينات بانتظار التسوية',
                            ),
                            trailing: const DisclosureChevron(),
                            onTap: _openDepositSettlements,
                          ),
                        ),
                      ],
                      if (!_showRentersTab && _bookings.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          decoration: BoxDecoration(
                            color: context.colors.background,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: context.colors.divider),
                          ),
                          padding: const EdgeInsets.all(2),
                          child: Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  onTap: () =>
                                      setState(() => _bookingFilter = 'active'),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _bookingFilter == 'active'
                                          ? context.colors.primary
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      'المؤكدة القادمة ($activeBookingsCount)',
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      style: TextStyle(
                                        color: _bookingFilter == 'active'
                                            ? context.colors.onPrimary
                                            : context.colors.secondaryText,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11.sp(context),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: InkWell(
                                  onTap: () => setState(
                                    () => _bookingFilter = 'archived',
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _bookingFilter == 'archived'
                                          ? context.colors.primary
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      'السجل ($archivedBookingsCount)',
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      style: TextStyle(
                                        color: _bookingFilter == 'archived'
                                            ? context.colors.onPrimary
                                            : context.colors.secondaryText,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11.sp(context),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (hasDirectoryData) ...[
                        const SizedBox(height: 12),
                        TextField(
                          onChanged: (value) =>
                              setState(() => _searchQuery = value),
                          decoration: InputDecoration(
                            labelText: 'بحث',
                            hintText: _showRentersTab
                                ? 'بالاسم أو رقم الهاتف'
                                : 'عن حجز بالاسم أو رقم الهاتف',
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: _searchQuery.isEmpty
                                ? null
                                : IconButton(
                                    icon: const Icon(Icons.clear),
                                    onPressed: () =>
                                        setState(() => _searchQuery = ''),
                                  ),
                            filled: true,
                            fillColor: context.colors.background,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(
                                color: context.colors.divider,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (expandList)
                          Expanded(child: list)
                        else
                          list,
                      ] else if (expandList)
                        Expanded(child: _buildDirectoryEmptyState())
                      else
                        _buildDirectoryEmptyState(scrollable: false),
        ],
      ),
    );
  }

  Widget _buildCalendarPanel({
    required double calendarRowHeight,
    required double calendarDowHeight,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
                      // حاوية التقويم
                      Card(
                        color: context.colors.surface,
                        elevation: 1,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12.0),
                          child: Column(
                            children: [
                              // Custom dual date header
                              Builder(
                                builder: (context) {
                                  final header = dualCalendarHeaderText(
                                    _focusedDay,
                                  );

                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4.0,
                                      vertical: 4.0,
                                    ),
                                    child: Row(
                                      children: [
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          icon: Icon(
                                            Icons.chevron_left,
                                            color: context.colors.primary,
                                          ),
                                          onPressed: () {
                                            setState(() {
                                              if (_calendarFormat ==
                                                  CalendarFormat.week) {
                                                _focusedDay = _focusedDay
                                                    .subtract(
                                                      const Duration(days: 7),
                                                    );
                                                _selectedDay = _focusedDay;
                                              } else {
                                                _focusedDay = DateTime(
                                                  _focusedDay.year,
                                                  _focusedDay.month - 1,
                                                );
                                              }
                                            });
                                          },
                                        ),
                                        Expanded(
                                          child: Column(
                                            children: [
                                              Text(
                                                header.gregorianRange,
                                                key: const ValueKey(
                                                  'calendarGregorianRange',
                                                ),
                                                textAlign: TextAlign.center,
                                                softWrap: true,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  color: context.colors.heading,
                                                  fontSize: 13.sp(context),
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                header.hijriRange,
                                                key: const ValueKey(
                                                  'calendarHijriRange',
                                                ),
                                                textAlign: TextAlign.center,
                                                softWrap: true,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  color: context
                                                      .colors
                                                      .primaryPressed,
                                                  fontSize: 12.sp(context),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          icon: Icon(
                                            Icons.chevron_right,
                                            color: context.colors.primary,
                                          ),
                                          onPressed: () {
                                            setState(() {
                                              if (_calendarFormat ==
                                                  CalendarFormat.week) {
                                                _focusedDay = _focusedDay.add(
                                                  const Duration(days: 7),
                                                );
                                                _selectedDay = _focusedDay;
                                              } else {
                                                _focusedDay = DateTime(
                                                  _focusedDay.year,
                                                  _focusedDay.month + 1,
                                                );
                                              }
                                            });
                                          },
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                              const Divider(height: 16, thickness: 1),
                              SizedBox(
                                width: double.infinity,
                                child: SegmentedButton<CalendarFormat>(
                                  key: const ValueKey('calendarFormatToggle'),
                                  showSelectedIcon: false,
                                  segments: const [
                                    ButtonSegment<CalendarFormat>(
                                      value: CalendarFormat.month,
                                      label: Text('شهر'),
                                    ),
                                    ButtonSegment<CalendarFormat>(
                                      value: CalendarFormat.week,
                                      label: Text('أسبوع'),
                                    ),
                                  ],
                                  selected: {_calendarFormat},
                                  onSelectionChanged: (selection) {
                                    setState(() {
                                      _calendarFormat = selection.first;
                                    });
                                  },
                                ),
                              ),
                              const SizedBox(height: 8),
                              _buildWeekStrip(),
                              const SizedBox(height: 8),
                              TableCalendar(
                                key: const ValueKey('mainCalendar'),
                                firstDay: DateTime.utc(2020, 1, 1),
                                lastDay: DateTime.utc(2050, 12, 31),
                                focusedDay: _focusedDay,
                                selectedDayPredicate: (day) =>
                                    isSameDay(_selectedDay, day),
                                eventLoader: _getBookingsForDay,
                                onDaySelected: (selectedDay, focusedDay) {
                                  _selectCalendarDay(selectedDay);
                                  setState(() {
                                    _focusedDay = focusedDay;
                                  });
                                },
                                onPageChanged: (focusedDay) {
                                  setState(() {
                                    _focusedDay = focusedDay;
                                    if (_calendarFormat == CalendarFormat.week) {
                                      _selectedDay = focusedDay;
                                    }
                                  });
                                },
                                calendarFormat: _calendarFormat,
                                availableCalendarFormats: const {
                                  CalendarFormat.month: 'شهر',
                                  CalendarFormat.week: 'أسبوع',
                                },
                                locale: 'ar_AE',
                                startingDayOfWeek: StartingDayOfWeek.sunday,
                                headerVisible: false,
                                rowHeight: calendarRowHeight,
                                daysOfWeekHeight: calendarDowHeight,
                                daysOfWeekStyle: context.colors.isDark
                                    ? DaysOfWeekStyle(
                                        weekdayStyle: TextStyle(
                                          color: context.colors.secondaryText,
                                        ),
                                        weekendStyle: TextStyle(
                                          color: context.colors.secondaryText,
                                        ),
                                      )
                                    : const DaysOfWeekStyle(),
                                calendarBuilders: CalendarBuilders(
                                  defaultBuilder: (context, day, focusedDay) {
                                    return _buildCalendarDayCell(
                                      day,
                                      isSelected: false,
                                      isToday: false,
                                      isOutside: false,
                                    );
                                  },
                                  selectedBuilder: (context, day, focusedDay) {
                                    return _buildCalendarDayCell(
                                      day,
                                      isSelected: true,
                                      isToday: false,
                                      isOutside: false,
                                    );
                                  },
                                  todayBuilder: (context, day, focusedDay) {
                                    return _buildCalendarDayCell(
                                      day,
                                      isSelected: false,
                                      isToday: true,
                                      isOutside: false,
                                    );
                                  },
                                  outsideBuilder: (context, day, focusedDay) {
                                    return _buildCalendarDayCell(
                                      day,
                                      isSelected: false,
                                      isToday: false,
                                      isOutside: true,
                                    );
                                  },
                                  markerBuilder: (context, date, events) {
                                    if (events.isNotEmpty) {
                                      return Positioned(
                                        bottom: 4,
                                        child: Container(
                                          width: 5,
                                          height: 5,
                                          decoration: BoxDecoration(
                                            color: context.colors.bookedDayMarker,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                      );
                                    }
                                    return null;
                                  },
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      // عنوان حجوزات اليوم المحدد
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.bookmark_added_outlined,
                            color: context.colors.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _selectedDay == null
                                  ? 'الحجوزات اليومية'
                                  : 'الحجوزات في تاريخ ${_selectedDay.toString().split(' ')[0]}',
                              softWrap: true,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15.sp(context),
                                color: context.colors.heading,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _buildDayBookingsListAdaptive(),
      ],
    );
  }

  Widget _buildDirectoryEmptyState({bool scrollable = true}) {
    final content = Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.people_outline,
            size: 44,
            color: context.colors.primary,
          ),
          const SizedBox(height: 12),
          Text(
            'لا توجد حجوزات أو مستأجرون بعد',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15.sp(context),
              color: context.colors.heading,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'استخدم أزرار الإضافة لإدخال بياناتك. ستظهر القوائم هنا بعد حفظ أول مستأجر أو حجز.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.colors.secondaryText,
              height: 1.45,
              fontSize: 12.sp(context),
            ),
          ),
        ],
      ),
    );
    if (!scrollable) return content;
    return SingleChildScrollView(child: Center(child: content));
  }

  Future<void> _showPaymentActions(Map<String, dynamic> booking) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.receipt_long),
              title: const Text('سجل الدفعات وتصحيحها'),
              onTap: () => Navigator.pop(sheetContext, 'history'),
            ),
            ListTile(
              leading: const Icon(Icons.add_card),
              title: const Text('تسجيل دفعة'),
              onTap: () => Navigator.pop(sheetContext, 'add'),
            ),
            ListTile(
              leading: const Icon(Icons.replay),
              title: const Text('تسجيل استرداد'),
              onTap: () => Navigator.pop(sheetContext, 'refund'),
            ),
            ListTile(
              leading: const Icon(Icons.security),
              title: const Text('سجل التأمين'),
              onTap: () => Navigator.pop(sheetContext, 'deposit'),
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('مشاركة تأكيد الحجز'),
              onTap: () => Navigator.pop(sheetContext, 'share'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'add') {
      await _showAddPaymentDialog(booking);
    } else if (action == 'history' || action == 'refund') {
      await showDialog<void>(
        context: context,
        builder: (_) => BookingPaymentsDialog(bookingId: booking['id'] as int),
      );
      if (!mounted) return;
      await _loadData();
    } else if (action == 'deposit') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              DepositLedgerPage(bookingId: booking['id'] as int),
        ),
      );
      if (!mounted) return;
      await _loadData();
    } else if (action == 'share') {
      await _shareBookingConfirmation(booking);
    }
  }

  String _isoDate(DateTime date) {
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  Future<void> _showAddPaymentDialog(Map<String, dynamic> booking) async {
    final bookingId = booking['id'] as int;
    final summary = await dbHelper.queryPaymentSummary(bookingId);
    if (!mounted) return;
    final amountController = TextEditingController();
    final noteController = TextEditingController();
    String method = 'cash';
    DateTime paidAt = DateTime.now();
    String? amountError;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          scrollable: true,
          title: const Text('تسجيل دفعة'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'إجمالي الحجز: ${MoneyInput.format(summary['total']!, withCurrency: true)}',
                ),
                Text('المسدد: ${MoneyInput.format(summary['paid']!, withCurrency: true)}'),
                Text(
                  'المتبقي: ${MoneyInput.format(summary['remaining']!, withCurrency: true)}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: context.colors.primary,
                  ),
                ),
                const SizedBox(height: 12),
                MoneyAmountField(
                  controller: amountController,
                  labelText: 'قيمة الدفعة (ر.س)',
                  errorText: amountError,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration: const InputDecoration(labelText: 'طريقة السداد'),
                  items: const [
                    DropdownMenuItem(value: 'cash', child: Text('نقدي')),
                    DropdownMenuItem(
                      value: 'transfer',
                      child: Text('تحويل بنكي'),
                    ),
                    DropdownMenuItem(value: 'card', child: Text('بطاقة')),
                  ],
                  onChanged: (value) =>
                      setDialogState(() => method = value ?? 'cash'),
                ),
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
                      initialDate: paidAt.isAfter(todayDate) ? todayDate : paidAt,
                      firstDate: DateTime(2020),
                      lastDate: todayDate,
                    );
                    if (!dialogContext.mounted) return;
                    if (date != null) {
                      setDialogState(() => paidAt = date);
                    }
                  },
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text('تاريخ الدفعة: ${_isoDate(paidAt)}'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: noteController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظة (اختياري)',
                  ),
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
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () async {
                applyMoneyFieldFormat(amountController);
                final amountParsed = MoneyInput.parse(amountController.text);
                if (!amountParsed.isValid) {
                  setDialogState(() => amountError = amountParsed.error);
                  return;
                }
                final amount = amountParsed.riyals!;
                final today = DateTime.now();
                final todayDate = DateTime(today.year, today.month, today.day);
                final paidDate = DateTime(
                  paidAt.year,
                  paidAt.month,
                  paidAt.day,
                );
                if (paidDate.isAfter(todayDate)) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    SnackBar(
                      content: Text('لا يمكن تسجيل دفعة بتاريخ مستقبلي.'),
                      backgroundColor: context.colors.errorText,
                    ),
                  );
                  return;
                }
                try {
                  await dbHelper.insertPayment({
                    'booking_id': bookingId,
                    'amount': amount,
                    'paid_at': _isoDate(paidAt),
                    'method': method,
                    'note': noteController.text.trim(),
                  });
                  if (!dialogContext.mounted) return;
                  Navigator.pop(dialogContext);
                  if (!mounted) return;
                  await _loadData();
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم تسجيل الدفعة بنجاح.')),
                  );
                } on ArgumentError catch (error) {
                  if (!dialogContext.mounted) return;
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    SnackBar(
                      content: Text(
                        error.message?.toString() ?? 'تعذر تسجيل الدفعة.',
                      ),
                      backgroundColor: context.colors.errorText,
                    ),
                  );
                } on StateError catch (error) {
                  if (!dialogContext.mounted) return;
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    SnackBar(
                      content: Text(error.message),
                      backgroundColor: context.colors.errorText,
                    ),
                  );
                }
              },
              child: const Text('حفظ الدفعة'),
            ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _bookingStatusBadge(String? status) {
    switch (status) {
      case DatabaseHelper.statusConfirmed:
        return const StatusBadge.success(label: 'مؤكد');
      case DatabaseHelper.statusPending:
        return const StatusBadge.warning(label: 'قيد الانتظار');
      case DatabaseHelper.statusCancelled:
        return const StatusBadge.error(label: 'ملغي');
      default:
        return const StatusBadge.neutral(label: 'غير محدد');
    }
  }

  // بناء قائمة الحجوزات العامة (مرتبة من الأحدث إلى الأقدم)
  Widget _buildBookingsList() {
    final todayStr = DateTime.now().toString().split(' ')[0];
    final normalizedQuery = _searchQuery.trim().toLowerCase();
    final filtered = _bookings.where((b) {
      final renter = _renterForPhone(
        b['phone'],
        orElse: const <String, dynamic>{},
      );
      final matchesSearch =
          normalizedQuery.isEmpty ||
          PhoneInput.matchesQuery(b['phone'], _searchQuery) ||
          renter['full_name'].toString().toLowerCase().contains(
            normalizedQuery,
          );
      final isActive = BookingStatusService.isActive(b, todayStr);
      return (_bookingFilter == 'archived' ? !isActive : isActive) &&
          matchesSearch;
    }).toList();

    if (filtered.isEmpty) {
      final empty = Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          _bookingFilter == 'archived'
              ? 'لا توجد حجوزات مؤرشفة'
              : 'لا توجد حجوزات نشطة حالياً',
          textAlign: TextAlign.center,
          style: TextStyle(color: context.colors.secondaryText),
        ),
      );
      return isBookingsCompactLayout(context) ? empty : Center(child: empty);
    }

    final sorted = List<Map<String, dynamic>>.from(filtered)
      ..sort(
        (a, b) =>
            b['start_date'].toString().compareTo(a['start_date'].toString()),
      );

    final isCompact = isBookingsCompactLayout(context);
    return ListView.builder(
      shrinkWrap: isCompact,
      physics: isCompact ? const NeverScrollableScrollPhysics() : null,
      itemCount: sorted.length,
      itemBuilder: (context, index) {
        final booking = sorted[index];
        final renter = _renterForPhone(booking['phone']);

        if (isCompact) {
          return _buildPhoneBookingCard(booking, renter);
        }

        final cardContent = Card(
          elevation: 0,
          color: context.colors.background,
          margin: const EdgeInsets.symmetric(vertical: 4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 12.0,
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              renter['full_name'].toString(),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13.sp(context),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (_bookingFilter == 'archived') ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: context.colors.neutralSurface,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'مكتمل',
                                style: TextStyle(
                                  fontSize: 10.sp(context),
                                  color: context.colors.secondaryText,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Text(
                          'من: ${_formatHijriDateOnlyArabic(booking['start_date'])}',
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 13.sp(context),
                            fontWeight: FontWeight.bold,
                            color: context.colors.secondaryText,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Text(
                          'إلى: ${_formatHijriDateOnlyArabic(booking['end_date'])}',
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 13.sp(context),
                            fontWeight: FontWeight.bold,
                            color: context.colors.secondaryText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: _bookingStatusBadge(
                          booking['status']?.toString(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      FutureBuilder<Map<String, double>>(
                        future: dbHelper.queryPaymentSummary(
                          booking['id'] as int,
                        ),
                        builder: (context, snapshot) {
                          if (!snapshot.hasData) {
                            return const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            );
                          }
                          final summary = snapshot.data!;
                          final remaining = summary['remaining']!;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'الإجمالي: ${MoneyInput.format(summary['total']!, withCurrency: true)}',
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                              Text(
                                'المسدد: ${MoneyInput.format(summary['paid']!, withCurrency: true)}',
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(color: context.colors.successText),
                              ),
                              Text(
                                'المتبقي: ${MoneyInput.format(remaining, withCurrency: true)}',
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: remaining > 0
                                          ? context.colors.warningText
                                          : context.colors.successText,
                                    ),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          IconButton(
                            icon: Icon(
                              Icons.payments_outlined,
                              color: context.colors.primary,
                              size: 18,
                            ),
                            tooltip: 'الدفعات',
                            onPressed: () => _showPaymentActions(booking),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.share_outlined,
                              color: context.colors.primary,
                              size: 18,
                            ),
                            tooltip: 'مشاركة تأكيد الحجز',
                            onPressed: () => _shareBookingConfirmation(booking),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.edit_outlined,
                              color: context.colors.primaryPressed,
                              size: 18,
                            ),
                            onPressed: () => _showEditBookingDialog(booking),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.delete_outline,
                              color: context.colors.errorText,
                              size: 18,
                            ),
                            onPressed: () =>
                                _confirmDeleteBooking(booking['id']),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

        if (_bookingFilter == 'archived') {
          return Opacity(opacity: 0.75, child: cardContent);
        }
        return cardContent;
      },
    );
  }

  Widget _buildPhoneBookingCard(
    Map<String, dynamic> booking,
    Map<String, dynamic> renter,
  ) {
    final amountStyle = tabularAmountStyle(
      Theme.of(context).textTheme.labelMedium,
    );
    return Card(
      elevation: 0,
      color: context.colors.background,
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'استراحة نوره',
              style: TextStyle(
                color: context.colors.secondaryText,
                fontSize: 12.sp(context),
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              renter['full_name'].toString(),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15.sp(context),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              PhoneInput.display(booking['phone']),
              style: tabularAmountStyle(
                TextStyle(
                  color: context.colors.primary,
                  fontSize: 13.sp(context),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'من: ${_formatHijriDateOnlyArabic(booking['start_date'])}',
              style: TextStyle(
                fontSize: 13.sp(context),
                fontWeight: FontWeight.bold,
                color: context.colors.secondaryText,
              ),
            ),
            Text(
              'إلى: ${_formatHijriDateOnlyArabic(booking['end_date'])}',
              style: TextStyle(
                fontSize: 13.sp(context),
                fontWeight: FontWeight.bold,
                color: context.colors.secondaryText,
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _bookingStatusBadge(booking['status']?.toString()),
            ),
            const SizedBox(height: 8),
            FutureBuilder<Map<String, double>>(
              future: dbHelper.queryPaymentSummary(booking['id'] as int),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  );
                }
                final summary = snapshot.data!;
                final remaining = summary['remaining']!;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'الإجمالي: ${MoneyInput.format(summary['total']!, withCurrency: true)}',
                      style: amountStyle,
                    ),
                    Text(
                      'المسدد: ${MoneyInput.format(summary['paid']!, withCurrency: true)}',
                      style: amountStyle.copyWith(color: context.colors.successText),
                    ),
                    Text(
                      'المتبقي: ${MoneyInput.format(remaining, withCurrency: true)}',
                      style: amountStyle.copyWith(
                        color: remaining > 0
                            ? context.colors.warningText
                            : context.colors.successText,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                IconButton(
                  icon: Icon(
                    Icons.payments_outlined,
                    color: context.colors.primary,
                    size: 18,
                  ),
                  tooltip: 'الدفعات',
                  onPressed: () => _showPaymentActions(booking),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                ),
                IconButton(
                  icon: Icon(
                    Icons.share_outlined,
                    color: context.colors.primary,
                    size: 18,
                  ),
                  tooltip: 'مشاركة تأكيد الحجز',
                  onPressed: () => _shareBookingConfirmation(booking),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                ),
                IconButton(
                  icon: Icon(
                    Icons.edit_outlined,
                    color: context.colors.primaryPressed,
                    size: 18,
                  ),
                  onPressed: () => _showEditBookingDialog(booking),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                ),
                IconButton(
                  icon: Icon(
                    Icons.delete_outline,
                    color: context.colors.errorText,
                    size: 18,
                  ),
                  onPressed: () => _confirmDeleteBooking(booking['id']),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // بناء قائمة المستأجرين العامة (مرتبة حسب الأكثر نشاطاً)
  Widget _buildRentersList() {
    if (_renters.isEmpty) {
      const empty = Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'لا توجد مستأجرين مسجلين بعد',
          textAlign: TextAlign.center,
        ),
      );
      return isBookingsCompactLayout(context)
          ? empty
          : const Center(child: empty);
    }
    final normalizedQuery = _searchQuery.trim().toLowerCase();
    final matchingRenters = _renters.where((renter) {
      return normalizedQuery.isEmpty ||
          renter['full_name'].toString().toLowerCase().contains(
            normalizedQuery,
          ) ||
          PhoneInput.matchesQuery(renter['phone'], _searchQuery);
    }).toList();
    final sorted = List<Map<String, dynamic>>.from(matchingRenters)
      ..sort((a, b) {
        final countA = (a['rental_count'] as num?)?.toInt() ?? 0;
        final countB = (b['rental_count'] as num?)?.toInt() ?? 0;
        return countB.compareTo(countA);
      });
    final isCompact = isBookingsCompactLayout(context);
    return ListView.builder(
      shrinkWrap: isCompact,
      physics: isCompact ? const NeverScrollableScrollPhysics() : null,
      itemCount: sorted.length,
      itemBuilder: (context, index) {
        final renter = sorted[index];
        final phone = renter['phone']?.toString() ?? '';
        final bookingCount = (renter['rental_count'] as num?)?.toInt() ?? 0;
        return Card(
          key: ValueKey('renterRow-$phone'),
          elevation: 0,
          color: context.colors.background,
          margin: const EdgeInsets.symmetric(vertical: 4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: context.colors.infoSurface,
              foregroundColor: context.colors.infoText,
              child: Icon(Icons.person, size: 18),
            ),
            title: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 4,
              children: [
                Text(
                  renter['full_name'].toString(),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.sp(context),
                  ),
                ),
                if (renter['notes'] != null &&
                    renter['notes'].toString().trim().isNotEmpty)
                  Tooltip(
                    message: 'توجد ملاحظات على العميل',
                    child: Icon(
                      Icons.warning_amber_rounded,
                      color: context.colors.errorText,
                      size: 16,
                    ),
                  ),
                if ((renter['rating'] != null &&
                        (renter['rating'] as num) >= 4) ||
                    (renter['rental_count'] != null &&
                        (renter['rental_count'] as num) >= 3))
                  Tooltip(
                    message: 'عميل مميز وموثوق',
                    child: Icon(
                      Icons.verified,
                      color: context.colors.successText,
                      size: 16,
                    ),
                  ),
              ],
            ),
            subtitle: Text(
              'هاتف: ${PhoneInput.display(renter['phone'])}\nعدد الحجوزات: $bookingCount',
              style: TextStyle(fontSize: 11.sp(context)),
            ),
            isThreeLine: true,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: Icon(
                    Icons.edit_outlined,
                    color: context.colors.primaryPressed,
                    size: 18,
                  ),
                  onPressed: () => _showEditRenterDialog(renter),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  icon: Icon(
                    Icons.delete_outline,
                    color: context.colors.errorText,
                    size: 18,
                  ),
                  onPressed: () => _confirmDeleteRenter(renter['phone']),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDayBookingsListAdaptive() {
    if (_selectedDay == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: context.colors.divider),
        ),
        child: Text(
          'يرجى تحديد يوم من التقويم',
          textAlign: TextAlign.center,
          style: TextStyle(color: context.colors.secondaryText),
        ),
      );
    }

    final bookingsOnDay = _getBookingsForDay(_selectedDay!)
      ..sort(
        (a, b) =>
            b['start_date'].toString().compareTo(a['start_date'].toString()),
      );

    if (bookingsOnDay.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: context.colors.divider),
        ),
        child: Text(
          'لا توجد حجوزات في هذا اليوم',
          textAlign: TextAlign.center,
          style: TextStyle(color: context.colors.secondaryText),
        ),
      );
    }

    return Column(
      children: bookingsOnDay.map((booking) {
        final renter = _renterForPhone(booking['phone']);

        return Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: context.colors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: context.colors.primary.withAlpha(51),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: context.colors.dropShadow,
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        backgroundColor: context.colors.primary,
                        foregroundColor: context.colors.onPrimary,
                        radius: 18,
                        child: Icon(Icons.vpn_key_outlined, size: 18),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: booking['status'] == 'cancelled'
                              ? context.colors.statusCancelledSurface
                              : (booking['status'] == 'pending'
                                    ? context.colors.statusPendingSurface
                                    : context.colors.statusConfirmedSurface),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          booking['status'] == 'cancelled'
                              ? 'ملغي'
                              : (booking['status'] == 'pending'
                                    ? 'قيد الانتظار'
                                    : 'مؤكد'),
                          style: TextStyle(
                            color: booking['status'] == 'cancelled'
                                ? context.colors.errorText
                                : (booking['status'] == 'pending'
                                      ? context.colors.warningText
                                      : context.colors.successText),
                            fontSize: 12.sp(context),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 4,
                    children: [
                      IconButton(
                        icon: Icon(
                          Icons.share_outlined,
                          color: context.colors.primary,
                          size: 20,
                        ),
                        tooltip: 'مشاركة تأكيد الحجز',
                        onPressed: () => _shareBookingConfirmation(booking),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.edit_outlined,
                          color: context.colors.primaryPressed,
                          size: 20,
                        ),
                        onPressed: () => _showEditBookingDialog(booking),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.delete_outline,
                          color: context.colors.errorText,
                          size: 20,
                        ),
                        onPressed: () => _confirmDeleteBooking(booking['id']),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const Divider(height: 24),
              if (isBookingsCompactLayout(context)) ...[
                Text(
                  'اسم المستأجر:',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16.sp(context),
                    color: context.colors.fieldBorder,
                  ),
                ),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  children: [
                    Text(
                      renter['full_name'].toString(),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18.sp(context),
                        color: context.colors.heading,
                      ),
                    ),
                    if (renter['notes'] != null &&
                        renter['notes'].toString().trim().isNotEmpty)
                      Tooltip(
                        message: 'توجد ملاحظات على العميل',
                        child: Icon(
                          Icons.warning_amber_rounded,
                          color: context.colors.errorText,
                          size: 20,
                        ),
                      ),
                    if ((renter['rating'] != null &&
                            (renter['rating'] as num) >= 4) ||
                        (renter['rental_count'] != null &&
                            (renter['rental_count'] as num) >= 3))
                      Tooltip(
                        message: 'عميل مميز وموثوق',
                        child: Icon(
                          Icons.verified,
                          color: context.colors.successText,
                          size: 20,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'رقم التواصل:',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16.sp(context),
                    color: context.colors.fieldBorder,
                  ),
                ),
                Text(
                  PhoneInput.display(booking['phone']),
                  style: tabularAmountStyle(
                    TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18.sp(context),
                      color: context.colors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'فترة الحجز:',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16.sp(context),
                    color: context.colors.fieldBorder,
                  ),
                ),
                Text(
                  'من: ${_formatDateString(booking['start_date'])}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15.sp(context),
                    color: context.colors.secondaryText,
                  ),
                ),
                Text(
                  'إلى: ${_formatDateString(booking['end_date'])}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15.sp(context),
                    color: context.colors.secondaryText,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'قيمة الحجز:',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16.sp(context),
                    color: context.colors.fieldBorder,
                  ),
                ),
                Text(
                  MoneyInput.format(
                    (booking['total_price'] as num?) ?? 0,
                    withCurrency: true,
                  ),
                  style: tabularAmountStyle(
                    TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18.sp(context),
                      color: context.colors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'قيمة التأمين:',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16.sp(context),
                    color: context.colors.fieldBorder,
                  ),
                ),
                Text(
                  MoneyInput.format(
                    (booking['security_deposit'] as num?) ?? 0,
                    withCurrency: true,
                  ),
                  style: tabularAmountStyle(
                    TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18.sp(context),
                      color: context.colors.primary,
                    ),
                  ),
                ),
              ] else ...[
              Row(
                children: [
                  Text(
                    'اسم المستأجر: ',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16.sp(context),
                      color: context.colors.fieldBorder,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      renter['full_name'].toString(),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18.sp(context),
                        color: context.colors.heading,
                      ),
                    ),
                  ),
                  if (renter['notes'] != null &&
                      renter['notes'].toString().trim().isNotEmpty)
                    Tooltip(
                      message: 'توجد ملاحظات على العميل',
                      child: Icon(
                        Icons.warning_amber_rounded,
                        color: context.colors.errorText,
                        size: 20,
                      ),
                    ),
                  const SizedBox(width: 4),
                  if ((renter['rating'] != null &&
                          (renter['rating'] as num) >= 4) ||
                      (renter['rental_count'] != null &&
                          (renter['rental_count'] as num) >= 3))
                    Tooltip(
                      message: 'عميل مميز وموثوق',
                      child: Icon(
                        Icons.verified,
                        color: context.colors.successText,
                        size: 20,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    'رقم التواصل: ',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16.sp(context),
                      color: context.colors.fieldBorder,
                    ),
                  ),
                  Flexible(
                    child: Text(
                      PhoneInput.display(booking['phone']),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18.sp(context),
                        color: context.colors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    'فترة الحجز: ',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16.sp(context),
                      color: context.colors.fieldBorder,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'من: ${_formatDateString(booking['start_date'])}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15.sp(context),
                            color: context.colors.secondaryText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'إلى: ${_formatDateString(booking['end_date'])}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15.sp(context),
                            color: context.colors.secondaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    'قيمة الحجز: ',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16.sp(context),
                      color: context.colors.fieldBorder,
                    ),
                  ),
                  Flexible(
                    child: Text(
                      MoneyInput.format(
                        (booking['total_price'] as num?) ?? 0,
                        withCurrency: true,
                      ),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18.sp(context),
                        color: context.colors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    'قيمة التأمين: ',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16.sp(context),
                      color: context.colors.fieldBorder,
                    ),
                  ),
                  Flexible(
                    child: Text(
                      MoneyInput.format(
                        (booking['security_deposit'] as num?) ?? 0,
                        withCurrency: true,
                      ),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18.sp(context),
                        color: context.colors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              ],
            ],
          ),
        );
      }).toList(),
    );
  }
}

class HijriDatePickerDialog extends StatefulWidget {
  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;

  const HijriDatePickerDialog({
    super.key,
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
  });

  @override
  State<HijriDatePickerDialog> createState() => _HijriDatePickerDialogState();
}

class _HijriDatePickerDialogState extends State<HijriDatePickerDialog> {
  late int _selectedYear;
  late int _selectedMonth;
  late int _selectedDay;

  @override
  void initState() {
    super.initState();
    final hijri = HijriCalendar.fromDate(widget.initialDate);
    _selectedYear = hijri.hYear;
    _selectedMonth = hijri.hMonth;
    _selectedDay = hijri.hDay;
  }

  void _nextMonth() {
    setState(() {
      if (_selectedMonth == 12) {
        _selectedMonth = 1;
        _selectedYear++;
      } else {
        _selectedMonth++;
      }
      final maxDays = HijriCalendar().getDaysInMonth(
        _selectedYear,
        _selectedMonth,
      );
      if (_selectedDay > maxDays) {
        _selectedDay = maxDays;
      }
    });
  }

  void _previousMonth() {
    setState(() {
      if (_selectedMonth == 1) {
        _selectedMonth = 12;
        _selectedYear--;
      } else {
        _selectedMonth--;
      }
      final maxDays = HijriCalendar().getDaysInMonth(
        _selectedYear,
        _selectedMonth,
      );
      if (_selectedDay > maxDays) {
        _selectedDay = maxDays;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final daysInMonth = HijriCalendar().getDaysInMonth(
      _selectedYear,
      _selectedMonth,
    );
    final firstDayGregorian = HijriCalendar().hijriToGregorian(
      _selectedYear,
      _selectedMonth,
      1,
    );
    final startOffset = firstDayGregorian.weekday % 7;

    const weekdayNames = ['ح', 'ن', 'ث', 'ر', 'خ', 'ج', 'س'];

    return AlertDialog(
      scrollable: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      backgroundColor: context.colors.surface,
      titlePadding: const EdgeInsets.all(16),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: Icon(Icons.chevron_left, color: context.colors.primary),
            onPressed: _previousMonth,
          ),
          Text(
            '${getArabicHijriMonthName(_selectedMonth)} ${toArabicDigits(_selectedYear)}',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16.sp(context),
              color: context.colors.primary,
            ),
          ),
          IconButton(
            icon: Icon(Icons.chevron_right, color: context.colors.primary),
            onPressed: _nextMonth,
          ),
        ],
      ),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: weekdayNames.map((day) {
                return Expanded(
                  child: Center(
                    child: Text(
                      day,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12.sp(context),
                        color: context.colors.secondaryText,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const Divider(height: 12, thickness: 1),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
              ),
              itemCount: startOffset + daysInMonth,
              itemBuilder: (context, index) {
                if (index < startOffset) {
                  return const SizedBox.shrink();
                }
                final dayNum = index - startOffset + 1;
                final isSelected = dayNum == _selectedDay;

                return InkWell(
                  onTap: () {
                    setState(() {
                      _selectedDay = dayNum;
                    });
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    alignment: Alignment.center,
                    decoration: isSelected
                        ? BoxDecoration(
                            color: context.colors.primary,
                            shape: BoxShape.circle,
                          )
                        : null,
                    child: Text(
                      toArabicDigits(dayNum),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14.sp(context),
                        color: isSelected ? context.colors.onPrimary : context.colors.hijriUnselectedDay,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      actions: [
        overflowSafeDialogActions(
          children: [
        TextButton(
          onPressed: () => Navigator.pop(context, null),
          child: Text(
            'إلغاء',
            style: TextStyle(color: context.colors.secondaryText),
          ),
        ),
        ElevatedButton(
          onPressed: () {
            final targetGregorian = HijriCalendar().hijriToGregorian(
              _selectedYear,
              _selectedMonth,
              _selectedDay,
            );
            Navigator.pop(context, targetGregorian);
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: context.colors.primary,
            foregroundColor: context.colors.onPrimary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: const Text('تأكيد'),
        ),
          ],
        ),
      ],
    );
  }
}
