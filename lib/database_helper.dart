import 'package:hijri/hijri_calendar.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'utils/money.dart';
import 'utils/phone_input.dart';

/// Thrown when add/update renter would collide with another stored phone
/// after canonical comparison. Never merges the two rows.
class DuplicateRenterPhoneException implements Exception {
  const DuplicateRenterPhoneException({
    required this.existingName,
    required this.existingPhone,
  });

  final String existingName;
  final String existingPhone;

  String get message => 'هذا الرقم مسجل باسم $existingName';

  @override
  String toString() => message;
}

class DemoDataDeletionResult {
  const DemoDataDeletionResult({
    required this.deletedPayments,
    required this.deletedBookings,
    required this.deletedRenters,
    required this.deletedExpenses,
  });

  final int deletedPayments;
  final int deletedBookings;
  final int deletedRenters;
  final int deletedExpenses;

  int get totalDeleted =>
      deletedPayments + deletedBookings + deletedRenters + deletedExpenses;
}

class LocalDataClearResult {
  const LocalDataClearResult({
    required this.deletedPayments,
    required this.deletedBookings,
    required this.deletedRenters,
    required this.deletedExpenses,
    required this.deletedAuditEvents,
  });

  final int deletedPayments;
  final int deletedBookings;
  final int deletedRenters;
  final int deletedExpenses;
  final int deletedAuditEvents;

  int get totalDeleted =>
      deletedPayments +
      deletedBookings +
      deletedRenters +
      deletedExpenses +
      deletedAuditEvents;
}

/// Arabic copy for the restore flow. Section labels stay local to this flow.
abstract final class BackupRestoreCopy {
  static const invalidFile =
      'هذا الملف ليس نسخة احتياطية صالحة لهذا التطبيق.';
  static const newerVersion =
      'أُنشئت هذه النسخة بإصدار أحدث من التطبيق. حدّث التطبيق ثم أعد المحاولة.';
  static const snapshotCancelled =
      'أُلغيت الاستعادة. لم تتغير بياناتك.';
  static const snapshotSaveFailed =
      'تعذّر حفظ نسخة الأمان، لذلك لم تبدأ الاستعادة. لم تتغير بياناتك.';
  static const restoreFailed =
      'تعذّرت الاستعادة. بقيت بياناتك الحالية كما هي.';
  static const emptyBackup =
      'هذه النسخة فارغة. استعادتها ستحذف جميع بياناتك الحالية.';
  static const restoreProgress = 'جارٍ استعادة البيانات… لا تغلق التطبيق.';
  static const v1AuditMissing =
      'سجل العمليات: غير موجود في هذه النسخة، وسيُحذف السجل الحالي عند الاستعادة.';
  static const legacyRefundsMissing =
      'الاستردادات: غير موجودة في هذه النسخة، وستُستعاد بلا استردادات.';
  static const legacyDepositEventsMissing =
      'سجل التأمين: غير موجود في هذه النسخة، وسيُنشأ من حقول تأمين الحجوزات.';
  static const replaceWarning =
      'ستحل هذه النسخة محل جميع بياناتك الحالية ولن تُدمج معها. أي بيانات غير موجودة فيها ستُحذف من التطبيق. سنطلب منك أولًا حفظ نسخة أمان من بياناتك الحالية، وتبدأ الاستعادة فور حفظها.';

  static String missingSection(String arabicName) =>
      'النسخة الاحتياطية ناقصة: قسم ($arabicName) غير موجود. لم تتغير بياناتك.';

  static String danglingPayments(int count) =>
      'لا يمكن استعادة هذه النسخة: فيها دفعات غير مرتبطة بحجز (العدد: $count). لم تتغير بياناتك.';

  static String sectionLabel(String table) {
    switch (table) {
      case DatabaseHelper.tableRenters:
        return 'المستأجرون';
      case DatabaseHelper.tableBookings:
        return 'الحجوزات';
      case DatabaseHelper.tablePayments:
        return 'الدفعات';
      case DatabaseHelper.tableExpenses:
        return 'المصروفات';
      case DatabaseHelper.tableAuditEvents:
        return 'سجل العمليات';
      case DatabaseHelper.tableRefunds:
        return 'الاستردادات';
      case DatabaseHelper.tableDepositEvents:
        return 'سجل التأمين';
      default:
        return table;
    }
  }
}

/// Counts and money totals extracted from a backup without touching live data.
class BackupPreview {
  const BackupPreview({
    required this.schemaVersion,
    required this.createdAt,
    required this.renterCount,
    required this.bookingCount,
    required this.paymentCount,
    required this.refundCount,
    required this.depositEventCount,
    required this.expenseCount,
    required this.auditEventCount,
    required this.includesAuditHistory,
    required this.includesRefunds,
    required this.includesDepositEvents,
    required this.isEmptyBackup,
    required this.bookingsTotal,
    required this.paymentsTotal,
    required this.refundsTotal,
    required this.depositEventsTotal,
    required this.expensesTotal,
  });

  final int schemaVersion;
  final String? createdAt;
  final int renterCount;
  final int bookingCount;
  final int paymentCount;
  final int refundCount;
  final int depositEventCount;
  final int expenseCount;
  final int auditEventCount;
  final bool includesAuditHistory;
  final bool includesRefunds;
  final bool includesDepositEvents;
  final bool isEmptyBackup;
  final double bookingsTotal;
  final double paymentsTotal;
  final double refundsTotal;
  final double depositEventsTotal;
  final double expensesTotal;
}

class _ParsedBackup {
  const _ParsedBackup({
    required this.schemaVersion,
    required this.renters,
    required this.bookings,
    required this.expenses,
    required this.payments,
    required this.refunds,
    required this.depositEvents,
    required this.auditEvents,
    required this.includesAuditHistory,
    required this.includesRefunds,
    required this.includesDepositEvents,
  });

  final int schemaVersion;
  final List<Map<String, dynamic>> renters;
  final List<Map<String, dynamic>> bookings;
  final List<Map<String, dynamic>> expenses;
  final List<Map<String, dynamic>> payments;
  final List<Map<String, dynamic>> refunds;
  final List<Map<String, dynamic>> depositEvents;
  final List<Map<String, dynamic>> auditEvents;
  final bool includesAuditHistory;
  final bool includesRefunds;
  final bool includesDepositEvents;
}

class DatabaseHelper {
  static const _databaseName = 'resthouse.db';
  static const _databaseVersion = 11;

  /// Current export version. Version 2 adds [tableAuditEvents]. Version 3 adds [tableRefunds]. Version 4 adds [tableDepositEvents].
  static const backupSchemaVersion = 4;

  /// Oldest restore version that still contains every core operational section.
  static const backupSchemaVersionV1 = 1;

  /// Version 2 backups include audit history and restore with zero refunds.
  static const backupSchemaVersionV2 = 2;

  /// Version 3 backups include refunds and restore with synthesized deposit events.
  static const backupSchemaVersionV3 = 3;

  /// Operational tables that every backup (v1 and v2) must include as lists.
  /// This install has no properties/resthouses table; those names are not exported.
  static const coreBackupTables = <String>[
    tableRenters,
    tableBookings,
    tableExpenses,
    tablePayments,
  ];

  static const tableRenters = 'renters';
  static const tableBookings = 'bookings';
  static const tableExpenses = 'expenses';
  static const tablePayments = 'payments';
  static const tableRefunds = 'refunds';
  static const tableDepositEvents = 'deposit_events';
  static const tableAuditEvents = 'audit_events';

  static const depositCollected = 'collected';
  static const depositEventDeducted = 'deducted';
  static const depositEventRefunded = 'refunded';

  static const statusConfirmed = 'confirmed';
  static const statusPending = 'pending';
  static const statusCancelled = 'cancelled';

  static const depositPending = 'pending';
  static const depositReturned = 'returned';
  static const depositDeducted = 'deducted';

  static const _demoSeedRows = <Map<String, Object>>[
    {
      'customerName': 'أماني المطيري',
      'hijriDate': '13 محرم 1448',
      'price': 900.0,
      'insurance': 300.0,
      'phone': '0511111113',
    },
    {
      'customerName': 'الراشد',
      'hijriDate': '18 محرم 1448',
      'price': 1500.0,
      'insurance': 500.0,
      'phone': '0511111114',
    },
    {
      'customerName': 'العليان',
      'hijriDate': '19 محرم 1448',
      'price': 950.0,
      'insurance': 300.0,
      'phone': '0511111115',
    },
    {
      'customerName': 'محمد المطيري',
      'hijriDate': '29 محرم 1448',
      'price': 900.0,
      'insurance': 300.0,
      'phone': '0511111116',
    },
    {
      'customerName': 'العايد عبد الرحمن',
      'hijriDate': '5 صفر 1448',
      'price': 950.0,
      'insurance': 300.0,
      'phone': '0511111117',
    },
    {
      'customerName': 'هند عبدالله المصري',
      'hijriDate': '1 شوال 1448',
      'price': 3500.0,
      'insurance': 0.0,
      'phone': '0511111118',
    },
    {
      'customerName': 'نوف البقمي',
      'hijriDate': '3 شوال 1448',
      'price': 0.0,
      'insurance': 0.0,
      'phone': '0511111119',
    },
  ];

  DatabaseHelper._privateConstructor();
  static final DatabaseHelper instance = DatabaseHelper._privateConstructor();

  static Database? _database;
  String? _databasePathOverride;
  bool _restoreSessionActive = false;

  bool get isRestoreSessionActive => _restoreSessionActive;

  void beginRestoreSession() {
    if (_restoreSessionActive) {
      throw StateError('الاستعادة قيد التنفيذ بالفعل.');
    }
    _restoreSessionActive = true;
  }

  void endRestoreSession() {
    _restoreSessionActive = false;
  }

  void _ensureWritable() {
    if (_restoreSessionActive) {
      throw StateError('لا يمكن تعديل البيانات أثناء الاستعادة.');
    }
  }

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<String> _resolveDatabasePath() async {
    return _databasePathOverride ??
        join(await getDatabasesPath(), _databaseName);
  }

  Future<Database> _initDatabase() async {
    final path = await _resolveDatabasePath();
    return openDatabase(
      path,
      version: _databaseVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $tableRenters (
        phone TEXT PRIMARY KEY NOT NULL,
        full_name TEXT NOT NULL,
        notes TEXT,
        rating INTEGER NOT NULL DEFAULT 0 CHECK (rating BETWEEN 0 AND 5),
        rental_count INTEGER NOT NULL DEFAULT 0,
        is_demo INTEGER NOT NULL DEFAULT 0 CHECK (is_demo IN (0, 1))
      )
    ''');

    await _createBookingsTable(db);

    await db.execute('''
      CREATE TABLE $tableExpenses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        description TEXT,
        amount REAL NOT NULL CHECK (amount > 0),
        date TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'مصاريف تشغيلية أخرى',
        is_demo INTEGER NOT NULL DEFAULT 0 CHECK (is_demo IN (0, 1))
      )
    ''');

    await _createPaymentsTable(db);
    await _createRefundsTable(db);
    await _createDepositEventsTable(db);
    await _createAuditEventsTable(db);
    await _createIndexes(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _addColumnIfMissing(
        db,
        tableBookings,
        'security_deposit',
        'security_deposit REAL NOT NULL DEFAULT 0.0',
      );
    }

    if (oldVersion < 3) {
      await _addColumnIfMissing(
        db,
        tableBookings,
        'deposit_status',
        "deposit_status TEXT NOT NULL DEFAULT '$depositPending'",
      );
      await _addColumnIfMissing(
        db,
        tableExpenses,
        'category',
        "category TEXT NOT NULL DEFAULT 'مصاريف تشغيلية أخرى'",
      );
    }

    if (oldVersion < 4) {
      await _migrateBookingsForeignKey(db);
    }

    if (oldVersion < 5) {
      await _createPaymentsTable(db);
    }

    if (oldVersion < 6) {
      await _createAuditEventsTable(db);
    }

    if (oldVersion < 7) {
      await _addColumnIfMissing(
        db,
        tablePayments,
        'status',
        "status TEXT NOT NULL DEFAULT 'confirmed'",
      );
      await _addColumnIfMissing(
        db,
        tablePayments,
        'voided_at',
        'voided_at TEXT',
      );
      await _addColumnIfMissing(
        db,
        tablePayments,
        'void_reason',
        'void_reason TEXT',
      );
    }

    if (oldVersion < 8) {
      await _addColumnIfMissing(
        db,
        tableRenters,
        'is_demo',
        'is_demo INTEGER NOT NULL DEFAULT 0 CHECK (is_demo IN (0, 1))',
      );
      await _addColumnIfMissing(
        db,
        tableBookings,
        'is_demo',
        'is_demo INTEGER NOT NULL DEFAULT 0 CHECK (is_demo IN (0, 1))',
      );
      await _addColumnIfMissing(
        db,
        tableExpenses,
        'is_demo',
        'is_demo INTEGER NOT NULL DEFAULT 0 CHECK (is_demo IN (0, 1))',
      );
      await _addColumnIfMissing(
        db,
        tablePayments,
        'is_demo',
        'is_demo INTEGER NOT NULL DEFAULT 0 CHECK (is_demo IN (0, 1))',
      );
      await _markLegacyDemoData(db);
    }

    if (oldVersion < 9) {
      await _createRefundsTable(db);
    }

    if (oldVersion < 10) {
      await _createDepositEventsTable(db);
      await _migrateBookingDepositsToEvents(db);
    }

    if (oldVersion < 11) {
      await _migratePhonesToCanonical(db);
    }

    await _recalculateRentalCounts(db);
    await _createIndexes(db);
  }

  /// Rewrites parseable phones to [PhoneInput] canonical form and merges
  /// renters that collapse to the same number. Runs inside the upgrade
  /// transaction. Unparseable values stay untouched. Bookings are re-pointed
  /// before a duplicate renter is deleted so none are lost.
  Future<void> _migratePhonesToCanonical(DatabaseExecutor db) async {
    final renters = await db.rawQuery(
      'SELECT rowid AS _rowid, * FROM $tableRenters ORDER BY rowid ASC',
    );
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final renter in renters) {
      final phone = renter['phone']?.toString() ?? '';
      final key = PhoneInput.comparisonKey(phone);
      groups
          .putIfAbsent(key, () => <Map<String, dynamic>>[])
          .add(Map<String, dynamic>.from(renter));
    }

    for (final group in groups.values) {
      if (group.length < 2) continue;
      final keptPhone = group.first['phone']?.toString() ?? '';
      for (final duplicate in group.skip(1)) {
        final duplicatePhone = duplicate['phone']?.toString() ?? '';
        if (duplicatePhone.isEmpty || duplicatePhone == keptPhone) continue;
        await db.update(
          tableBookings,
          {'phone': keptPhone},
          where: 'phone = ?',
          whereArgs: [duplicatePhone],
        );
        await db.delete(
          tableRenters,
          where: 'phone = ?',
          whereArgs: [duplicatePhone],
        );
      }
    }

    final remainingRenters = await db.query(tableRenters, columns: ['phone']);
    for (final renter in remainingRenters) {
      final phone = renter['phone']?.toString() ?? '';
      final canonical = PhoneInput.parse(phone, required: false).canonical;
      if (canonical == null || canonical == phone) continue;
      await db.update(
        tableRenters,
        {'phone': canonical},
        where: 'phone = ?',
        whereArgs: [phone],
      );
    }

    final bookings = await db.query(tableBookings, columns: ['id', 'phone']);
    for (final booking in bookings) {
      final phone = booking['phone']?.toString() ?? '';
      final canonical = PhoneInput.parse(phone, required: false).canonical;
      if (canonical == null || canonical == phone) continue;
      await db.update(
        tableBookings,
        {'phone': canonical},
        where: 'id = ?',
        whereArgs: [booking['id']],
      );
    }
  }

  bool _phonesMatch(Object? left, Object? right) {
    final leftText = left?.toString() ?? '';
    final rightText = right?.toString() ?? '';
    if (leftText == rightText) return true;
    return PhoneInput.sameNumber(leftText, rightText);
  }

  Future<void> _addColumnIfMissing(
    DatabaseExecutor db,
    String table,
    String column,
    String definition,
  ) async {
    final columns = await db.rawQuery('PRAGMA table_info($table)');
    final exists = columns.any((item) => item['name'] == column);
    if (!exists) {
      await db.execute('ALTER TABLE $table ADD COLUMN $definition');
    }
  }

  Future<void> _createBookingsTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE $tableBookings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        phone TEXT NOT NULL,
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL,
        total_price REAL NOT NULL CHECK (total_price >= 0),
        security_deposit REAL NOT NULL DEFAULT 0.0 CHECK (security_deposit >= 0),
        status TEXT NOT NULL DEFAULT '$statusConfirmed'
          CHECK (status IN ('$statusConfirmed', '$statusPending', '$statusCancelled')),
        deposit_status TEXT NOT NULL DEFAULT '$depositPending'
          CHECK (deposit_status IN ('$depositPending', '$depositReturned', '$depositDeducted')),
        is_demo INTEGER NOT NULL DEFAULT 0 CHECK (is_demo IN (0, 1)),
        FOREIGN KEY (phone) REFERENCES $tableRenters(phone)
          ON UPDATE CASCADE ON DELETE RESTRICT
      )
    ''');
  }

  Future<void> _migrateBookingsForeignKey(Database db) async {
    const legacyTable = '${tableBookings}_legacy_v3';
    await db.execute('DROP INDEX IF EXISTS idx_bookings_dates_status');
    await db.execute('DROP INDEX IF EXISTS idx_bookings_phone');
    await db.execute('ALTER TABLE $tableBookings RENAME TO $legacyTable');

    // قواعد البيانات القديمة كانت تسمح بحجوزات بلا مستأجر بعد الحذف.
    // ننشئ سجلات محافظة مؤقتة بدل إسقاط أي حجز أثناء الترقية.
    await db.execute('''
      INSERT OR IGNORE INTO $tableRenters (phone, full_name, notes, rating, rental_count)
      SELECT DISTINCT legacy.phone,
        'مستأجر مستورد غير معروف',
        'تم إنشاء السجل تلقائياً أثناء ترقية قاعدة البيانات للحفاظ على حجز قديم.',
        0,
        0
      FROM $legacyTable legacy
      LEFT JOIN $tableRenters renter ON renter.phone = legacy.phone
      WHERE renter.phone IS NULL
    ''');

    await _createBookingsTable(db);
    await db.execute('''
      INSERT INTO $tableBookings (
        id, phone, start_date, end_date, total_price, security_deposit, status, deposit_status
      )
      SELECT
        id,
        phone,
        start_date,
        end_date,
        CASE WHEN total_price < 0 THEN 0 ELSE total_price END,
        CASE WHEN security_deposit < 0 THEN 0 ELSE COALESCE(security_deposit, 0) END,
        CASE
          WHEN status IN ('$statusConfirmed', '$statusPending', '$statusCancelled') THEN status
          ELSE '$statusConfirmed'
        END,
        CASE
          WHEN deposit_status IN ('$depositPending', '$depositReturned', '$depositDeducted') THEN deposit_status
          ELSE '$depositPending'
        END
      FROM $legacyTable
    ''');
    await db.execute('DROP TABLE $legacyTable');
  }

  Future<void> _createPaymentsTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tablePayments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        booking_id INTEGER NOT NULL,
        amount REAL NOT NULL CHECK (amount > 0),
        paid_at TEXT NOT NULL,
        method TEXT NOT NULL DEFAULT 'cash',
        note TEXT,
        status TEXT NOT NULL DEFAULT 'confirmed',
        voided_at TEXT,
        void_reason TEXT,
        is_demo INTEGER NOT NULL DEFAULT 0 CHECK (is_demo IN (0, 1)),
        FOREIGN KEY (booking_id) REFERENCES $tableBookings(id)
          ON UPDATE CASCADE ON DELETE CASCADE
      )
    ''');
  }

  Future<void> _createRefundsTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableRefunds (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        booking_id INTEGER NOT NULL,
        payment_id INTEGER,
        amount REAL NOT NULL CHECK (amount > 0),
        refunded_at TEXT NOT NULL,
        reason TEXT NOT NULL,
        is_demo INTEGER NOT NULL DEFAULT 0 CHECK (is_demo IN (0, 1)),
        FOREIGN KEY (booking_id) REFERENCES $tableBookings(id)
          ON UPDATE CASCADE ON DELETE CASCADE,
        FOREIGN KEY (payment_id) REFERENCES $tablePayments(id)
          ON UPDATE CASCADE ON DELETE RESTRICT
      )
    ''');
  }

  Future<void> _createDepositEventsTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableDepositEvents (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        booking_id INTEGER NOT NULL,
        type TEXT NOT NULL CHECK (type IN ('$depositCollected', '$depositEventDeducted', '$depositEventRefunded')),
        amount REAL NOT NULL CHECK (amount > 0),
        event_date TEXT NOT NULL,
        reason TEXT,
        voided INTEGER NOT NULL DEFAULT 0 CHECK (voided IN (0, 1)),
        void_reason TEXT,
        voided_at TEXT,
        is_demo INTEGER NOT NULL DEFAULT 0 CHECK (is_demo IN (0, 1)),
        FOREIGN KEY (booking_id) REFERENCES $tableBookings(id)
          ON UPDATE CASCADE ON DELETE CASCADE
      )
    ''');
  }

  Future<void> _createAuditEventsTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableAuditEvents (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        action TEXT NOT NULL,
        details TEXT,
        created_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _createIndexes(DatabaseExecutor db) async {
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_bookings_dates_status '
      'ON $tableBookings(start_date, end_date, status)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_bookings_phone ON $tableBookings(phone)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_expenses_date ON $tableExpenses(date)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_payments_booking ON $tablePayments(booking_id, paid_at)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_refunds_booking ON $tableRefunds(booking_id, refunded_at)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_deposit_events_booking ON $tableDepositEvents(booking_id, event_date)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_audit_events_created ON $tableAuditEvents(created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_bookings_is_demo ON $tableBookings(is_demo)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_renters_is_demo ON $tableRenters(is_demo)',
    );
  }

  Future<void> _markLegacyDemoData(DatabaseExecutor db) async {
    // قواعد البيانات قبل الإصدار 8 لا تحمل وسمًا للبذور. لذا لا نوسم إلا
    // السجلات المطابقة تمامًا لتعريف البذر والمعزولة عن أي دفعة فعلية.
    for (final seed in _demoSeedRows) {
      final phone = seed['phone'] as String;
      final date = _parseHijriStringToGregorian(seed['hijriDate'] as String)
          .toIso8601String()
          .split('T')
          .first;
      await db.update(
        tableBookings,
        {'is_demo': 1},
        where:
            '''
          phone = ?
          AND start_date = ?
          AND end_date = ?
          AND total_price = ?
          AND security_deposit = ?
          AND status = ?
          AND deposit_status = ?
          AND NOT EXISTS (
            SELECT 1 FROM $tablePayments payment
            WHERE payment.booking_id = $tableBookings.id
          )
        ''',
        whereArgs: [
          phone,
          date,
          date,
          seed['price'],
          seed['insurance'],
          statusConfirmed,
          depositPending,
        ],
      );
    }

    for (final seed in _demoSeedRows) {
      await db.update(
        tableRenters,
        {'is_demo': 1},
        where:
            '''
          phone = ?
          AND full_name = ?
          AND COALESCE(notes, '') = ''
          AND rating = 5
          AND NOT EXISTS (
            SELECT 1 FROM $tableBookings booking
            WHERE booking.phone = $tableRenters.phone
              AND booking.is_demo = 0
          )
        ''',
        whereArgs: [seed['phone'], seed['customerName']],
      );
    }
  }

  Future<void> _recordAudit(
    DatabaseExecutor db, {
    required String entityType,
    required Object entityId,
    required String action,
    String? details,
  }) async {
    await db.insert(tableAuditEvents, {
      'entity_type': entityType,
      'entity_id': entityId.toString(),
      'action': action,
      'details': details,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> _recalculateRentalCounts(DatabaseExecutor db) async {
    final renters = await db.query(tableRenters, columns: ['phone']);
    final bookings = await db.query(
      tableBookings,
      columns: ['phone', 'status'],
    );
    for (final renter in renters) {
      final phone = renter['phone']?.toString() ?? '';
      final count = bookings.where((booking) {
        return booking['status'] != statusCancelled &&
            _phonesMatch(booking['phone'], phone);
      }).length;
      await db.update(
        tableRenters,
        {'rental_count': count},
        where: 'phone = ?',
        whereArgs: [phone],
      );
    }
  }

  /// Inserts [row] as stored. Does not rewrite legacy `05...` phones.
  /// Uniqueness compares canonical forms across every stored renter, including
  /// legacy `05` values, and throws [DuplicateRenterPhoneException] with the
  /// existing name. Rows are never merged.
  Future<int> insertRenter(
    Map<String, dynamic> row, {
    bool isDemo = false,
  }) async {
    _ensureWritable();
    final db = await database;
    final renterRow = Map<String, dynamic>.from(row)
      ..['is_demo'] = isDemo ? 1 : 0;
    final phone = renterRow['phone']?.toString() ?? '';
    final duplicate = await _renterWithCanonicalPhone(db, phone);
    if (duplicate != null) {
      throw DuplicateRenterPhoneException(
        existingName: duplicate['full_name']?.toString() ?? '',
        existingPhone: duplicate['phone']?.toString() ?? '',
      );
    }
    return db.insert(
      tableRenters,
      renterRow,
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  Future<List<Map<String, dynamic>>> queryAllRenters() async {
    final db = await database;
    final renters = await db.query(
      tableRenters,
      orderBy: 'full_name COLLATE NOCASE ASC',
    );
    final bookings = await db.query(
      tableBookings,
      columns: ['phone', 'status'],
    );
    return [
      for (final renter in renters)
        {
          ...renter,
          'rental_count': bookings.where((booking) {
            return booking['status'] != statusCancelled &&
                _phonesMatch(booking['phone'], renter['phone']);
          }).length,
        },
    ];
  }

  /// Updates a renter. If the new phone is the same canonical number as
  /// [oldPhone], the stored phone string is kept so a name-only edit does not
  /// rewrite a legacy `05...` value and does not re-validate an old bad phone.
  /// A changed phone is checked for canonical uniqueness against every other
  /// stored row. Never merges renters.
  Future<int> updateRenter(Map<String, dynamic> row, {String? oldPhone}) async {
    _ensureWritable();
    final db = await database;
    final renterRow = Map<String, dynamic>.from(row)..['is_demo'] = 0;
    final incomingPhone = renterRow['phone']?.toString() ?? '';
    final targetPhone = oldPhone ?? incomingPhone;
    final phoneUnchanged =
        incomingPhone == targetPhone ||
        PhoneInput.sameNumber(incomingPhone, targetPhone) ||
        PhoneInput.isUnchangedFromStored(incomingPhone, targetPhone);

    if (phoneUnchanged) {
      renterRow['phone'] = targetPhone;
      return db.update(
        tableRenters,
        renterRow,
        where: 'phone = ?',
        whereArgs: [targetPhone],
      );
    }

    final duplicate = await _renterWithCanonicalPhone(
      db,
      incomingPhone,
      excludingPhone: targetPhone,
    );
    if (duplicate != null) {
      throw DuplicateRenterPhoneException(
        existingName: duplicate['full_name']?.toString() ?? '',
        existingPhone: duplicate['phone']?.toString() ?? '',
      );
    }

    return db.transaction((txn) async {
      final updated = await txn.update(
        tableRenters,
        renterRow,
        where: 'phone = ?',
        whereArgs: [targetPhone],
      );
      if (updated == 0) {
        throw StateError('المستأجر المطلوب تعديله غير موجود.');
      }
      return updated;
    });
  }

  Future<Map<String, dynamic>?> _renterWithCanonicalPhone(
    DatabaseExecutor db,
    String phone, {
    String? excludingPhone,
  }) async {
    final key = PhoneInput.comparisonKey(phone);
    if (key.isEmpty) return null;
    final rows = await db.query(tableRenters);
    for (final row in rows) {
      final stored = row['phone']?.toString() ?? '';
      if (excludingPhone != null && stored == excludingPhone) continue;
      if (PhoneInput.comparisonKey(stored) == key) return row;
    }
    return null;
  }

  Future<int> deleteRenter(String phone) async {
    _ensureWritable();
    final db = await database;
    final linkedBookings =
        Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM $tableBookings WHERE phone = ?',
            [phone],
          ),
        ) ??
        0;

    if (linkedBookings > 0) {
      throw StateError('لا يمكن حذف المستأجر لوجود حجوزات مرتبطة به.');
    }

    return db.delete(tableRenters, where: 'phone = ?', whereArgs: [phone]);
  }

  Future<int> insertBooking(
    Map<String, dynamic> row, {
    bool isDemo = false,
  }) async {
    _ensureWritable();
    final bookingRow = Map<String, dynamic>.from(row)
      ..['is_demo'] = isDemo ? 1 : 0;
    _validateBooking(bookingRow);
    final db = await database;

    return db.transaction((txn) async {
      await _assertNoBookingConflict(txn, bookingRow);
      final id = await txn.insert(tableBookings, bookingRow);
      await _collectBookingDepositIfNeeded(
        txn,
        bookingId: id,
        amount: bookingRow['security_deposit'],
        eventDate: _depositEventDate(bookingRow['start_date']),
        isDemo: isDemo,
      );
      final phone = bookingRow['phone'];
      if (!isDemo && phone is String) {
        await _markRenterAsUserData(txn, phone);
      }
      await _recordAudit(
        txn,
        entityType: 'booking',
        entityId: id,
        action: 'created',
      );
      await _recalculateRentalCounts(txn);
      return id;
    });
  }

  Future<List<Map<String, dynamic>>> queryAllBookings() async {
    final db = await database;
    return db.query(tableBookings, orderBy: 'start_date DESC, id DESC');
  }

  Future<int> updateBooking(Map<String, dynamic> row) async {
    _ensureWritable();
    final bookingRow = Map<String, dynamic>.from(row)..['is_demo'] = 0;
    _validateBooking(bookingRow);
    final id = bookingRow['id'];
    if (id is! int) {
      throw ArgumentError.value(id, 'id', 'معرف الحجز غير صالح.');
    }

    final db = await database;
    return db.transaction((txn) async {
      await _assertNoBookingConflict(txn, bookingRow, excludeId: id);
      final paid = await _netPaidMinor(txn, id);
      if (Money.toMinor(bookingRow['total_price'] as num) < paid) {
        throw ArgumentError(
          'لا يمكن تخفيض سعر الحجز عن المبلغ المسدد. صحح الدفعات الخاطئة أولاً.',
        );
      }
      await _syncBookingDepositAmount(
        txn,
        bookingId: id,
        newAmount: bookingRow['security_deposit'],
        eventDate: _depositEventDate(bookingRow['start_date']),
      );
      final updated = await txn.update(
        tableBookings,
        bookingRow,
        where: 'id = ?',
        whereArgs: [id],
      );
      if (updated > 0) {
        final phone = bookingRow['phone'];
        if (phone is String) {
          await _markRenterAsUserData(txn, phone);
        }
        await _recordAudit(
          txn,
          entityType: 'booking',
          entityId: id,
          action: 'updated',
        );
      }
      await _syncBookingDepositStatus(txn, id);
      await _recalculateRentalCounts(txn);
      return updated;
    });
  }

  Future<int> deleteBooking(int id) async {
    _ensureWritable();
    final db = await database;
    return db.transaction((txn) async {
      final payments = await txn.query(
        tablePayments,
        columns: ['id'],
        where: 'booking_id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (payments.isNotEmpty) {
        throw StateError(
          'لا يمكن حذف حجز له سجل دفعات. يمكنك تغيير حالته إلى ملغي مع الاحتفاظ بسجله.',
        );
      }
      final refunds = await txn.query(
        tableRefunds,
        columns: ['id'],
        where: 'booking_id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (refunds.isNotEmpty) {
        throw StateError(
          'لا يمكن حذف حجز له سجل استرداد. يمكنك تغيير حالته إلى ملغي مع الاحتفاظ بسجله.',
        );
      }
      final depositEvents = await txn.query(
        tableDepositEvents,
        columns: ['id'],
        where: 'booking_id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (depositEvents.isNotEmpty) {
        throw StateError(
          'لا يمكن حذف حجز له سجل تأمين. غيّر حالة الحجز إلى ملغي وأبقِ السجل، ثم سوِّ التأمين المتبقي من قائمة التسوية.',
        );
      }
      await _recordAudit(
        txn,
        entityType: 'booking',
        entityId: id,
        action: 'deleted',
      );
      final deleted = await txn.delete(
        tableBookings,
        where: 'id = ?',
        whereArgs: [id],
      );
      await _recalculateRentalCounts(txn);
      return deleted;
    });
  }

  Future<bool> hasBookingConflict(
    String startDate,
    String endDate, {
    int? excludeId,
  }) async {
    final db = await database;
    return _hasBookingConflict(db, startDate, endDate, excludeId: excludeId);
  }

  Future<bool> _hasBookingConflict(
    DatabaseExecutor db,
    String startDate,
    String endDate, {
    int? excludeId,
  }) async {
    var query =
        '''
      SELECT COUNT(*) AS count FROM $tableBookings
      WHERE status = '$statusConfirmed'
        AND start_date <= ?
        AND end_date >= ?
    ''';
    final args = <Object?>[endDate, startDate];
    if (excludeId != null) {
      query += ' AND id != ?';
      args.add(excludeId);
    }
    final result = await db.rawQuery(query, args);
    return (Sqflite.firstIntValue(result) ?? 0) > 0;
  }

  Future<void> _assertNoBookingConflict(
    DatabaseExecutor db,
    Map<String, dynamic> row, {
    int? excludeId,
  }) async {
    final status = row['status'] ?? statusConfirmed;
    if (status != statusConfirmed) return;

    final hasConflict = await _hasBookingConflict(
      db,
      row['start_date'] as String,
      row['end_date'] as String,
      excludeId: excludeId,
    );
    if (hasConflict) {
      throw StateError('توجد حجز مؤكد آخر في الفترة المحددة.');
    }
  }

  void _validateBooking(Map<String, dynamic> row) {
    final startDate = row['start_date'];
    final endDate = row['end_date'];
    final totalPrice = row['total_price'];
    final securityDeposit = row['security_deposit'] ?? 0;
    final status = row['status'] ?? statusConfirmed;

    if (!_isValidDate(startDate) || !_isValidDate(endDate)) {
      throw ArgumentError('يجب إدخال تاريخ بداية ونهاية صالحين.');
    }
    if ((endDate as String).compareTo(startDate as String) < 0) {
      throw ArgumentError(
        'تاريخ النهاية يجب أن يكون بعد أو مساويًا لتاريخ البداية.',
      );
    }
    if (totalPrice is! num || totalPrice < 0) {
      throw ArgumentError('إجمالي سعر الحجز غير صالح.');
    }
    if (securityDeposit is! num || securityDeposit < 0) {
      throw ArgumentError('قيمة التأمين غير صالحة.');
    }
    if (![statusConfirmed, statusPending, statusCancelled].contains(status)) {
      throw ArgumentError('حالة الحجز غير صالحة.');
    }
    row['total_price'] = Money.normalize(totalPrice);
    row['security_deposit'] = Money.normalize(securityDeposit);
    final depositStatus = row['deposit_status'] ?? depositPending;
    if (![
      depositPending,
      depositReturned,
      depositDeducted,
    ].contains(depositStatus)) {
      throw ArgumentError('حالة التأمين غير صالحة.');
    }
  }

  bool _isValidDate(Object? value) {
    if (value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      return false;
    }
    final parsed = DateTime.tryParse(value);
    return parsed != null && parsed.toIso8601String().split('T').first == value;
  }

  Future<int> _paidMinor(DatabaseExecutor db, int bookingId) async {
    final rows = await db.query(
      tablePayments,
      columns: ['amount'],
      where: "booking_id = ? AND status = 'confirmed'",
      whereArgs: [bookingId],
    );
    return Money.sumMinor(rows, 'amount');
  }

  Future<int> _refundedMinor(DatabaseExecutor db, int bookingId) async {
    final rows = await db.query(
      tableRefunds,
      columns: ['amount'],
      where: 'booking_id = ?',
      whereArgs: [bookingId],
    );
    return Money.sumMinor(rows, 'amount');
  }

  Future<int> _netPaidMinor(DatabaseExecutor db, int bookingId) async {
    return await _paidMinor(db, bookingId) - await _refundedMinor(db, bookingId);
  }

  String _todayKey() {
    final today = DateTime.now();
    return '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
  }

  String _depositEventDate(Object? startDate) {
    final today = _todayKey();
    if (startDate is String &&
        _isValidDate(startDate) &&
        startDate.compareTo(today) <= 0) {
      return startDate;
    }
    return today;
  }

  /// Legacy rows have no collection timestamp. Use checkout so old deductions
  /// stay in the booking month instead of inflating the migration day.
  String _legacyDepositEventDate(Map<String, dynamic> booking) {
    final today = _todayKey();
    final endDate = booking['end_date'];
    if (endDate is String &&
        _isValidDate(endDate) &&
        endDate.compareTo(today) <= 0) {
      return endDate;
    }
    return _depositEventDate(booking['start_date']);
  }

  Future<void> _migrateBookingDepositsToEvents(DatabaseExecutor db) async {
    final existing = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM $tableDepositEvents'),
    );
    if ((existing ?? 0) > 0) return;
    final bookings = await db.query(tableBookings);
    for (final event in _synthesizeDepositEvents(bookings)) {
      await db.insert(tableDepositEvents, event);
    }
  }

  List<Map<String, dynamic>> _synthesizeDepositEvents(
    List<Map<String, dynamic>> bookings,
  ) {
    final events = <Map<String, dynamic>>[];
    var nextId = 1;
    for (final booking in bookings) {
      final bookingId = booking['id'];
      final amount = booking['security_deposit'];
      if (bookingId is! int || amount is! num) continue;
      final amountMinor = Money.toMinor(amount);
      if (amountMinor <= 0) continue;
      final eventDate = _legacyDepositEventDate(booking);
      final isDemo = booking['is_demo'] == 1 ? 1 : 0;
      events.add({
        'id': nextId++,
        'booking_id': bookingId,
        'type': depositCollected,
        'amount': Money.fromMinor(amountMinor),
        'event_date': eventDate,
        'reason': 'ترحيل تأمين',
        'voided': 0,
        'is_demo': isDemo,
      });
      final status = booking['deposit_status'] ?? depositPending;
      if (status == depositDeducted) {
        events.add({
          'id': nextId++,
          'booking_id': bookingId,
          'type': depositEventDeducted,
          'amount': Money.fromMinor(amountMinor),
          'event_date': eventDate,
          'reason': 'ترحيل خصم التأمين',
          'voided': 0,
          'is_demo': isDemo,
        });
      } else if (status == depositReturned) {
        events.add({
          'id': nextId++,
          'booking_id': bookingId,
          'type': depositEventRefunded,
          'amount': Money.fromMinor(amountMinor),
          'event_date': eventDate,
          'reason': 'ترحيل رد التأمين',
          'voided': 0,
          'is_demo': isDemo,
        });
      }
    }
    return events;
  }

  Future<({int collected, int deducted, int refunded, int held})>
  _depositTotalsMinor(DatabaseExecutor db, int bookingId) async {
    final rows = await db.query(
      tableDepositEvents,
      where: 'booking_id = ? AND voided = 0',
      whereArgs: [bookingId],
    );
    var collected = 0;
    var deducted = 0;
    var refunded = 0;
    for (final row in rows) {
      final minor = Money.toMinor((row['amount'] as num?) ?? 0);
      switch (row['type']) {
        case depositCollected:
          collected += minor;
        case depositEventDeducted:
          deducted += minor;
        case depositEventRefunded:
          refunded += minor;
      }
    }
    final held = collected - deducted - refunded;
    return (
      collected: collected,
      deducted: deducted,
      refunded: refunded,
      held: held > 0 ? held : 0,
    );
  }

  Future<int> _heldDepositMinor(DatabaseExecutor db, int bookingId) async {
    return (await _depositTotalsMinor(db, bookingId)).held;
  }

  Future<void> _collectBookingDepositIfNeeded(
    DatabaseExecutor db, {
    required int bookingId,
    required Object? amount,
    required String eventDate,
    required bool isDemo,
  }) async {
    if (amount is! num) return;
    final amountMinor = Money.toMinor(amount);
    if (amountMinor <= 0) return;
    await db.insert(tableDepositEvents, {
      'booking_id': bookingId,
      'type': depositCollected,
      'amount': Money.fromMinor(amountMinor),
      'event_date': eventDate,
      'reason': 'تحصيل التأمين',
      'voided': 0,
      'is_demo': isDemo ? 1 : 0,
    });
    await _recordAudit(
      db,
      entityType: 'deposit_event',
      entityId: bookingId,
      action: depositCollected,
      details: 'amount=${Money.fromMinor(amountMinor)}',
    );
  }

  Future<void> _syncBookingDepositAmount(
    DatabaseExecutor db, {
    required int bookingId,
    required Object? newAmount,
    required String eventDate,
  }) async {
    final target = newAmount is num ? Money.toMinor(newAmount) : 0;
    final totals = await _depositTotalsMinor(db, bookingId);
    if (target == totals.collected) return;
    if (totals.deducted + totals.refunded > 0) {
      throw ArgumentError(
        'مبلغ التأمين مقفل بعد تسجيل خصم أو رد. لا تعدّله من نموذج الحجز؛ استخدم سجل التأمين.',
      );
    }
    final collectedRows = await db.query(
      tableDepositEvents,
      where: "booking_id = ? AND type = ? AND voided = 0",
      whereArgs: [bookingId, depositCollected],
    );
    for (final row in collectedRows) {
      await db.update(
        tableDepositEvents,
        {
          'voided': 1,
          'void_reason': 'تعديل مبلغ التأمين',
          'voided_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
    if (target > 0) {
      await _collectBookingDepositIfNeeded(
        db,
        bookingId: bookingId,
        amount: Money.fromMinor(target),
        eventDate: eventDate,
        isDemo: false,
      );
    }
  }

  Future<int> _insertDepositEventTxn(
    DatabaseExecutor db, {
    required int bookingId,
    required String type,
    required int amountMinor,
    required String eventDate,
    String? reason,
  }) async {
    final bookingRows = await db.query(
      tableBookings,
      columns: ['id', 'phone'],
      where: 'id = ?',
      whereArgs: [bookingId],
    );
    if (bookingRows.isEmpty) {
      throw StateError('الحجز المرتبط بحركة التأمين غير موجود.');
    }
    final totals = await _depositTotalsMinor(db, bookingId);
    if (type == depositEventDeducted || type == depositEventRefunded) {
      if (amountMinor > totals.held) {
        throw ArgumentError(
          'لا يمكن أن يتجاوز الخصم أو الرد مبلغ التأمين المحتجز. المتبقي ${Money.fromMinor(totals.held)} ر.س.',
        );
      }
    }
    final id = await db.insert(tableDepositEvents, {
      'booking_id': bookingId,
      'type': type,
      'amount': Money.fromMinor(amountMinor),
      'event_date': eventDate,
      'reason': reason,
      'voided': 0,
      'is_demo': 0,
    });
    await db.update(
      tableBookings,
      {'is_demo': 0},
      where: 'id = ?',
      whereArgs: [bookingId],
    );
    final phone = bookingRows.single['phone'];
    if (phone is String) {
      await _markRenterAsUserData(db, phone);
    }
    await _syncBookingDepositStatus(db, bookingId);
    await _recordAudit(
      db,
      entityType: 'deposit_event',
      entityId: id,
      action: type,
      details:
          'booking_id=$bookingId; amount=${Money.fromMinor(amountMinor)}; reason=${reason ?? ''}',
    );
    return id;
  }

  Future<void> _syncBookingDepositStatus(
    DatabaseExecutor db,
    int bookingId,
  ) async {
    final totals = await _depositTotalsMinor(db, bookingId);
    final status = totals.held > 0
        ? depositPending
        : totals.deducted > 0
        ? depositDeducted
        : totals.refunded > 0
        ? depositReturned
        : depositPending;
    await db.update(
      tableBookings,
      {'deposit_status': status},
      where: 'id = ?',
      whereArgs: [bookingId],
    );
  }

  /// Ended or cancelled bookings whose deposit is still held.
  /// Legacy `pending` meant the amount was already collected and awaiting settlement.
  Future<List<Map<String, dynamic>>>
  queryEndedBookingsWithPendingDeposit() async {
    final db = await database;
    final todayStr = _todayKey();
    final bookings = await db.query(
      tableBookings,
      orderBy: 'end_date ASC, id ASC',
    );
    final pending = <Map<String, dynamic>>[];
    for (final booking in bookings) {
      final bookingId = booking['id'];
      if (bookingId is! int) continue;
      final held = await _heldDepositMinor(db, bookingId);
      if (held <= 0) continue;
      final endDate = booking['end_date']?.toString() ?? '';
      final cancelled = booking['status'] == statusCancelled;
      final ended = endDate.compareTo(todayStr) < 0;
      if (!ended && !cancelled) continue;
      pending.add({
        ...booking,
        'held_deposit': Money.fromMinor(held),
      });
    }
    return pending;
  }

  Future<List<Map<String, dynamic>>> queryBookingsWithDepositHistory() async {
    final db = await database;
    return db.rawQuery('''
      SELECT bookings.*
      FROM $tableBookings AS bookings
      WHERE EXISTS (
        SELECT 1 FROM $tableDepositEvents
        WHERE $tableDepositEvents.booking_id = bookings.id
      )
      ORDER BY bookings.end_date DESC, bookings.id DESC
    ''');
  }

  Future<int> updateDepositStatus(int bookingId, String status) async {
    if (![depositPending, depositReturned, depositDeducted].contains(status)) {
      throw ArgumentError.value(status, 'status', 'حالة التأمين غير صالحة.');
    }

    _ensureWritable();
    final db = await database;
    return db.transaction((txn) async {
      final held = await _heldDepositMinor(txn, bookingId);
      if (held > 0 && status == depositReturned) {
        await _insertDepositEventTxn(
          txn,
          bookingId: bookingId,
          type: depositEventRefunded,
          amountMinor: held,
          eventDate: _todayKey(),
          reason: 'رد التأمين',
        );
      } else if (held > 0 && status == depositDeducted) {
        await _insertDepositEventTxn(
          txn,
          bookingId: bookingId,
          type: depositEventDeducted,
          amountMinor: held,
          eventDate: _todayKey(),
          reason: 'خصم كامل من التأمين',
        );
      }
      final updated = await txn.update(
        tableBookings,
        {'deposit_status': status, 'is_demo': 0},
        where: 'id = ?',
        whereArgs: [bookingId],
      );
      if (updated > 0) {
        await txn.execute(
          '''
          UPDATE $tableRenters
          SET is_demo = 0
          WHERE phone = (
            SELECT phone FROM $tableBookings WHERE id = ?
          )
          ''',
          [bookingId],
        );
        await _recordAudit(
          txn,
          entityType: 'deposit',
          entityId: bookingId,
          action: status,
        );
      }
      await _syncBookingDepositStatus(txn, bookingId);
      return updated;
    });
  }

  Future<int> insertDepositEvent(Map<String, dynamic> row) async {
    _ensureWritable();
    final bookingId = row['booking_id'];
    final type = row['type']?.toString();
    final amount = row['amount'];
    final eventDate = row['event_date'];
    final reason = row['reason']?.toString().trim() ?? '';
    if (bookingId is! int ||
        type == null ||
        ![
          depositCollected,
          depositEventDeducted,
          depositEventRefunded,
        ].contains(type) ||
        amount is! num ||
        amount <= 0 ||
        !_isValidDate(eventDate)) {
      throw ArgumentError('بيانات حركة التأمين غير صالحة.');
    }
    if ((eventDate as String).compareTo(_todayKey()) > 0) {
      throw ArgumentError('لا يمكن تسجيل حركة تأمين بتاريخ مستقبلي.');
    }
    final amountMinor = Money.toMinor(amount);
    if (amountMinor <= 0) {
      throw ArgumentError('قيمة التأمين يجب أن تكون هللة واحدة على الأقل.');
    }
    if (type == depositEventDeducted && reason.isEmpty) {
      throw ArgumentError('سبب الخصم من التأمين مطلوب.');
    }

    final db = await database;
    return db.transaction((txn) async {
      return _insertDepositEventTxn(
        txn,
        bookingId: bookingId,
        type: type,
        amountMinor: amountMinor,
        eventDate: eventDate,
        reason: reason.isEmpty ? null : reason,
      );
    });
  }

  Future<int> voidDepositEvent(int eventId, {required String reason}) async {
    _ensureWritable();
    if (reason.trim().isEmpty) {
      throw ArgumentError('سبب إلغاء حركة التأمين مطلوب.');
    }
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn.query(
        tableDepositEvents,
        where: 'id = ? AND voided = 0',
        whereArgs: [eventId],
      );
      if (rows.isEmpty) return 0;
      final bookingId = rows.single['booking_id'];
      if (bookingId is! int) {
        throw StateError('حركة التأمين غير مرتبطة بحجز.');
      }
      if (rows.single['type'] == depositCollected) {
        final totals = await _depositTotalsMinor(txn, bookingId);
        final collectedMinor = Money.toMinor(
          (rows.single['amount'] as num?) ?? 0,
        );
        if (totals.deducted + totals.refunded >
            totals.collected - collectedMinor) {
          throw ArgumentError(
            'لا يمكن التراجع عن تحصيل التأمين لأن الخصم أو الرد يعتمد على المبلغ المحصّل.',
          );
        }
      }
      final updated = await txn.update(
        tableDepositEvents,
        {
          'voided': 1,
          'void_reason': reason.trim(),
          'voided_at': DateTime.now().toUtc().toIso8601String(),
          'is_demo': 0,
        },
        where: 'id = ? AND voided = 0',
        whereArgs: [eventId],
      );
      final totals = await _depositTotalsMinor(txn, bookingId);
      if (totals.deducted + totals.refunded > totals.collected) {
        throw ArgumentError(
          'لا يمكن التراجع عن هذه الحركة لأن الخصم أو الرد يعتمد على المبلغ المحصّل.',
        );
      }
      await _syncBookingDepositStatus(txn, bookingId);
      await _recordAudit(
        txn,
        entityType: 'deposit_event',
        entityId: eventId,
        action: 'voided',
        details: 'booking_id=$bookingId; reason=${reason.trim()}',
      );
      return updated;
    });
  }

  Future<List<Map<String, dynamic>>> queryDepositEventsForBooking(
    int bookingId,
  ) async {
    final db = await database;
    return db.query(
      tableDepositEvents,
      where: 'booking_id = ?',
      whereArgs: [bookingId],
      orderBy: 'event_date DESC, id DESC',
    );
  }

  Future<List<Map<String, dynamic>>> queryAllDepositEvents() async {
    final db = await database;
    return db.query(tableDepositEvents, orderBy: 'event_date DESC, id DESC');
  }

  Future<Map<String, double>> queryDepositSummary(int bookingId) async {
    final db = await database;
    return db.transaction((txn) async {
      final totals = await _depositTotalsMinor(txn, bookingId);
      return {
        'collected': Money.fromMinor(totals.collected),
        'deducted': Money.fromMinor(totals.deducted),
        'refunded': Money.fromMinor(totals.refunded),
        'held': Money.fromMinor(totals.held),
      };
    });
  }

  Future<int> insertPayment(Map<String, dynamic> row) async {
    _ensureWritable();
    final paymentRow = Map<String, dynamic>.from(row)..['is_demo'] = 0;
    final bookingId = paymentRow['booking_id'];
    final amount = paymentRow['amount'];
    final paidAt = paymentRow['paid_at'];
    if (bookingId is! int ||
        amount is! num ||
        amount <= 0 ||
        !_isValidDate(paidAt)) {
      throw ArgumentError('بيانات الدفعة غير صالحة.');
    }
    final today = DateTime.now();
    final todayStr =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    if ((paidAt as String).compareTo(todayStr) > 0) {
      throw ArgumentError('لا يمكن تسجيل دفعة بتاريخ مستقبلي.');
    }
    final amountMinor = Money.toMinor(amount);
    if (amountMinor <= 0) {
      throw ArgumentError('قيمة الدفعة يجب أن تكون هللة واحدة على الأقل.');
    }
    paymentRow['amount'] = Money.fromMinor(amountMinor);
    paymentRow['status'] = 'confirmed';
    paymentRow.remove('voided_at');
    paymentRow.remove('void_reason');

    final db = await database;
    return db.transaction((txn) async {
      final bookingRows = await txn.query(
        tableBookings,
        columns: ['total_price', 'phone'],
        where: 'id = ?',
        whereArgs: [bookingId],
      );
      if (bookingRows.isEmpty) {
        throw StateError('الحجز المرتبط بالدفعة غير موجود.');
      }
      final totalPrice = Money.toMinor(
        bookingRows.single['total_price'] as num,
      );
      final paid = await _netPaidMinor(txn, bookingId);
      if (paid + amountMinor > totalPrice) {
        throw ArgumentError('لا يمكن أن تتجاوز الدفعات إجمالي قيمة الحجز.');
      }
      final id = await txn.insert(tablePayments, paymentRow);
      await txn.update(
        tableBookings,
        {'is_demo': 0},
        where: 'id = ?',
        whereArgs: [bookingId],
      );
      final phone = bookingRows.single['phone'];
      if (phone is String) {
        await _markRenterAsUserData(txn, phone);
      }
      await _recordAudit(
        txn,
        entityType: 'payment',
        entityId: id,
        action: 'created',
        details: 'booking_id=$bookingId; amount=$amount',
      );
      return id;
    });
  }

  Future<List<Map<String, dynamic>>> queryPaymentsForBooking(
    int bookingId, {
    bool includeVoided = false,
  }) async {
    final db = await database;
    return db.query(
      tablePayments,
      where: includeVoided
          ? 'booking_id = ?'
          : "booking_id = ? AND status = 'confirmed'",
      whereArgs: [bookingId],
      orderBy: 'paid_at DESC, id DESC',
    );
  }

  Future<List<Map<String, dynamic>>> queryAllPayments() async {
    final db = await database;
    return db.query(tablePayments, orderBy: 'paid_at DESC, id DESC');
  }

  Future<int> insertRefund(Map<String, dynamic> row) async {
    _ensureWritable();
    final refundRow = Map<String, dynamic>.from(row)..['is_demo'] = 0;
    final bookingId = refundRow['booking_id'];
    final paymentId = refundRow['payment_id'];
    final amount = refundRow['amount'];
    final refundedAt = refundRow['refunded_at'];
    final reason = refundRow['reason']?.toString().trim() ?? '';
    if (bookingId is! int ||
        amount is! num ||
        amount <= 0 ||
        !_isValidDate(refundedAt) ||
        reason.isEmpty) {
      throw ArgumentError('بيانات الاسترداد غير صالحة. السبب مطلوب.');
    }
    if (paymentId != null && paymentId is! int) {
      throw ArgumentError('الدفعة المرتبطة بالاسترداد غير صالحة.');
    }
    if ((refundedAt as String).compareTo(_todayKey()) > 0) {
      throw ArgumentError('لا يمكن تسجيل استرداد بتاريخ مستقبلي.');
    }
    final amountMinor = Money.toMinor(amount);
    if (amountMinor <= 0) {
      throw ArgumentError('قيمة الاسترداد يجب أن تكون هللة واحدة على الأقل.');
    }
    refundRow['amount'] = Money.fromMinor(amountMinor);
    refundRow['reason'] = reason;
    if (paymentId == null) refundRow.remove('payment_id');

    final db = await database;
    return db.transaction((txn) async {
      final bookingRows = await txn.query(
        tableBookings,
        columns: ['id', 'phone'],
        where: 'id = ?',
        whereArgs: [bookingId],
      );
      if (bookingRows.isEmpty) {
        throw StateError('الحجز المرتبط بالاسترداد غير موجود.');
      }
      if (paymentId is int) {
        final paymentRows = await txn.query(
          tablePayments,
          where: 'id = ? AND booking_id = ?',
          whereArgs: [paymentId, bookingId],
        );
        if (paymentRows.isEmpty) {
          throw StateError('الدفعة المرتبطة بالاسترداد غير موجودة لهذا الحجز.');
        }
        if ((paymentRows.single['status'] ?? 'confirmed') != 'confirmed') {
          throw ArgumentError('لا يمكن ربط الاسترداد بدفعة ملغاة.');
        }
        final paymentAmount = Money.toMinor(paymentRows.single['amount'] as num);
        final refundedOnPayment = Money.sumMinor(
          await txn.query(
            tableRefunds,
            columns: ['amount'],
            where: 'payment_id = ?',
            whereArgs: [paymentId],
          ),
          'amount',
        );
        if (refundedOnPayment + amountMinor > paymentAmount) {
          throw ArgumentError(
            'لا يمكن أن يتجاوز الاسترداد قيمة الدفعة المرتبطة.',
          );
        }
      }
      final paid = await _paidMinor(txn, bookingId);
      final refunded = await _refundedMinor(txn, bookingId);
      if (refunded + amountMinor > paid) {
        throw ArgumentError(
          'لا يمكن أن يتجاوز مجموع الاستردادات الدفعات المؤكدة لهذا الحجز.',
        );
      }
      final id = await txn.insert(tableRefunds, refundRow);
      await txn.update(
        tableBookings,
        {'is_demo': 0},
        where: 'id = ?',
        whereArgs: [bookingId],
      );
      final phone = bookingRows.single['phone'];
      if (phone is String) {
        await _markRenterAsUserData(txn, phone);
      }
      await _recordAudit(
        txn,
        entityType: 'refund',
        entityId: id,
        action: 'created',
        details:
            'booking_id=$bookingId; amount=${refundRow['amount']}; reason=$reason',
      );
      return id;
    });
  }

  Future<List<Map<String, dynamic>>> queryRefundsForBooking(int bookingId) async {
    final db = await database;
    return db.query(
      tableRefunds,
      where: 'booking_id = ?',
      whereArgs: [bookingId],
      orderBy: 'refunded_at DESC, id DESC',
    );
  }

  Future<List<Map<String, dynamic>>> queryAllRefunds() async {
    final db = await database;
    return db.query(tableRefunds, orderBy: 'refunded_at DESC, id DESC');
  }

  Future<Map<String, double>> queryPaymentSummary(int bookingId) async {
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn.query(
        tableBookings,
        columns: ['total_price'],
        where: 'id = ?',
        whereArgs: [bookingId],
      );
      if (rows.isEmpty) throw StateError('الحجز غير موجود.');
      final total = Money.toMinor(rows.single['total_price'] as num);
      final grossPaid = await _paidMinor(txn, bookingId);
      final refunded = await _refundedMinor(txn, bookingId);
      final paid = grossPaid - refunded;
      final remaining = total - paid;
      return {
        'total': Money.fromMinor(total),
        'paid': Money.fromMinor(paid > 0 ? paid : 0),
        'grossPaid': Money.fromMinor(grossPaid),
        'refunded': Money.fromMinor(refunded),
        'remaining': Money.fromMinor(remaining > 0 ? remaining : 0),
      };
    });
  }

  Future<int> deletePayment(int paymentId) async {
    throw StateError(
      'لا يمكن حذف الدفعات نهائياً. استخدم إلغاء الدفعة مع تسجيل السبب.',
    );
  }

  Future<List<Map<String, dynamic>>> queryRecentAuditEvents({
    int limit = 100,
  }) async {
    final db = await database;
    return db.query(
      tableAuditEvents,
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
  }

  Future<int> voidPayment(int paymentId, {required String reason}) async {
    _ensureWritable();
    if (reason.trim().isEmpty) {
      throw ArgumentError('سبب إلغاء الدفعة مطلوب.');
    }
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn.query(
        tablePayments,
        where: "id = ? AND status = 'confirmed'",
        whereArgs: [paymentId],
      );
      if (rows.isEmpty) return 0;
      final bookingId = rows.single['booking_id'];
      if (bookingId is int) {
        final paid = await _paidMinor(txn, bookingId);
        final refunded = await _refundedMinor(txn, bookingId);
        final voidAmount = Money.toMinor(rows.single['amount'] as num);
        if (paid - voidAmount < refunded) {
          throw ArgumentError(
            'لا يمكن إلغاء هذه الدفعة لأن الاستردادات المسجلة تعتمد عليها.',
          );
        }
      }
      final updated = await txn.update(
        tablePayments,
        {
          'status': 'voided',
          'voided_at': DateTime.now().toUtc().toIso8601String(),
          'void_reason': reason.trim(),
          'is_demo': 0,
        },
        where: "id = ? AND status = 'confirmed'",
        whereArgs: [paymentId],
      );
      await _recordAudit(
        txn,
        entityType: 'payment',
        entityId: paymentId,
        action: 'voided',
        details:
            'booking_id=${rows.single['booking_id']}; amount=${rows.single['amount']}; reason=${reason.trim()}',
      );
      return updated;
    });
  }

  Future<void> _markRenterAsUserData(DatabaseExecutor db, String phone) async {
    await db.update(
      tableRenters,
      {'is_demo': 0},
      where: 'phone = ?',
      whereArgs: [phone],
    );
  }

  Future<DemoDataDeletionResult> deleteDemoData() async {
    _ensureWritable();
    final db = await database;
    return db.transaction((txn) async {
      // الحذف لا يستهدف أي سجل إلا إذا حمل وسم البيانات التجريبية صراحةً.
      await txn.delete(
        tableRefunds,
        where:
            'booking_id IN (SELECT id FROM $tableBookings WHERE is_demo = 1)',
      );
      await txn.delete(
        tableDepositEvents,
        where:
            'booking_id IN (SELECT id FROM $tableBookings WHERE is_demo = 1)',
      );
      final deletedPayments = await txn.delete(
        tablePayments,
        where:
            'booking_id IN (SELECT id FROM $tableBookings WHERE is_demo = 1)',
      );
      final deletedBookings = await txn.delete(
        tableBookings,
        where: 'is_demo = 1',
      );
      await txn.execute('''
        UPDATE $tableRenters
        SET is_demo = 0
        WHERE is_demo = 1
          AND EXISTS (
            SELECT 1 FROM $tableBookings booking
            WHERE booking.phone = $tableRenters.phone
              AND booking.is_demo = 0
          )
      ''');
      final deletedRenters = await txn.delete(
        tableRenters,
        where:
            '''
          is_demo = 1
          AND NOT EXISTS (
            SELECT 1 FROM $tableBookings booking
            WHERE booking.phone = $tableRenters.phone
          )
        ''',
      );
      final deletedExpenses = await txn.delete(
        tableExpenses,
        where: 'is_demo = 1',
      );
      await _recalculateRentalCounts(txn);

      final result = DemoDataDeletionResult(
        deletedPayments: deletedPayments,
        deletedBookings: deletedBookings,
        deletedRenters: deletedRenters,
        deletedExpenses: deletedExpenses,
      );
      if (result.totalDeleted > 0) {
        await _recordAudit(
          txn,
          entityType: 'demo_data',
          entityId: 'cleanup',
          action: 'deleted',
          details: 'total=${result.totalDeleted}',
        );
      }
      return result;
    });
  }

  Future<LocalDataClearResult> clearLocalData() async {
    _ensureWritable();
    final db = await database;
    return db.transaction((txn) async {
      await txn.delete(tableRefunds);
      await txn.delete(tableDepositEvents);
      final deletedPayments = await txn.delete(tablePayments);
      final deletedBookings = await txn.delete(tableBookings);
      final deletedExpenses = await txn.delete(tableExpenses);
      final deletedRenters = await txn.delete(tableRenters);
      final deletedAuditEvents = await txn.delete(tableAuditEvents);

      return LocalDataClearResult(
        deletedPayments: deletedPayments,
        deletedBookings: deletedBookings,
        deletedRenters: deletedRenters,
        deletedExpenses: deletedExpenses,
        deletedAuditEvents: deletedAuditEvents,
      );
    });
  }

  Future<String> getDatabasePath() => _resolveDatabasePath();

  Future<void> closeDatabase() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }

  Future<void> resetDatabase() async {
    await closeDatabase();
    _database = await _initDatabase();
  }

  Future<void> configureDatabasePathForTesting(String path) async {
    await closeDatabase();
    _databasePathOverride = path;
  }

  Future<void> clearTestingDatabase() async {
    final path = _databasePathOverride;
    if (path == null) {
      throw StateError('لا يوجد مسار قاعدة اختبار مهيأ.');
    }
    await closeDatabase();
    await deleteDatabase(path);
  }

  Future<int> insertExpense(Map<String, dynamic> row) async {
    _ensureWritable();
    final amount = row['amount'];
    if (amount is! num || amount <= 0 || !_isValidDate(row['date'])) {
      throw ArgumentError('قيمة المصروف يجب أن تكون أكبر من صفر.');
    }
    final db = await database;
    final expenseRow = Map<String, dynamic>.from(row)..['is_demo'] = 0;
    expenseRow['amount'] = Money.normalize(amount);
    if (expenseRow['amount'] <= 0) {
      throw ArgumentError('قيمة المصروف يجب أن تكون هللة واحدة على الأقل.');
    }
    return db.insert(tableExpenses, expenseRow);
  }

  Future<List<Map<String, dynamic>>> queryAllExpenses() async {
    final db = await database;
    return db.query(tableExpenses, orderBy: 'date DESC, id DESC');
  }

  Future<int> updateExpense(Map<String, dynamic> row) async {
    _ensureWritable();
    final id = row['id'];
    final amount = row['amount'];
    if (id is! int ||
        amount is! num ||
        amount <= 0 ||
        !_isValidDate(row['date'])) {
      throw ArgumentError('بيانات المصروف غير صالحة.');
    }
    final db = await database;
    final expenseRow = Map<String, dynamic>.from(row)..['is_demo'] = 0;
    expenseRow['amount'] = Money.normalize(amount);
    if (expenseRow['amount'] <= 0) {
      throw ArgumentError('قيمة المصروف يجب أن تكون هللة واحدة على الأقل.');
    }
    return db.update(
      tableExpenses,
      expenseRow,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteExpense(int id) async {
    _ensureWritable();
    final db = await database;
    return db.delete(tableExpenses, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<String>> getDistinctExpenseDescriptions() async {
    final db = await database;
    final result = await db.rawQuery('''
      SELECT DISTINCT description
      FROM $tableExpenses
      WHERE description IS NOT NULL AND description != ''
      ORDER BY description ASC
    ''');
    return result.map((row) => row['description'] as String).toList();
  }

  Future<Map<String, dynamic>> exportBackupData() async {
    final db = await database;
    return db.transaction((txn) async {
      final renters = await txn.query(tableRenters, orderBy: 'phone ASC');
      final bookings = await txn.query(tableBookings, orderBy: 'id ASC');
      final expenses = await txn.query(tableExpenses, orderBy: 'id ASC');
      final payments = await txn.query(tablePayments, orderBy: 'id ASC');
      final refunds = await txn.query(tableRefunds, orderBy: 'id ASC');
      final depositEvents = await txn.query(
        tableDepositEvents,
        orderBy: 'id ASC',
      );
      final auditEvents = await txn.query(tableAuditEvents, orderBy: 'id ASC');

      final backup = {
        'app': 'resthouse_app',
        'schemaVersion': backupSchemaVersion,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'data': {
          tableRenters: renters,
          tableBookings: bookings,
          tableExpenses: expenses,
          tablePayments: payments,
          tableRefunds: refunds,
          tableDepositEvents: depositEvents,
          tableAuditEvents: auditEvents,
        },
      };
      await _recordAudit(
        txn,
        entityType: 'backup',
        entityId: 'export',
        action: 'backup_created',
      );
      return backup;
    });
  }

  /// Newest successful export time, plus how many bookings were created after it.
  Future<({DateTime? lastBackupAt, int bookingsSinceBackup})>
  backupFreshness() async {
    final db = await database;
    final backupRows = await db.query(
      tableAuditEvents,
      where: 'action = ?',
      whereArgs: ['backup_created'],
      orderBy: 'created_at DESC, id DESC',
      limit: 1,
    );
    DateTime? lastBackupAt;
    if (backupRows.isNotEmpty) {
      lastBackupAt = DateTime.tryParse(
        backupRows.first['created_at']?.toString() ?? '',
      );
    }
    if (lastBackupAt == null) {
      final count =
          Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM $tableBookings'),
          ) ??
          0;
      return (lastBackupAt: null, bookingsSinceBackup: count);
    }
    final createdAfter = await db.query(
      tableAuditEvents,
      columns: ['id'],
      where: 'entity_type = ? AND action = ? AND created_at > ?',
      whereArgs: [
        'booking',
        'created',
        lastBackupAt.toUtc().toIso8601String(),
      ],
    );
    return (
      lastBackupAt: lastBackupAt,
      bookingsSinceBackup: createdAfter.length,
    );
  }

  /// Validates [backup] and returns counts/totals without reading or writing
  /// the live database.
  BackupPreview previewBackupData(Map<String, dynamic> backup) {
    final parsed = _parseAndValidateBackup(backup);
    final confirmedPayments = parsed.payments.where(
      (row) => (row['status'] ?? 'confirmed') == 'confirmed',
    );
    final createdAt = backup['createdAt'];
    return BackupPreview(
      schemaVersion: parsed.schemaVersion,
      createdAt: createdAt is String && createdAt.trim().isNotEmpty
          ? createdAt
          : null,
      renterCount: parsed.renters.length,
      bookingCount: parsed.bookings.length,
      paymentCount: parsed.payments.length,
      refundCount: parsed.refunds.length,
      depositEventCount: parsed.depositEvents.length,
      expenseCount: parsed.expenses.length,
      auditEventCount: parsed.auditEvents.length,
      includesAuditHistory: parsed.includesAuditHistory,
      includesRefunds: parsed.includesRefunds,
      includesDepositEvents: parsed.includesDepositEvents,
      isEmptyBackup:
          parsed.renters.isEmpty &&
          parsed.bookings.isEmpty &&
          parsed.payments.isEmpty &&
          parsed.refunds.isEmpty &&
          parsed.depositEvents.isEmpty &&
          parsed.expenses.isEmpty,
      bookingsTotal: Money.fromMinor(
        Money.sumMinor(parsed.bookings, 'total_price'),
      ),
      paymentsTotal: Money.fromMinor(
        Money.sumMinor(confirmedPayments, 'amount'),
      ),
      refundsTotal: Money.fromMinor(
        Money.sumMinor(parsed.refunds, 'amount'),
      ),
      depositEventsTotal: Money.fromMinor(
        Money.sumMinor(parsed.depositEvents, 'amount'),
      ),
      expensesTotal: Money.fromMinor(
        Money.sumMinor(parsed.expenses, 'amount'),
      ),
    );
  }

  Future<void> restoreBackupData(Map<String, dynamic> backup) async {
    // Parse and reject incomplete/malformed backups before any live write.
    final parsed = _parseAndValidateBackup(backup);
    final renters = parsed.renters;
    final bookings = parsed.bookings;
    final expenses = parsed.expenses;
    final payments = parsed.payments;
    final refunds = parsed.refunds;
    final depositEvents = parsed.depositEvents;
    final auditEvents = parsed.auditEvents;

    final ownsLock = !_restoreSessionActive;
    if (ownsLock) beginRestoreSession();
    try {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(tableDepositEvents);
      await txn.delete(tableRefunds);
      await txn.delete(tablePayments);
      await txn.delete(tableBookings);
      await txn.delete(tableExpenses);
      await txn.delete(tableRenters);
      await txn.delete(tableAuditEvents);

      final batch = txn.batch();
      for (final renter in renters) {
        final row = Map<String, dynamic>.from(renter)..remove('rental_count');
        batch.insert(
          tableRenters,
          row,
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }
      for (final booking in bookings) {
        batch.insert(
          tableBookings,
          booking,
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }
      for (final expense in expenses) {
        batch.insert(
          tableExpenses,
          expense,
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }
      for (final payment in payments) {
        batch.insert(
          tablePayments,
          payment,
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }
      for (final refund in refunds) {
        batch.insert(
          tableRefunds,
          refund,
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }
      for (final event in depositEvents) {
        batch.insert(
          tableDepositEvents,
          event,
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }
      if (parsed.includesAuditHistory) {
        for (final event in auditEvents) {
          batch.insert(
            tableAuditEvents,
            event,
            conflictAlgorithm: ConflictAlgorithm.abort,
          );
        }
      }
      await batch.commit(noResult: true);

      await _recalculateRentalCounts(txn);
      final violations = await txn.rawQuery('PRAGMA foreign_key_check');
      if (violations.isNotEmpty) {
        throw StateError('النسخة الاحتياطية تحتوي علاقات بيانات غير صالحة.');
      }
      if (!parsed.includesAuditHistory) {
        // v1 backups have no audit_events section. Keeping the previous
        // device's audit rows would mix two histories after operational data
        // is replaced. Choice: clear that stale audit (already deleted above)
        // and record one restore event that documents the v1 source.
        await _recordAudit(
          txn,
          entityType: 'backup',
          entityId: 'restore',
          action: 'restored',
          details:
              'schemaVersion=1; audit=cleared; refunds=0; bookings=${bookings.length}; payments=${payments.length}',
        );
      } else {
        await _recordAudit(
          txn,
          entityType: 'backup',
          entityId: 'restore',
          action: 'restored',
          details:
              'schemaVersion=${parsed.schemaVersion}; refunds=${refunds.length}; depositEvents=${depositEvents.length}; bookings=${bookings.length}; payments=${payments.length}',
        );
      }
    });
    } finally {
      if (ownsLock) endRestoreSession();
    }
  }

  _ParsedBackup _parseAndValidateBackup(Map<String, dynamic> backup) {
    if (backup['app'] != 'resthouse_app') {
      throw const FormatException(BackupRestoreCopy.invalidFile);
    }
    final schemaVersion = backup['schemaVersion'];
    if (schemaVersion is int && schemaVersion > backupSchemaVersion) {
      throw const FormatException(BackupRestoreCopy.newerVersion);
    }
    if (schemaVersion is! int ||
        (schemaVersion != backupSchemaVersionV1 &&
            schemaVersion != backupSchemaVersionV2 &&
            schemaVersion != backupSchemaVersionV3 &&
            schemaVersion != backupSchemaVersion)) {
      throw const FormatException(BackupRestoreCopy.invalidFile);
    }
    final data = backup['data'];
    if (data is! Map) {
      throw const FormatException(BackupRestoreCopy.invalidFile);
    }
    final normalized = Map<String, dynamic>.from(data);
    for (final table in coreBackupTables) {
      if (!normalized.containsKey(table) || normalized[table] is! List) {
        throw FormatException(
          BackupRestoreCopy.missingSection(BackupRestoreCopy.sectionLabel(table)),
        );
      }
    }

    final hasAuditSection =
        normalized.containsKey(tableAuditEvents) &&
        normalized[tableAuditEvents] is List;
    if (schemaVersion >= backupSchemaVersionV2 && !hasAuditSection) {
      throw FormatException(
        BackupRestoreCopy.missingSection(
          BackupRestoreCopy.sectionLabel(tableAuditEvents),
        ),
      );
    }
    if (normalized.containsKey(tableAuditEvents) &&
        normalized[tableAuditEvents] is! List) {
      throw FormatException(
        BackupRestoreCopy.missingSection(
          BackupRestoreCopy.sectionLabel(tableAuditEvents),
        ),
      );
    }

    final hasRefundsSection =
        normalized.containsKey(tableRefunds) && normalized[tableRefunds] is List;
    if (schemaVersion >= backupSchemaVersionV3 && !hasRefundsSection) {
      throw FormatException(
        BackupRestoreCopy.missingSection(
          BackupRestoreCopy.sectionLabel(tableRefunds),
        ),
      );
    }
    if (normalized.containsKey(tableRefunds) &&
        normalized[tableRefunds] is! List) {
      throw FormatException(
        BackupRestoreCopy.missingSection(
          BackupRestoreCopy.sectionLabel(tableRefunds),
        ),
      );
    }

    final renters = _rowsFromBackup(normalized[tableRenters], tableRenters);
    final bookings = _rowsFromBackup(normalized[tableBookings], tableBookings);
    final expenses = _rowsFromBackup(normalized[tableExpenses], tableExpenses);
    final payments = _rowsFromBackup(normalized[tablePayments], tablePayments);
    final refunds = hasRefundsSection
        ? _rowsFromBackup(normalized[tableRefunds], tableRefunds)
        : <Map<String, dynamic>>[];
    final hasDepositEventsSection =
        normalized.containsKey(tableDepositEvents) &&
        normalized[tableDepositEvents] is List;
    if (schemaVersion >= backupSchemaVersion && !hasDepositEventsSection) {
      throw FormatException(
        BackupRestoreCopy.missingSection(
          BackupRestoreCopy.sectionLabel(tableDepositEvents),
        ),
      );
    }
    if (normalized.containsKey(tableDepositEvents) &&
        normalized[tableDepositEvents] is! List) {
      throw FormatException(
        BackupRestoreCopy.missingSection(
          BackupRestoreCopy.sectionLabel(tableDepositEvents),
        ),
      );
    }
    final auditEvents = hasAuditSection
        ? _rowsFromBackup(normalized[tableAuditEvents], tableAuditEvents)
        : <Map<String, dynamic>>[];

    _validateBackupRows(renters, bookings, expenses, payments, refunds);
    final depositEvents = schemaVersion >= backupSchemaVersion
        ? _rowsFromBackup(normalized[tableDepositEvents], tableDepositEvents)
        : _synthesizeDepositEvents(bookings);
    _validateDepositEventRows(bookings, depositEvents);
    if (hasAuditSection) {
      _validateAuditRows(auditEvents);
    }

    return _ParsedBackup(
      schemaVersion: schemaVersion,
      renters: renters,
      bookings: bookings,
      expenses: expenses,
      payments: payments,
      refunds: refunds,
      depositEvents: depositEvents,
      auditEvents: auditEvents,
      includesAuditHistory: hasAuditSection,
      includesRefunds: hasRefundsSection,
      includesDepositEvents: hasDepositEventsSection,
    );
  }

  List<Map<String, dynamic>> _rowsFromBackup(Object? rawRows, String table) {
    if (rawRows is! List) {
      throw FormatException('بيانات جدول $table غير صالحة.');
    }
    return rawRows.map((row) {
      if (row is! Map) {
        throw FormatException('أحد سجلات جدول $table غير صالح.');
      }
      return Map<String, dynamic>.from(row);
    }).toList();
  }

  void _validateBackupRows(
    List<Map<String, dynamic>> renters,
    List<Map<String, dynamic>> bookings,
    List<Map<String, dynamic>> expenses,
    List<Map<String, dynamic>> payments,
    List<Map<String, dynamic>> refunds,
  ) {
    final renterPhones = <String>{};
    final renterPhoneKeys = <String>{};
    for (final renter in renters) {
      final phone = renter['phone'];
      final fullName = renter['full_name'];
      if (phone is! String ||
          phone.isEmpty ||
          fullName is! String ||
          fullName.trim().isEmpty) {
        throw const FormatException(
          'بيانات المستأجرين في النسخة الاحتياطية غير صالحة.',
        );
      }
      if (!renterPhones.add(phone) ||
          !renterPhoneKeys.add(PhoneInput.comparisonKey(phone))) {
        throw const FormatException(
          'تحتوي النسخة الاحتياطية على رقم مستأجر مكرر.',
        );
      }
      final notes = renter['notes'];
      if (notes != null && notes is! String) {
        throw const FormatException(
          'ملاحظات المستأجر في النسخة الاحتياطية غير صالحة.',
        );
      }
      final rating = renter['rating'];
      if (rating != null && (rating is! int || rating < 0 || rating > 5)) {
        throw const FormatException(
          'تقييم المستأجر في النسخة الاحتياطية غير صالح.',
        );
      }
      _validateOptionalFlag(renter['is_demo'], 'is_demo');
    }

    final bookingTotals = <int, int>{};
    for (final booking in bookings) {
      final phone = booking['phone'];
      if (phone is! String || !renterPhones.contains(phone)) {
        throw const FormatException('يوجد حجز غير مرتبط بمستأجر صالح.');
      }
      final id = booking['id'];
      if (id is! int || id <= 0 || bookingTotals.containsKey(id)) {
        throw const FormatException(
          'معرف حجز مفقود أو مكرر في النسخة الاحتياطية.',
        );
      }
      try {
        _validateBooking(booking);
        bookingTotals[id] = Money.toMinor(booking['total_price'] as num);
      } on ArgumentError catch (error) {
        throw FormatException(
          error.message?.toString() ?? 'بيانات الحجز غير صالحة.',
        );
      }
      final depositStatus = booking['deposit_status'] ?? depositPending;
      if (![
        depositPending,
        depositReturned,
        depositDeducted,
      ].contains(depositStatus)) {
        throw const FormatException(
          'تحتوي النسخة الاحتياطية على حالة تأمين غير صالحة.',
        );
      }
      _validateOptionalFlag(booking['is_demo'], 'is_demo');
    }

    final confirmed =
        bookings
            .where(
              (row) => (row['status'] ?? statusConfirmed) == statusConfirmed,
            )
            .toList()
          ..sort(
            (a, b) => (a['start_date'] as String).compareTo(
              b['start_date'] as String,
            ),
          );
    String? previousEnd;
    for (final booking in confirmed) {
      if (previousEnd != null &&
          (booking['start_date'] as String).compareTo(previousEnd) <= 0) {
        throw const FormatException(
          'تحتوي النسخة الاحتياطية على حجوزات مؤكدة متداخلة.',
        );
      }
      previousEnd = booking['end_date'] as String;
    }

    final expenseIds = <int>{};
    for (final expense in expenses) {
      final amount = expense['amount'];
      final date = expense['date'];
      final id = expense['id'];
      if (id != null && (id is! int || id <= 0 || !expenseIds.add(id))) {
        throw const FormatException(
          'معرف المصروف مفقود أو مكرر في النسخة الاحتياطية.',
        );
      }
      if (expense['description'] != null && expense['description'] is! String) {
        throw const FormatException(
          'وصف المصروف في النسخة الاحتياطية غير صالح.',
        );
      }
      if (expense['category'] != null && expense['category'] is! String) {
        throw const FormatException(
          'تصنيف المصروف في النسخة الاحتياطية غير صالح.',
        );
      }
      if (amount is! num ||
          !amount.isFinite ||
          amount <= 0 ||
          !_isValidDate(date)) {
        throw const FormatException(
          'بيانات المصروفات في النسخة الاحتياطية غير صالحة.',
        );
      }
      _validateOptionalFlag(expense['is_demo'], 'is_demo');
      // Expenses in this schema do not reference bookings or properties.
      // A dangling booking_id/property_id would be an unknown column and is
      // rejected here instead of being dropped at insert time.
      if (expense.containsKey('booking_id') &&
          (expense['booking_id'] is! int ||
              !bookingTotals.containsKey(expense['booking_id']))) {
        throw const FormatException(
          'يوجد مصروف مرتبط بحجز غير موجود.',
        );
      }
      expense['amount'] = Money.normalize(amount);
      if (expense['amount'] <= 0) {
        throw const FormatException('قيمة المصروف أقل من هللة.');
      }
    }

    final danglingPayments = payments.where((payment) {
      final bookingId = payment['booking_id'];
      return bookingId is int && !bookingTotals.containsKey(bookingId);
    }).length;
    if (danglingPayments > 0) {
      throw FormatException(BackupRestoreCopy.danglingPayments(danglingPayments));
    }

    final paymentIds = <int>{};
    final paidByBooking = <int, int>{};
    for (final payment in payments) {
      final bookingId = payment['booking_id'];
      final amount = payment['amount'];
      final paidAt = payment['paid_at'];
      if (bookingId is! int) {
        throw const FormatException(
          'بيانات الدفعات في النسخة الاحتياطية غير صالحة.',
        );
      }
      if (!bookingTotals.containsKey(bookingId)) {
        throw FormatException(BackupRestoreCopy.danglingPayments(1));
      }
      if (amount is! num ||
          !amount.isFinite ||
          amount <= 0 ||
          !_isValidDate(paidAt)) {
        throw const FormatException(
          'بيانات الدفعات في النسخة الاحتياطية غير صالحة.',
        );
      }
      if (payment['method'] != null && payment['method'] is! String) {
        throw const FormatException('طريقة الدفع في النسخة الاحتياطية غير صالحة.');
      }
      if (payment['note'] != null && payment['note'] is! String) {
        throw const FormatException('ملاحظة الدفعة في النسخة الاحتياطية غير صالحة.');
      }
      _validateOptionalFlag(payment['is_demo'], 'is_demo');
      final id = payment['id'];
      final status = payment['status'] ?? 'confirmed';
      if (id is! int ||
          id <= 0 ||
          !paymentIds.add(id) ||
          !['confirmed', 'voided'].contains(status)) {
        throw const FormatException('معرف الدفعة أو حالتها غير صالح أو مكرر.');
      }
      if (status == 'voided' &&
          (payment['void_reason'] is! String ||
              (payment['void_reason'] as String).trim().isEmpty ||
              payment['voided_at'] is! String ||
              DateTime.tryParse(payment['voided_at'] as String) == null)) {
        throw const FormatException(
          'الدفعة الملغاة تفتقد سبب الإلغاء أو تاريخه.',
        );
      }
      final minor = Money.toMinor(amount);
      if (minor <= 0) throw const FormatException('قيمة الدفعة أقل من هللة.');
      payment['amount'] = Money.fromMinor(minor);
      if (status == 'confirmed') {
        paidByBooking[bookingId] = (paidByBooking[bookingId] ?? 0) + minor;
      }
    }

    final refundIds = <int>{};
    final refundedByBooking = <int, int>{};
    final refundedByPayment = <int, int>{};
    final paymentsById = {
      for (final payment in payments) payment['id'] as int: payment,
    };
    for (final refund in refunds) {
      final bookingId = refund['booking_id'];
      final paymentId = refund['payment_id'];
      final amount = refund['amount'];
      final refundedAt = refund['refunded_at'];
      final reason = refund['reason'];
      final id = refund['id'];
      if (id is! int || id <= 0 || !refundIds.add(id)) {
        throw const FormatException(
          'معرف الاسترداد مفقود أو مكرر في النسخة الاحتياطية.',
        );
      }
      if (bookingId is! int || !bookingTotals.containsKey(bookingId)) {
        throw const FormatException(
          'يوجد استرداد مرتبط بحجز غير موجود.',
        );
      }
      if (amount is! num ||
          !amount.isFinite ||
          amount <= 0 ||
          !_isValidDate(refundedAt) ||
          reason is! String ||
          reason.trim().isEmpty) {
        throw const FormatException(
          'بيانات الاسترداد في النسخة الاحتياطية غير صالحة.',
        );
      }
      if ((refundedAt as String).compareTo(_todayKey()) > 0) {
        throw const FormatException(
          'يوجد استرداد بتاريخ مستقبلي في النسخة الاحتياطية.',
        );
      }
      _validateOptionalFlag(refund['is_demo'], 'is_demo');
      if (paymentId != null) {
        if (paymentId is! int || !paymentsById.containsKey(paymentId)) {
          throw const FormatException(
            'يوجد استرداد مرتبط بدفعة غير موجودة.',
          );
        }
        final payment = paymentsById[paymentId]!;
        if (payment['booking_id'] != bookingId) {
          throw const FormatException(
            'الاسترداد مرتبط بدفعة لا تخص الحجز نفسه.',
          );
        }
        if ((payment['status'] ?? 'confirmed') != 'confirmed') {
          throw const FormatException(
            'لا يمكن ربط الاسترداد بدفعة ملغاة.',
          );
        }
        final paymentRefunded =
            (refundedByPayment[paymentId] ?? 0) + Money.toMinor(amount);
        if (paymentRefunded > Money.toMinor(payment['amount'] as num)) {
          throw const FormatException(
            'تتجاوز الاستردادات قيمة الدفعة المرتبطة.',
          );
        }
        refundedByPayment[paymentId] = paymentRefunded;
      }
      final minor = Money.toMinor(amount);
      if (minor <= 0) {
        throw const FormatException('قيمة الاسترداد أقل من هللة.');
      }
      refund['amount'] = Money.fromMinor(minor);
      refund['reason'] = reason.trim();
      refundedByBooking[bookingId] =
          (refundedByBooking[bookingId] ?? 0) + minor;
    }

    for (final entry in bookingTotals.entries) {
      final paid = paidByBooking[entry.key] ?? 0;
      final refunded = refundedByBooking[entry.key] ?? 0;
      if (refunded > paid) {
        throw const FormatException(
          'تتجاوز الاستردادات الدفعات المؤكدة لأحد الحجوزات.',
        );
      }
      if (paid - refunded > entry.value) {
        throw const FormatException(
          'تتجاوز الدفعات المؤكدة إجمالي قيمة الحجز.',
        );
      }
    }
  }

  void _validateDepositEventRows(
    List<Map<String, dynamic>> bookings,
    List<Map<String, dynamic>> depositEvents,
  ) {
    final bookingIds = {
      for (final booking in bookings)
        if (booking['id'] is int) booking['id'] as int,
    };
    final eventIds = <int>{};
    final collectedByBooking = <int, int>{};
    final settledByBooking = <int, int>{};
    for (final event in depositEvents) {
      final id = event['id'];
      final bookingId = event['booking_id'];
      final type = event['type'];
      final amount = event['amount'];
      final eventDate = event['event_date'];
      final voided = event['voided'] ?? 0;
      if (id is! int || id <= 0 || !eventIds.add(id)) {
        throw const FormatException(
          'معرف حركة التأمين مفقود أو مكرر في النسخة الاحتياطية.',
        );
      }
      if (bookingId is! int || !bookingIds.contains(bookingId)) {
        throw const FormatException(
          'توجد حركة تأمين مرتبطة بحجز غير موجود.',
        );
      }
      if (![
            depositCollected,
            depositEventDeducted,
            depositEventRefunded,
          ].contains(type) ||
          amount is! num ||
          !amount.isFinite ||
          amount <= 0 ||
          !_isValidDate(eventDate)) {
        throw const FormatException(
          'بيانات سجل التأمين في النسخة الاحتياطية غير صالحة.',
        );
      }
      if ((eventDate as String).compareTo(_todayKey()) > 0) {
        throw const FormatException(
          'توجد حركة تأمين بتاريخ مستقبلي في النسخة الاحتياطية.',
        );
      }
      if (voided != 0 && voided != 1) {
        throw const FormatException(
          'حالة إلغاء حركة التأمين في النسخة الاحتياطية غير صالحة.',
        );
      }
      if (voided == 1 &&
          (event['void_reason'] is! String ||
              (event['void_reason'] as String).trim().isEmpty)) {
        throw const FormatException(
          'حركة التأمين الملغاة تفتقد سبب الإلغاء.',
        );
      }
      if (type == depositEventDeducted &&
          voided == 0 &&
          (event['reason'] is! String ||
              (event['reason'] as String).trim().isEmpty)) {
        throw const FormatException(
          'خصم التأمين في النسخة الاحتياطية بلا سبب.',
        );
      }
      _validateOptionalFlag(event['is_demo'], 'is_demo');
      final minor = Money.toMinor(amount);
      if (minor <= 0) {
        throw const FormatException('قيمة حركة التأمين أقل من هللة.');
      }
      event['amount'] = Money.fromMinor(minor);
      event['voided'] = voided;
      if (voided == 0) {
        if (type == depositCollected) {
          collectedByBooking[bookingId] =
              (collectedByBooking[bookingId] ?? 0) + minor;
        } else {
          settledByBooking[bookingId] =
              (settledByBooking[bookingId] ?? 0) + minor;
        }
      }
    }
    for (final bookingId in {...collectedByBooking.keys, ...settledByBooking.keys}) {
      final collected = collectedByBooking[bookingId] ?? 0;
      final settled = settledByBooking[bookingId] ?? 0;
      if (settled > collected) {
        throw const FormatException(
          'يتجاوز خصم أو رد التأمين المبلغ المحصّل لأحد الحجوزات.',
        );
      }
    }
  }

  void _validateAuditRows(List<Map<String, dynamic>> auditEvents) {
    final ids = <int>{};
    for (final event in auditEvents) {
      final id = event['id'];
      if (id != null && (id is! int || id <= 0 || !ids.add(id))) {
        throw const FormatException(
          'معرف حدث التدقيق مفقود أو مكرر في النسخة الاحتياطية.',
        );
      }
      final entityType = event['entity_type'];
      final entityId = event['entity_id'];
      final action = event['action'];
      final createdAt = event['created_at'];
      if (entityType is! String ||
          entityType.trim().isEmpty ||
          entityId is! String ||
          entityId.trim().isEmpty ||
          action is! String ||
          action.trim().isEmpty ||
          createdAt is! String ||
          DateTime.tryParse(createdAt) == null) {
        throw const FormatException(
          'سجل التدقيق في النسخة الاحتياطية غير صالح.',
        );
      }
      if (event['details'] != null && event['details'] is! String) {
        throw const FormatException(
          'تفاصيل حدث التدقيق في النسخة الاحتياطية غير صالحة.',
        );
      }
    }
  }

  void _validateOptionalFlag(Object? value, String field) {
    if (value == null) return;
    if (value is! int || (value != 0 && value != 1)) {
      throw FormatException('قيمة $field في النسخة الاحتياطية غير صالحة.');
    }
  }

  DateTime _parseHijriStringToGregorian(String hijriDate) {
    final parts = hijriDate.trim().split(' ');
    if (parts.length < 3) {
      throw FormatException('Invalid Hijri date format: $hijriDate');
    }

    final day = int.parse(parts.first);
    final monthName = parts.sublist(1, parts.length - 1).join(' ');
    final year = int.parse(parts.last);
    const monthNames = <String, int>{
      'محرم': 1,
      'صفر': 2,
      'ربيع الأول': 3,
      'ربيع الآخر': 4,
      'جمادى الأولى': 5,
      'جمادى الآخرة': 6,
      'رجب': 7,
      'شعبان': 8,
      'رمضان': 9,
      'شوال': 10,
      'ذو القعدة': 11,
      'ذو الحجة': 12,
    };
    final month = monthNames[monthName];
    if (month == null) {
      throw FormatException('Invalid Hijri month: $monthName');
    }

    return HijriCalendar().hijriToGregorian(year, month, day);
  }
}
