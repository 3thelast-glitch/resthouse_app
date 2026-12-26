import 'dart:convert';
import 'dart:io' as io;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart' as pp;

import '../database_helper.dart';
import '../services/theme_mode_controller.dart';
import '../utils/money.dart';
import '../utils/responsive.dart';

class SettingsPage extends StatefulWidget {
  final VoidCallback onDatabaseRestored;

  const SettingsPage({super.key, required this.onDatabaseRestored});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _isLoading = false;
  bool _restoreLocked = false;
  DateTime? _lastBackupAt;
  bool _freshnessLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadBackupFreshness();
  }

  Future<void> _loadBackupFreshness() async {
    final freshness = await DatabaseHelper.instance.backupFreshness();
    if (!mounted) return;
    setState(() {
      _lastBackupAt = freshness.lastBackupAt;
      _freshnessLoaded = true;
    });
  }

  String _relativeBackupDate(DateTime? at) {
    if (at == null) return 'لا توجد نسخة بعد';
    final local = at.toLocal();
    final now = DateTime.now();
    final days = DateTime(now.year, now.month, now.day)
        .difference(DateTime(local.year, local.month, local.day))
        .inDays;
    if (days <= 0) return 'اليوم';
    if (days == 1) return 'أمس';
    if (days == 2) return 'منذ يومين';
    if (days <= 10) return 'منذ $days أيام';
    return 'منذ $days يوماً';
  }

  String _timestamp() {
    final now = DateTime.now();
    return '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
  }

  Future<void> _writeStructuredBackup(String outputPath) async {
    final backup = await DatabaseHelper.instance.exportBackupData();
    final encoded = const JsonEncoder.withIndent('  ').convert(backup);
    await io.File(outputPath).writeAsString(encoded, flush: true);
  }

  /// Same destination rules as a manual JSON export, so the file is reachable.
  Future<String?> _chooseBackupSavePath({
    required String fileName,
    required String dialogTitle,
  }) async {
    String? outputPath;

    if (io.Platform.isWindows || io.Platform.isMacOS || io.Platform.isLinux) {
      outputPath = await FilePicker.platform.saveFile(
        dialogTitle: dialogTitle,
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
    } else if (io.Platform.isIOS) {
      // iOS لا يقدم اختيار مجلد موثوقًا للحفظ؛ نستخدم مستندات التطبيق
      // ونفعّل File Sharing في Info.plist للوصول إليها عبر تطبيق الملفات أو Finder.
      final documentsDirectory = await pp.getApplicationDocumentsDirectory();
      outputPath = p.join(documentsDirectory.path, fileName);
    } else {
      final selectedDir = await FilePicker.platform.getDirectoryPath(
        dialogTitle: dialogTitle,
      );
      if (selectedDir == null) return null;
      outputPath = p.join(selectedDir, fileName);
    }

    if (outputPath == null) return null;
    return outputPath.endsWith('.json') ? outputPath : '$outputPath.json';
  }

  String _ltrIsolate(String value) => '\u2066$value\u2069';

  String _fileNameOf(String path) => p.basename(path);

  bool _samePath(String left, String right) =>
      p.equals(p.normalize(left), p.normalize(right));

  Future<String?> _createSafetySnapshot({required String sourceBackupPath}) async {
    final snapshotPath = await _chooseBackupSavePath(
      fileName: 'resthouse_safety_${_timestamp()}.json',
      dialogTitle: 'اختر موقع حفظ نسخة الأمان',
    );
    if (snapshotPath == null) return null;
    if (_samePath(snapshotPath, sourceBackupPath)) {
      throw const FormatException(BackupRestoreCopy.snapshotSaveFailed);
    }
    await _writeStructuredBackup(snapshotPath);
    final saved = io.File(snapshotPath);
    if (!await saved.exists()) {
      throw const FormatException(BackupRestoreCopy.snapshotSaveFailed);
    }
    final decoded = jsonDecode(await saved.readAsString());
    if (decoded is! Map) {
      throw const FormatException(BackupRestoreCopy.snapshotSaveFailed);
    }
    DatabaseHelper.instance.previewBackupData(
      Map<String, dynamic>.from(decoded),
    );
    return snapshotPath;
  }

  Future<Map<String, dynamic>> _readStructuredBackup(String sourcePath) async {
    final source = io.File(sourcePath);
    if (!await source.exists()) {
      throw const FormatException(BackupRestoreCopy.invalidFile);
    }
    try {
      final decoded = jsonDecode(await source.readAsString());
      if (decoded is! Map) {
        throw const FormatException(BackupRestoreCopy.invalidFile);
      }
      return Map<String, dynamic>.from(decoded);
    } catch (_) {
      throw const FormatException(BackupRestoreCopy.invalidFile);
    }
  }

  Future<_LiveSectionCounts> _readLiveCounts() async {
    final helper = DatabaseHelper.instance;
    return _LiveSectionCounts(
      renters: (await helper.queryAllRenters()).length,
      bookings: (await helper.queryAllBookings()).length,
      payments: (await helper.queryAllPayments()).length,
      refunds: (await helper.queryAllRefunds()).length,
      depositEvents: (await helper.queryAllDepositEvents()).length,
      expenses: (await helper.queryAllExpenses()).length,
      auditEvents: (await helper.queryRecentAuditEvents(limit: 100000)).length,
    );
  }

  String _userFacingError(Object error, {required bool restoreStarted}) {
    if (error is FormatException && error.message.isNotEmpty) {
      return error.message;
    }
    if (restoreStarted) return BackupRestoreCopy.restoreFailed;
    return BackupRestoreCopy.invalidFile;
  }

  Future<void> _exportBackup() async {
    setState(() => _isLoading = true);

    try {
      final fileName = 'resthouse_backup_${_timestamp()}.json';
      final normalizedPath = await _chooseBackupSavePath(
        fileName: fileName,
        dialogTitle: 'اختر موقع حفظ النسخة الاحتياطية',
      );
      if (normalizedPath == null) return;
      await _writeStructuredBackup(normalizedPath);
      await _loadBackupFreshness();

      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Icon(Icons.check_circle, color: context.colors.successIcon, size: 28),
              SizedBox(width: 8),
              Text('تم التصدير بنجاح'),
            ],
          ),
          content: Text(
            io.Platform.isIOS
                ? 'تم حفظ نسخة JSON في مجلد مستندات التطبيق. يمكنك الوصول إليها من تطبيق الملفات أو Finder عند توصيل iPhone.\n\n$normalizedPath'
                : 'تم حفظ نسخة JSON مهيكلة من البيانات في المسار التالي:\n\n$normalizedPath',
            style: const TextStyle(height: 1.4),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: context.colors.primary,
                foregroundColor: context.colors.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text('حسناً'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('خطأ أثناء تصدير البيانات: $error'),
            backgroundColor: context.colors.errorText,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showRestoreMessage(String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('الاستعادة'),
        content: Text(message, style: const TextStyle(height: 1.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('حسنًا'),
          ),
        ],
      ),
    );
  }

  Future<void> _importBackup() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (result == null || result.files.single.path == null) return;
    final sourcePath = result.files.single.path!;

    setState(() => _isLoading = true);
    var restoreStarted = false;
    try {
      final backup = await _readStructuredBackup(sourcePath);
      final preview = DatabaseHelper.instance.previewBackupData(backup);
      final liveCounts = await _readLiveCounts();
      if (!mounted) return;
      setState(() => _isLoading = false);

      final confirm = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => _RestorePreviewDialog(
          preview: preview,
          liveCounts: liveCounts,
        ),
      );
      if (confirm != true) return;

      if (!mounted) return;
      setState(() {
        _isLoading = true;
        _restoreLocked = true;
      });
      DatabaseHelper.instance.beginRestoreSession();
      try {
        String? snapshotPath;
        try {
          snapshotPath = await _createSafetySnapshot(
            sourceBackupPath: sourcePath,
          );
        } catch (_) {
          await _showRestoreMessage(BackupRestoreCopy.snapshotSaveFailed);
          return;
        }
        if (snapshotPath == null) {
          await _showRestoreMessage(BackupRestoreCopy.snapshotCancelled);
          return;
        }

        restoreStarted = true;
        await DatabaseHelper.instance.restoreBackupData(backup);
        await _loadBackupFreshness();
        widget.onDatabaseRestored();

        if (!mounted) return;
        final snapshotName = _fileNameOf(snapshotPath);
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            scrollable: true,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Text('تمت الاستعادة بنجاح'),
            content: Text(
              'حُفظت بياناتك السابقة في الملف: ${_ltrIsolate(snapshotName)} وللرجوع إليها، استعد هذا الملف من الإعدادات.',
              style: const TextStyle(height: 1.5),
            ),
            actions: [
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.colors.primary,
                  foregroundColor: context.colors.onPrimary,
                  minimumSize: const Size(48, 48),
                ),
                child: const Text('موافق'),
              ),
            ],
          ),
        );
      } finally {
        DatabaseHelper.instance.endRestoreSession();
      }
    } catch (error) {
      await _showRestoreMessage(
        _userFacingError(error, restoreStarted: restoreStarted),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _restoreLocked = false;
        });
      }
    }
  }

  Future<void> _clearLocalData() async {
    final shouldClear =
        await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            scrollable: true,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                Icon(Icons.delete_forever, color: context.colors.errorText),
                SizedBox(width: 8),
                Expanded(child: Text('مسح جميع البيانات المحلية')),
              ],
            ),
            content: const Text(
              'سيُمسح جميع المستأجرين والحجوزات والدفعات والاستردادات والمصروفات وسجل التدقيق من هذا الجهاز. لا يمكن التراجع عن المسح من داخل التطبيق، لكن سيُنشئ التطبيق نسخة استعادة JSON تلقائية قبل التنفيذ.',
              style: TextStyle(height: 1.5),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.colors.errorText,
                  foregroundColor: context.colors.onError,
                ),
                child: const Text('مسح جميع البيانات'),
              ),
            ],
          ),
        ) ??
        false;
    if (!shouldClear) return;

    setState(() => _isLoading = true);
    try {
      final recoveryPath = await _chooseBackupSavePath(
        fileName: 'resthouse_safety_${_timestamp()}.json',
        dialogTitle: 'اختر موقع حفظ نسخة الأمان',
      );
      if (recoveryPath == null) return;
      await _writeStructuredBackup(recoveryPath);
      final result = await DatabaseHelper.instance.clearLocalData();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Icon(Icons.check_circle, color: context.colors.successIcon, size: 28),
              SizedBox(width: 8),
              Text('أصبحت القوائم فارغة'),
            ],
          ),
          content: Text(
            result.totalDeleted == 0
                ? 'لا توجد سجلات محلية لمسحها.\n\nأُنشئت نسخة الاستعادة هنا:\n$recoveryPath'
                : 'مُسح ${result.totalDeleted} سجلًا محليًا، وأصبحت قوائم الحجوزات والمستأجرين والتقارير المالية فارغة.\n\nأُنشئت نسخة الاستعادة هنا:\n$recoveryPath',
            style: const TextStyle(height: 1.5),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: context.colors.primary,
                foregroundColor: context.colors.onPrimary,
              ),
              child: const Text('موافق'),
            ),
          ],
        ),
      );
      if (mounted) widget.onDatabaseRestored();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تعذر مسح البيانات المحلية: $error'),
            backgroundColor: context.colors.errorText,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_restoreLocked,
      child: Scaffold(
      backgroundColor: context.colors.background,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              children: [
                const _AppearanceCard(),
                const SizedBox(height: 16),
                Card(
              color: context.colors.surface,
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.all(32.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // أيقونة إعدادات عليا مع خلفية خفيفة
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: context.colors.settingsHeaderSurface,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.settings_backup_restore_outlined,
                          size: 48,
                          color: context.colors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'إدارة البيانات والنسخ الاحتياطي',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20.sp(context),
                        fontWeight: FontWeight.bold,
                        color: context.colors.heading,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_freshnessLoaded)
                      Text(
                        'آخر نسخة احتياطية: ${_relativeBackupDate(_lastBackupAt)}',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.sp(context),
                          color: context.colors.secondaryText,
                        ),
                      ),
                    const SizedBox(height: 12),
                    Text(
                      'احمِ بيانات استراحتك من الضياع. يمكنك عمل نسخة احتياطية كاملة للملفات وحفظها على حاسوبك أو هاتفك واستعادتها في أي وقت.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.sp(context),
                        color: context.colors.secondaryText,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 32),
                    const Divider(height: 1),
                    const SizedBox(height: 32),
                    if (_isLoading)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            children: [
                              CircularProgressIndicator(
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  context.colors.primary,
                                ),
                              ),
                              if (_restoreLocked) ...[
                                const SizedBox(height: 12),
                                const Text(
                                  BackupRestoreCopy.restoreProgress,
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    else ...[
                      // زر تصدير البيانات
                      ElevatedButton.icon(
                        onPressed: _exportBackup,
                        icon: const Icon(Icons.cloud_upload_outlined, size: 22),
                        label: const Text(
                          'تصدير نسخة احتياطية JSON',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: context.colors.primary,
                          foregroundColor: context.colors.onPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 1,
                        ),
                      ),
                      const SizedBox(height: 16),
                      // زر استيراد البيانات
                      OutlinedButton.icon(
                        onPressed: _importBackup,
                        icon: const Icon(
                          Icons.cloud_download_outlined,
                          size: 22,
                        ),
                        label: const Text(
                          'استيراد نسخة احتياطية JSON',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: context.colors.primary,
                          side: BorderSide(
                            color: context.colors.primary,
                            width: 1.5,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: _clearLocalData,
                        icon: const Icon(Icons.delete_forever, size: 22),
                        label: const Text(
                          'مسح جميع البيانات المحلية',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: context.colors.errorText,
                          side: BorderSide(
                            color: context.colors.errorText,
                            width: 1.5,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 32),
                    // ملاحظة تحذيرية في الأسفل
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: context.colors.warningBannerFill,
                        border: Border.all(color: context.colors.warningBannerBorder),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            color: context.colors.warningBannerIcon,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'نصيحة: ينصح بعمل نسخة احتياطية دورياً وحفظها في مكان آمن خارج الجهاز.',
                              style: TextStyle(
                                fontSize: 11.sp(context),
                                color: context.colors.warningBannerText,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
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
}

class _AppearanceCard extends StatelessWidget {
  const _AppearanceCard();

  @override
  Widget build(BuildContext context) {
    final controller = ThemeModeScope.maybeOf(context);
    final mode = controller?.mode ?? ThemeMode.system;

    return Card(
      color: context.colors.surface,
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'المظهر',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20.sp(context),
                fontWeight: FontWeight.bold,
                color: context.colors.heading,
              ),
            ),
            const SizedBox(height: 16),
            SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.system,
                  label: Text('النظام'),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.light,
                  label: Text('فاتح'),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.dark,
                  label: Text('داكن'),
                ),
              ],
              selected: {mode},
              showSelectedIcon: false,
              onSelectionChanged: (selection) {
                controller?.setMode(selection.first);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveSectionCounts {
  const _LiveSectionCounts({
    required this.renters,
    required this.bookings,
    required this.payments,
    required this.refunds,
    required this.depositEvents,
    required this.expenses,
    required this.auditEvents,
  });

  final int renters;
  final int bookings;
  final int payments;
  final int refunds;
  final int depositEvents;
  final int expenses;
  final int auditEvents;
}

class _RestorePreviewDialog extends StatelessWidget {
  const _RestorePreviewDialog({
    required this.preview,
    required this.liveCounts,
  });

  final BackupPreview preview;
  final _LiveSectionCounts liveCounts;

  bool _stackRows(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1) >= 1.5;

  String _countValue(int backupCount, int currentCount) =>
      '$backupCount (الحالي: $currentCount)';

  String _formatBackupDate(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
    final local = parsed.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '${local.year}-$month-$day';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final stacked = _stackRows(context);
    final warningText = preview.isEmptyBackup
        ? '${BackupRestoreCopy.emptyBackup}\n\n${BackupRestoreCopy.replaceWarning}'
        : BackupRestoreCopy.replaceWarning;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 420,
          maxHeight: MediaQuery.sizeOf(context).height - 48,
        ),
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'معاينة النسخة الاحتياطية',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (preview.createdAt != null) ...[
                      const SizedBox(height: 12),
                      _PreviewRow(
                        label: 'تاريخ النسخة',
                        value: _formatBackupDate(preview.createdAt!),
                        stacked: stacked,
                        ltrValue: true,
                      ),
                    ],
                    const SizedBox(height: 12),
                    _PreviewCard(
                      children: [
                        _PreviewRow(
                          label: 'المستأجرون',
                          value: _countValue(
                            preview.renterCount,
                            liveCounts.renters,
                          ),
                          stacked: stacked,
                        ),
                        _PreviewRow(
                          label: 'الحجوزات',
                          value: _countValue(
                            preview.bookingCount,
                            liveCounts.bookings,
                          ),
                          stacked: stacked,
                        ),
                        _PreviewRow(
                          label: 'الدفعات',
                          value: _countValue(
                            preview.paymentCount,
                            liveCounts.payments,
                          ),
                          stacked: stacked,
                        ),
                        if (preview.includesRefunds)
                          _PreviewRow(
                            label: 'الاستردادات',
                            value: _countValue(
                              preview.refundCount,
                              liveCounts.refunds,
                            ),
                            stacked: stacked,
                          )
                        else
                          const Text(
                            BackupRestoreCopy.legacyRefundsMissing,
                            style: TextStyle(height: 1.5),
                          ),
                        if (preview.includesDepositEvents)
                          _PreviewRow(
                            label: 'سجل التأمين',
                            value: _countValue(
                              preview.depositEventCount,
                              liveCounts.depositEvents,
                            ),
                            stacked: stacked,
                          )
                        else
                          const Text(
                            BackupRestoreCopy.legacyDepositEventsMissing,
                            style: TextStyle(height: 1.5),
                          ),
                        _PreviewRow(
                          label: 'المصروفات',
                          value: _countValue(
                            preview.expenseCount,
                            liveCounts.expenses,
                          ),
                          stacked: stacked,
                        ),
                        if (preview.includesAuditHistory)
                          _PreviewRow(
                            label: 'سجل العمليات',
                            value: _countValue(
                              preview.auditEventCount,
                              liveCounts.auditEvents,
                            ),
                            stacked: stacked,
                          )
                        else
                          const Text(
                            BackupRestoreCopy.v1AuditMissing,
                            style: TextStyle(height: 1.5),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _PreviewCard(
                      children: [
                        _PreviewRow(
                          label: 'إجمالي قيمة الحجوزات',
                          value:
                              Money.format(
                                preview.bookingsTotal,
                                withCurrency: true,
                              ),
                          stacked: stacked,
                          boldValue: true,
                          ltrValue: true,
                        ),
                        _PreviewRow(
                          label: 'إجمالي المبالغ المدفوعة',
                          value:
                              Money.format(
                                preview.paymentsTotal,
                                withCurrency: true,
                              ),
                          stacked: stacked,
                          boldValue: true,
                          ltrValue: true,
                        ),
                        _PreviewRow(
                          label: 'إجمالي المصروفات',
                          value:
                              Money.format(
                                preview.expensesTotal,
                                withCurrency: true,
                              ),
                          stacked: stacked,
                          boldValue: true,
                          ltrValue: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.errorContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: scheme.onErrorContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              warningText,
                              style: TextStyle(
                                color: scheme.onErrorContainer,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: stacked
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _confirmButton(context, scheme),
                        const SizedBox(height: 8),
                        _cancelButton(context),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(child: _cancelButton(context)),
                        const SizedBox(width: 8),
                        Expanded(child: _confirmButton(context, scheme)),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cancelButton(BuildContext context) {
    return SizedBox(
      height: 48,
      child: TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('إلغاء'),
      ),
    );
  }

  Widget _confirmButton(BuildContext context, ColorScheme scheme) {
    return SizedBox(
      height: 48,
      width: double.infinity,
      child: ElevatedButton(
        onPressed: () => Navigator.pop(context, true),
        style: ElevatedButton.styleFrom(
          backgroundColor: scheme.error,
          foregroundColor: scheme.onError,
          minimumSize: const Size(48, 48),
        ),
        child: const Text('حفظ نسخة أمان ثم الاستعادة'),
      ),
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.colors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.colors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({
    required this.label,
    required this.value,
    required this.stacked,
    this.boldValue = false,
    this.ltrValue = false,
  });

  final String label;
  final String value;
  final bool stacked;
  final bool boldValue;
  final bool ltrValue;

  @override
  Widget build(BuildContext context) {
    final valueWidget = Text(
      value,
      style: TextStyle(
        fontWeight: boldValue ? FontWeight.bold : FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final isolatedValue = ltrValue
        ? Directionality(textDirection: TextDirection.ltr, child: valueWidget)
        : valueWidget;

    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label),
          const SizedBox(height: 4),
          isolatedValue,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label)),
        const SizedBox(width: 12),
        isolatedValue,
      ],
    );
  }
}
