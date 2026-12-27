import 'package:flutter_test/flutter_test.dart';
import 'package:resthouse_app/services/financial_summary_service.dart';

void main() {
  test('يحسب المؤشرات من الحجوزات غير الملغاة والدفعات المؤكدة بما فيها الملغاة', () {
    final summary = FinancialSummaryService.calculate(
      bookings: [
        {
          'id': 1,
          'status': 'confirmed',
          'total_price': 1000.0,
          'security_deposit': 200.0,
          'deposit_status': 'pending',
          'start_date': '2026-08-10',
        },
        {
          'id': 2,
          'status': 'cancelled',
          'total_price': 500.0,
          'security_deposit': 0.0,
          'deposit_status': 'pending',
          'start_date': '2026-08-10',
        },
      ],
      expenses: [
        {'amount': 100.0, 'date': '2026-08-12'},
      ],
      payments: [
        {
          'booking_id': 1,
          'amount': 400.0,
          'paid_at': '2026-08-09',
          'status': 'confirmed',
        },
        {
          'booking_id': 2,
          'amount': 500.0,
          'paid_at': '2026-08-09',
          'status': 'confirmed',
        },
      ],
    );

    expect(summary.activeBookings, 1);
    expect(summary.bookingsValue, 1000.0);
    expect(summary.receivedPayments, 900.0);
    expect(summary.outstandingBalance, 600.0);
    expect(summary.pendingDeposits, 200.0);
    expect(summary.expenses, 100.0);
    expect(summary.netCash, 800.0);
    expect(summary.monthlyBookingsValue['2026-08'], 1000.0);
    expect(summary.monthlyReceived['2026-08'], 900.0);
  });

  test('إلغاء حجز مدفوع يبقي المقبوض وصافي النقد ويزيل قيمة الحجز والمتبقي', () {
    final bookings = [
      {
        'id': 1,
        'status': 'confirmed',
        'total_price': 800.0,
        'security_deposit': 0.0,
        'deposit_status': 'pending',
        'start_date': '2026-08-10',
      },
    ];
    final payments = [
      {
        'booking_id': 1,
        'amount': 800.0,
        'paid_at': '2026-08-09',
        'status': 'confirmed',
      },
    ];
    final expenses = [
      {'amount': 50.0, 'date': '2026-08-12'},
    ];

    final before = FinancialSummaryService.calculate(
      bookings: bookings,
      expenses: expenses,
      payments: payments,
    );
    expect(before.receivedPayments, 800.0);
    expect(before.netCash, 750.0);
    expect(before.bookingsValue, 800.0);
    expect(before.outstandingBalance, 0.0);

    final after = FinancialSummaryService.calculate(
      bookings: [
        {...bookings.first, 'status': 'cancelled'},
      ],
      expenses: expenses,
      payments: payments,
    );
    expect(after.receivedPayments, 800.0);
    expect(after.netCash, 750.0);
    expect(after.bookingsValue, 0.0);
    expect(after.outstandingBalance, 0.0);
  });

  test('يستبعد الدفعات الملغاة من المقبوض والمتبقي وصافي النقد', () {
    final summary = FinancialSummaryService.calculate(
      bookings: [
        {
          'id': 1,
          'status': 'confirmed',
          'total_price': 1000.0,
          'security_deposit': 0.0,
          'deposit_status': 'pending',
          'start_date': '2026-08-10',
        },
      ],
      expenses: [
        {'amount': 100.0, 'date': '2026-08-12'},
      ],
      payments: [
        {
          'booking_id': 1,
          'amount': 400.0,
          'paid_at': '2026-08-09',
          'status': 'confirmed',
        },
        {
          'booking_id': 1,
          'amount': 300.0,
          'paid_at': '2026-08-09',
          'status': 'voided',
        },
      ],
    );

    expect(summary.receivedPayments, 400.0);
    expect(summary.outstandingBalance, 600.0);
    expect(summary.netCash, 300.0);
  });

  test('المتبقي يُحسب لكل حجز بحد أدنى صفر ثم يُجمع', () {
    final summary = FinancialSummaryService.calculate(
      bookings: [
        {
          'id': 1,
          'status': 'confirmed',
          'total_price': 100.0,
          'security_deposit': 0.0,
          'deposit_status': 'pending',
          'start_date': '2026-08-10',
        },
        {
          'id': 2,
          'status': 'pending',
          'total_price': 300.0,
          'security_deposit': 0.0,
          'deposit_status': 'pending',
          'start_date': '2026-08-11',
        },
      ],
      expenses: const [],
      payments: [
        {
          'booking_id': 1,
          'amount': 200.0,
          'paid_at': '2026-08-09',
          'status': 'confirmed',
        },
      ],
    );

    // بدون حد أدنى لكل حجز يصبح المتبقي 200، والصحيح 0 + 300.
    expect(summary.bookingsValue, 400.0);
    expect(summary.receivedPayments, 200.0);
    expect(summary.outstandingBalance, 300.0);
  });

  test(
    'الفترة ترشح المقبوض بتاريخ الدفعة والمصروف بتاريخ المصروف وقيمة الحجز بتاريخ البداية',
    () {
      final bookings = [
        {
          'id': 1,
          'status': 'confirmed',
          'total_price': 1000.0,
          'security_deposit': 0.0,
          'deposit_status': 'pending',
          'start_date': '2026-08-10',
        },
      ];
      final payments = [
        {
          'booking_id': 1,
          'amount': 400.0,
          'paid_at': '2026-09-02',
          'status': 'confirmed',
        },
      ];
      final expenses = [
        {'amount': 70.0, 'date': '2026-08-20'},
        {'amount': 30.0, 'date': '2026-09-05'},
      ];

      final august = FinancialSummaryService.calculate(
        bookings: bookings,
        expenses: expenses,
        payments: payments,
        year: 2026,
        months: {8},
      );
      expect(august.bookingsValue, 1000.0);
      expect(august.receivedPayments, 0.0);
      expect(august.outstandingBalance, 600.0);
      expect(august.expenses, 70.0);
      expect(august.netCash, -70.0);

      final september = FinancialSummaryService.calculate(
        bookings: bookings,
        expenses: expenses,
        payments: payments,
        year: 2026,
        months: {9},
      );
      expect(september.bookingsValue, 0.0);
      expect(september.receivedPayments, 400.0);
      expect(september.outstandingBalance, 0.0);
      expect(september.expenses, 30.0);
      expect(september.netCash, 370.0);
    },
  );

  test('مثال كانون الأول/كانون الثاني يفصل المقبوض عن قيمة الحجز والمتبقي', () {
    final bookings = [
      {
        'id': 1,
        'status': 'confirmed',
        'total_price': 2000.0,
        'security_deposit': 0.0,
        'deposit_status': 'pending',
        'start_date': '2027-01-05',
      },
    ];
    final payments = [
      {
        'booking_id': 1,
        'amount': 500.0,
        'paid_at': '2026-12-25',
        'status': 'confirmed',
      },
    ];

    final december = FinancialSummaryService.calculate(
      bookings: bookings,
      expenses: const [],
      payments: payments,
      year: 2026,
      months: {12},
    );
    expect(december.netReceived, 500.0);
    expect(december.bookingsValue, 0.0);
    expect(december.outstandingBalance, 0.0);
    expect(december.outstandingAllPeriods, 1500.0);

    final january = FinancialSummaryService.calculate(
      bookings: bookings,
      expenses: const [],
      payments: payments,
      year: 2027,
      months: {1},
    );
    expect(january.bookingsValue, 2000.0);
    expect(january.netReceived, 0.0);
    expect(january.outstandingBalance, 1500.0);
  });

  test('الاسترداد يخفض صافي المقبوض والصافي بعد المصروفات حسب تاريخ الاسترداد', () {
    final bookings = [
      {
        'id': 1,
        'status': 'cancelled',
        'total_price': 800.0,
        'security_deposit': 0.0,
        'deposit_status': 'pending',
        'start_date': '2026-08-10',
      },
    ];
    final payments = [
      {
        'booking_id': 1,
        'amount': 800.0,
        'paid_at': '2026-08-09',
        'status': 'confirmed',
      },
    ];
    final refunds = [
      {
        'booking_id': 1,
        'amount': 300.0,
        'refunded_at': '2026-09-02',
        'reason': 'إلغاء بعد الدفع',
      },
    ];
    final expenses = [
      {'amount': 50.0, 'date': '2026-08-12'},
    ];

    final august = FinancialSummaryService.calculate(
      bookings: bookings,
      expenses: expenses,
      payments: payments,
      refunds: refunds,
      year: 2026,
      months: {8},
    );
    expect(august.grossReceived, 800.0);
    expect(august.refundsTotal, 0.0);
    expect(august.netReceived, 800.0);
    expect(august.netCash, 750.0);

    final september = FinancialSummaryService.calculate(
      bookings: bookings,
      expenses: expenses,
      payments: payments,
      refunds: refunds,
      year: 2026,
      months: {9},
    );
    expect(september.grossReceived, 0.0);
    expect(september.refundsTotal, 300.0);
    expect(september.netReceived, -300.0);
    expect(september.netCash, -300.0);
    expect(september.bookingsValue, 0.0);
  });

  test('مجاميع الرسم الشهري تطابق بطاقات المقبوض والمصروفات', () {
    final summary = FinancialSummaryService.calculate(
      bookings: [
        {
          'id': 1,
          'status': 'confirmed',
          'total_price': 1000.0,
          'start_date': '2026-08-10',
        },
      ],
      expenses: [
        {'amount': 40.0, 'date': '2026-08-12'},
        {'amount': 10.0, 'date': '2026-09-01'},
      ],
      payments: [
        {
          'booking_id': 1,
          'amount': 400.0,
          'paid_at': '2026-08-09',
          'status': 'confirmed',
        },
        {
          'booking_id': 1,
          'amount': 200.0,
          'paid_at': '2026-09-03',
          'status': 'confirmed',
        },
      ],
      refunds: [
        {
          'booking_id': 1,
          'amount': 50.0,
          'refunded_at': '2026-08-20',
          'reason': 'تعديل',
        },
      ],
      year: 2026,
      months: {8, 9},
    );

    final chartReceived =
        (summary.monthlyNetReceived['2026-08'] ?? 0) +
        (summary.monthlyNetReceived['2026-09'] ?? 0);
    final chartExpenses =
        (summary.monthlyExpenses['2026-08'] ?? 0) +
        (summary.monthlyExpenses['2026-09'] ?? 0);
    expect(chartReceived, summary.netReceived);
    expect(chartExpenses, summary.expenses);
    expect(summary.monthlyNetReceived['2026-08'], 350.0);
    expect(summary.netReceived, 550.0);
  });

  test('خصم التأمين يُعرض مستقلاً ولا يدخل الصافي أو المقبوض أو المحتجز', () {
    final summary = FinancialSummaryService.calculate(
      bookings: [
        {
          'id': 1,
          'status': 'confirmed',
          'total_price': 1000.0,
          'security_deposit': 300.0,
          'deposit_status': 'pending',
          'start_date': '2026-08-10',
        },
      ],
      expenses: [
        {'amount': 40.0, 'date': '2026-08-12'},
      ],
      payments: [
        {
          'booking_id': 1,
          'amount': 200.0,
          'paid_at': '2026-08-09',
          'status': 'confirmed',
        },
      ],
      depositEvents: [
        {
          'booking_id': 1,
          'type': 'collected',
          'amount': 300.0,
          'event_date': '2026-08-09',
          'voided': 0,
        },
        {
          'booking_id': 1,
          'type': 'deducted',
          'amount': 80.0,
          'event_date': '2026-08-11',
          'reason': 'تلف',
          'voided': 0,
        },
      ],
    );

    expect(summary.netReceived, 200.0);
    expect(summary.heldDeposits, 220.0);
    expect(summary.deductedDeposits, 80.0);
    expect(summary.netCash, 160.0);
    expect(summary.outstandingBalance, 800.0);
  });

  test(
    'مع خصم تأمين حاضر يبقى صافي النقد إيجاراً فقط ويُبلَّغ الخصم مستقلاً',
    () {
      final summary = FinancialSummaryService.calculate(
        bookings: [
          {
            'id': 1,
            'status': 'confirmed',
            'total_price': 1000.0,
            'security_deposit': 300.0,
            'deposit_status': 'pending',
            'start_date': '2026-08-10',
          },
        ],
        expenses: [
          {'amount': 50.0, 'date': '2026-08-12'},
        ],
        payments: [
          {
            'booking_id': 1,
            'amount': 400.0,
            'paid_at': '2026-08-09',
            'status': 'confirmed',
          },
        ],
        depositEvents: [
          {
            'booking_id': 1,
            'type': 'collected',
            'amount': 300.0,
            'event_date': '2026-08-09',
            'voided': 0,
          },
          {
            'booking_id': 1,
            'type': 'deducted',
            'amount': 80.0,
            'event_date': '2026-08-11',
            'reason': 'تلف',
            'voided': 0,
          },
        ],
      );

      expect(summary.netReceived, 400.0);
      expect(summary.expenses, 50.0);
      expect(summary.deductedDeposits, 80.0);
      expect(summary.netCash, 350.0);
      expect(summary.netCash, summary.netReceived - summary.expenses);
      expect(summary.heldDeposits, 220.0);
    },
  );
}
