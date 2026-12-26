import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Compile-time light tokens. Kept so light [ThemeData] stays identical to the
/// pre-dark values. Widgets must read [AppPalette] from context instead.
abstract final class AppColors {
  static const background = Color(0xFFF8FAFC);
  static const surface = Color(0xFFFFFFFF);
  static const text = Color(0xFF111827);
  static const heading = Color(0xFF0F172A);
  static const secondaryText = Color(0xFF475569);
  static const primary = Color(0xFF0F766E);
  static const primaryPressed = Color(0xFF115E59);
  static const selectedSurface = Color(0xFFCCFBF1);
  static const divider = Color(0xFFD1D9E0);
  static const fieldBorder = Color(0xFF64748B);

  static const successText = Color(0xFF166534);
  static const successSurface = Color(0xFFDCFCE7);
  static const warningText = Color(0xFF92400E);
  static const warningSurface = Color(0xFFFEF3C7);
  static const errorText = Color(0xFFB91C1C);
  static const errorSurface = Color(0xFFFEE2E2);
  static const neutralText = secondaryText;
  static const neutralSurface = Color(0xFFE2E8F0);

  /// Semantic KPI colors. Use these on dashboard and finance money cards.
  static const netTeal = Color(0xFF0F5C4D);
  static const receivedEmerald = Color(0xFF15803D);
  static const outstandingOchre = Color(0xFFB45309);
  static const outstandingBackground = Color(0xFFFFFBEB);
  static const bookingsSlate = Color(0xFF475569);
  static const expensesTerracotta = Color(0xFFB91C1C);
}

abstract final class AppSpacing {
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
}

abstract final class AppRadius {
  static const medium = 12.0;
  static const large = 16.0;

  /// Shared corner scale: KPI cards, tiles, chips, and pills.
  static const card = 16.0;
  static const tile = 12.0;
  static const chip = 8.0;
  static const pill = 999.0;
}

@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.isDark,
    required this.background,
    required this.surface,
    required this.elevated,
    required this.recessed,
    required this.text,
    required this.heading,
    required this.secondaryText,
    required this.tertiaryText,
    required this.disabledText,
    required this.primary,
    required this.primaryPressed,
    required this.onPrimary,
    required this.selectedSurface,
    required this.divider,
    required this.fieldBorder,
    required this.borderStrong,
    required this.successText,
    required this.successSurface,
    required this.warningText,
    required this.warningSurface,
    required this.errorText,
    required this.errorSurface,
    required this.neutralText,
    required this.neutralSurface,
    required this.netTeal,
    required this.receivedEmerald,
    required this.outstandingOchre,
    required this.outstandingBackground,
    required this.outstandingBorder,
    required this.bookingsSlate,
    required this.expensesTerracotta,
    required this.warningBannerFill,
    required this.warningBannerBorder,
    required this.warningBannerText,
    required this.warningBannerIcon,
    required this.chartReceived,
    required this.chartExpenses,
    required this.chartBookings,
    required this.chartNet,
    required this.chartComparisonBReceived,
    required this.chartComparisonBExpenses,
    required this.chartAdvancedBReceived,
    required this.chartAdvancedBExpenses,
    required this.chartGrid,
    required this.chartAxis,
    required this.chartTooltip,
    required this.comparisonAccent,
    required this.categorySalary,
    required this.categoryUtilities,
    required this.categoryMaintenance,
    required this.categoryOther,
    required this.successIcon,
    required this.infoSurface,
    required this.infoText,
    required this.activityBookingSurface,
    required this.activityExpenseSurface,
    required this.statusCancelledSurface,
    required this.statusPendingSurface,
    required this.statusConfirmedSurface,
    required this.settingsHeaderSurface,
    required this.depositAvatarFill,
    required this.shadow,
    required this.dropShadow,
    required this.cardShadow,
    required this.bookedDayMarker,
    required this.appBarBackground,
    required this.appBarForeground,
    required this.appBarBorder,
    required this.hijriUnselectedDay,
    required this.indigoAccent,
    required this.onError,
    required this.pieLabel,
    required this.snackBarBackground,
    required this.snackBarForeground,
  });

  final bool isDark;
  final Color background;
  final Color surface;
  final Color elevated;
  final Color recessed;
  final Color text;
  final Color heading;
  final Color secondaryText;
  final Color tertiaryText;
  final Color disabledText;
  final Color primary;
  final Color primaryPressed;
  final Color onPrimary;
  final Color selectedSurface;
  final Color divider;
  final Color fieldBorder;
  final Color borderStrong;
  final Color successText;
  final Color successSurface;
  final Color warningText;
  final Color warningSurface;
  final Color errorText;
  final Color errorSurface;
  final Color neutralText;
  final Color neutralSurface;
  final Color netTeal;
  final Color receivedEmerald;
  final Color outstandingOchre;
  final Color outstandingBackground;
  final Color outstandingBorder;
  final Color bookingsSlate;
  final Color expensesTerracotta;
  final Color warningBannerFill;
  final Color warningBannerBorder;
  final Color warningBannerText;
  final Color warningBannerIcon;
  final Color chartReceived;
  final Color chartExpenses;
  final Color chartBookings;
  final Color chartNet;
  final Color chartComparisonBReceived;
  final Color chartComparisonBExpenses;
  final Color chartAdvancedBReceived;
  final Color chartAdvancedBExpenses;
  final Color chartGrid;
  final Color chartAxis;
  final Color chartTooltip;
  final Color comparisonAccent;
  final Color categorySalary;
  final Color categoryUtilities;
  final Color categoryMaintenance;
  final Color categoryOther;
  final Color successIcon;
  final Color infoSurface;
  final Color infoText;
  final Color activityBookingSurface;
  final Color activityExpenseSurface;
  final Color statusCancelledSurface;
  final Color statusPendingSurface;
  final Color statusConfirmedSurface;
  final Color settingsHeaderSurface;
  final Color depositAvatarFill;
  final Color shadow;
  final Color dropShadow;
  final Color cardShadow;
  final Color bookedDayMarker;
  final Color appBarBackground;
  final Color appBarForeground;
  final Color appBarBorder;
  final Color hijriUnselectedDay;
  final Color indigoAccent;
  final Color onError;
  final Color pieLabel;
  final Color snackBarBackground;
  final Color snackBarForeground;

  static const light = AppPalette(
    isDark: false,
    background: AppColors.background,
    surface: AppColors.surface,
    elevated: AppColors.surface,
    recessed: AppColors.background,
    text: AppColors.text,
    heading: AppColors.heading,
    secondaryText: AppColors.secondaryText,
    tertiaryText: AppColors.secondaryText,
    disabledText: AppColors.secondaryText,
    primary: AppColors.primary,
    primaryPressed: AppColors.primaryPressed,
    onPrimary: Colors.white,
    selectedSurface: AppColors.selectedSurface,
    divider: AppColors.divider,
    fieldBorder: AppColors.fieldBorder,
    borderStrong: AppColors.fieldBorder,
    successText: AppColors.successText,
    successSurface: AppColors.successSurface,
    warningText: AppColors.warningText,
    warningSurface: AppColors.warningSurface,
    errorText: AppColors.errorText,
    errorSurface: AppColors.errorSurface,
    neutralText: AppColors.neutralText,
    neutralSurface: AppColors.neutralSurface,
    netTeal: AppColors.netTeal,
    receivedEmerald: AppColors.receivedEmerald,
    outstandingOchre: AppColors.outstandingOchre,
    outstandingBackground: AppColors.outstandingBackground,
    outstandingBorder: AppColors.divider,
    bookingsSlate: AppColors.bookingsSlate,
    expensesTerracotta: AppColors.expensesTerracotta,
    warningBannerFill: AppColors.warningSurface,
    warningBannerBorder: Color(0xFFFFE082), // Colors.amber.shade200
    warningBannerText: Color(0xFF78350F),
    warningBannerIcon: Color(0xFFFF8F00), // Colors.amber.shade800
    chartReceived: Color(0xFF10B981),
    chartExpenses: Color(0xFFEF4444),
    chartBookings: Color(0xFF94A3B8),
    chartNet: AppColors.netTeal,
    chartComparisonBReceived: Color(0xFF60A5FA),
    chartComparisonBExpenses: AppColors.warningText,
    chartAdvancedBReceived: Color(0xFF3B82F6),
    chartAdvancedBExpenses: Color(0xFFF59E0B),
    chartGrid: Color(0x1F000000),
    chartAxis: AppColors.secondaryText,
    chartTooltip: AppColors.heading,
    comparisonAccent: AppColors.primary,
    categorySalary: Color(0xFF3B82F6),
    categoryUtilities: Color(0xFFF59E0B),
    categoryMaintenance: Color(0xFFEF4444),
    categoryOther: Color(0xFF10B981),
    successIcon: Color(0xFF10B981),
    infoSurface: Color(0xFFE0F2FE),
    infoText: Color(0xFF0284C7),
    activityBookingSurface: Color(0xFFECFDF5),
    activityExpenseSurface: Color(0xFFFEF2F2),
    statusCancelledSurface: Color(0xFFFEF2F2),
    statusPendingSurface: Color(0xFFFFFBEB),
    statusConfirmedSurface: Color(0xFFECFDF5),
    settingsHeaderSurface: Color(0xFFECFDF5),
    depositAvatarFill: Color(0xFFFDE68A),
    shadow: Color(0x0A000000),
    dropShadow: Color(0x0D000000),
    cardShadow: Color(0x1A0F172A),
    bookedDayMarker: Color(0xFFF59E0B),
    appBarBackground: AppColors.primary,
    appBarForeground: Colors.white,
    appBarBorder: Colors.transparent,
    hijriUnselectedDay: Colors.black87,
    indigoAccent: AppColors.primary,
    onError: Colors.white,
    pieLabel: Colors.white,
    snackBarBackground: AppColors.heading,
    snackBarForeground: Colors.white,
  );

  static const dark = AppPalette(
    isDark: true,
    background: Color(0xFF0B1114),
    surface: Color(0xFF131C21),
    elevated: Color(0xFF1A262C),
    recessed: Color(0xFF213038),
    text: Color(0xFFF1F5F9),
    heading: Color(0xFFF1F5F9),
    secondaryText: Color(0xFFA3B4BE),
    tertiaryText: Color(0xFF7B909D),
    disabledText: Color(0xFF4B5F6B),
    primary: Color(0xFF1BB5A3),
    primaryPressed: Color(0xFF159E8E),
    onPrimary: Color(0xFF041E1B),
    selectedSurface: Color(0xFF143F3A),
    divider: Color(0xFF25353E),
    fieldBorder: Color(0xFF364C58),
    borderStrong: Color(0xFF364C58),
    successText: Color(0xFF34D399),
    successSurface: Color(0xFF12352A),
    warningText: Color(0xFFFDE68A),
    warningSurface: Color(0xFF261F10),
    errorText: Color(0xFFF87171),
    errorSurface: Color(0xFF3A1C1C),
    neutralText: Color(0xFFA3B4BE),
    neutralSurface: Color(0xFF213038),
    netTeal: Color(0xFF2DD4BF),
    receivedEmerald: Color(0xFF34D399),
    outstandingOchre: Color(0xFFFBBF24),
    outstandingBackground: Color(0xFF211D12),
    outstandingBorder: Color(0xFF5C4618),
    bookingsSlate: Color(0xFF94A3B8),
    expensesTerracotta: Color(0xFFF87171),
    warningBannerFill: Color(0xFF261F10),
    warningBannerBorder: Color(0xFF634B17),
    warningBannerText: Color(0xFFFDE68A),
    warningBannerIcon: Color(0xFFFDE68A),
    chartReceived: Color(0xFF34D399),
    chartExpenses: Color(0xFFF87171),
    chartBookings: Color(0xFF94A3B8),
    chartNet: Color(0xFF2DD4BF),
    chartComparisonBReceived: Color(0xFF7DD3FC),
    chartComparisonBExpenses: Color(0xFFFBBF24),
    chartAdvancedBReceived: Color(0xFF60A5FA),
    chartAdvancedBExpenses: Color(0xFFFBBF24),
    chartGrid: Color(0xFF22313A),
    chartAxis: Color(0xFFA3B4BE),
    chartTooltip: Color(0xFF1E2C34),
    comparisonAccent: Color(0xFF1BB5A3),
    categorySalary: Color(0xFF60A5FA),
    categoryUtilities: Color(0xFFFBBF24),
    categoryMaintenance: Color(0xFFF87171),
    categoryOther: Color(0xFF34D399),
    successIcon: Color(0xFF34D399),
    infoSurface: Color(0xFF1A2A33),
    infoText: Color(0xFF7DD3FC),
    activityBookingSurface: Color(0xFF12352A),
    activityExpenseSurface: Color(0xFF3A1C1C),
    statusCancelledSurface: Color(0xFF3A1C1C),
    statusPendingSurface: Color(0xFF261F10),
    statusConfirmedSurface: Color(0xFF12352A),
    settingsHeaderSurface: Color(0xFF143F3A),
    depositAvatarFill: Color(0xFF5C4618),
    shadow: Color(0x66000000),
    dropShadow: Color(0x66000000),
    cardShadow: Color(0x66000000),
    bookedDayMarker: Color(0xFFFBBF24),
    appBarBackground: Color(0xFF10191E),
    appBarForeground: Color(0xFFF1F5F9),
    appBarBorder: Color(0xFF25353E),
    hijriUnselectedDay: Color(0xFFF1F5F9),
    indigoAccent: Color(0xFF1BB5A3),
    onError: Colors.white,
    pieLabel: Colors.white,
    snackBarBackground: Color(0xFF1A262C),
    snackBarForeground: Color(0xFFF1F5F9),
  );

  static AppPalette of(BuildContext context) {
    final extension = Theme.of(context).extension<AppPalette>();
    if (extension != null) return extension;
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  SystemUiOverlayStyle get overlayStyle {
    if (isDark) {
      return const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Color(0xFF0B1114),
        systemNavigationBarIconBrightness: Brightness.light,
      );
    }
    // Light app bar is brand teal, so status icons stay light as they do today
    // when AppBar estimates overlay from the dark teal background.
    return const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: AppColors.surface,
      systemNavigationBarIconBrightness: Brightness.dark,
    );
  }

  @override
  AppPalette copyWith({
    bool? isDark,
    Color? background,
    Color? surface,
    Color? elevated,
    Color? recessed,
    Color? text,
    Color? heading,
    Color? secondaryText,
    Color? tertiaryText,
    Color? disabledText,
    Color? primary,
    Color? primaryPressed,
    Color? onPrimary,
    Color? selectedSurface,
    Color? divider,
    Color? fieldBorder,
    Color? borderStrong,
    Color? successText,
    Color? successSurface,
    Color? warningText,
    Color? warningSurface,
    Color? errorText,
    Color? errorSurface,
    Color? neutralText,
    Color? neutralSurface,
    Color? netTeal,
    Color? receivedEmerald,
    Color? outstandingOchre,
    Color? outstandingBackground,
    Color? outstandingBorder,
    Color? bookingsSlate,
    Color? expensesTerracotta,
    Color? warningBannerFill,
    Color? warningBannerBorder,
    Color? warningBannerText,
    Color? warningBannerIcon,
    Color? chartReceived,
    Color? chartExpenses,
    Color? chartBookings,
    Color? chartNet,
    Color? chartComparisonBReceived,
    Color? chartComparisonBExpenses,
    Color? chartAdvancedBReceived,
    Color? chartAdvancedBExpenses,
    Color? chartGrid,
    Color? chartAxis,
    Color? chartTooltip,
    Color? comparisonAccent,
    Color? categorySalary,
    Color? categoryUtilities,
    Color? categoryMaintenance,
    Color? categoryOther,
    Color? successIcon,
    Color? infoSurface,
    Color? infoText,
    Color? activityBookingSurface,
    Color? activityExpenseSurface,
    Color? statusCancelledSurface,
    Color? statusPendingSurface,
    Color? statusConfirmedSurface,
    Color? settingsHeaderSurface,
    Color? depositAvatarFill,
    Color? shadow,
    Color? dropShadow,
    Color? cardShadow,
    Color? bookedDayMarker,
    Color? appBarBackground,
    Color? appBarForeground,
    Color? appBarBorder,
    Color? hijriUnselectedDay,
    Color? indigoAccent,
    Color? onError,
    Color? pieLabel,
    Color? snackBarBackground,
    Color? snackBarForeground,
  }) {
    return AppPalette(
      isDark: isDark ?? this.isDark,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      elevated: elevated ?? this.elevated,
      recessed: recessed ?? this.recessed,
      text: text ?? this.text,
      heading: heading ?? this.heading,
      secondaryText: secondaryText ?? this.secondaryText,
      tertiaryText: tertiaryText ?? this.tertiaryText,
      disabledText: disabledText ?? this.disabledText,
      primary: primary ?? this.primary,
      primaryPressed: primaryPressed ?? this.primaryPressed,
      onPrimary: onPrimary ?? this.onPrimary,
      selectedSurface: selectedSurface ?? this.selectedSurface,
      divider: divider ?? this.divider,
      fieldBorder: fieldBorder ?? this.fieldBorder,
      borderStrong: borderStrong ?? this.borderStrong,
      successText: successText ?? this.successText,
      successSurface: successSurface ?? this.successSurface,
      warningText: warningText ?? this.warningText,
      warningSurface: warningSurface ?? this.warningSurface,
      errorText: errorText ?? this.errorText,
      errorSurface: errorSurface ?? this.errorSurface,
      neutralText: neutralText ?? this.neutralText,
      neutralSurface: neutralSurface ?? this.neutralSurface,
      netTeal: netTeal ?? this.netTeal,
      receivedEmerald: receivedEmerald ?? this.receivedEmerald,
      outstandingOchre: outstandingOchre ?? this.outstandingOchre,
      outstandingBackground:
          outstandingBackground ?? this.outstandingBackground,
      outstandingBorder: outstandingBorder ?? this.outstandingBorder,
      bookingsSlate: bookingsSlate ?? this.bookingsSlate,
      expensesTerracotta: expensesTerracotta ?? this.expensesTerracotta,
      warningBannerFill: warningBannerFill ?? this.warningBannerFill,
      warningBannerBorder: warningBannerBorder ?? this.warningBannerBorder,
      warningBannerText: warningBannerText ?? this.warningBannerText,
      warningBannerIcon: warningBannerIcon ?? this.warningBannerIcon,
      chartReceived: chartReceived ?? this.chartReceived,
      chartExpenses: chartExpenses ?? this.chartExpenses,
      chartBookings: chartBookings ?? this.chartBookings,
      chartNet: chartNet ?? this.chartNet,
      chartComparisonBReceived:
          chartComparisonBReceived ?? this.chartComparisonBReceived,
      chartComparisonBExpenses:
          chartComparisonBExpenses ?? this.chartComparisonBExpenses,
      chartAdvancedBReceived:
          chartAdvancedBReceived ?? this.chartAdvancedBReceived,
      chartAdvancedBExpenses:
          chartAdvancedBExpenses ?? this.chartAdvancedBExpenses,
      chartGrid: chartGrid ?? this.chartGrid,
      chartAxis: chartAxis ?? this.chartAxis,
      chartTooltip: chartTooltip ?? this.chartTooltip,
      comparisonAccent: comparisonAccent ?? this.comparisonAccent,
      categorySalary: categorySalary ?? this.categorySalary,
      categoryUtilities: categoryUtilities ?? this.categoryUtilities,
      categoryMaintenance: categoryMaintenance ?? this.categoryMaintenance,
      categoryOther: categoryOther ?? this.categoryOther,
      successIcon: successIcon ?? this.successIcon,
      infoSurface: infoSurface ?? this.infoSurface,
      infoText: infoText ?? this.infoText,
      activityBookingSurface:
          activityBookingSurface ?? this.activityBookingSurface,
      activityExpenseSurface:
          activityExpenseSurface ?? this.activityExpenseSurface,
      statusCancelledSurface:
          statusCancelledSurface ?? this.statusCancelledSurface,
      statusPendingSurface: statusPendingSurface ?? this.statusPendingSurface,
      statusConfirmedSurface:
          statusConfirmedSurface ?? this.statusConfirmedSurface,
      settingsHeaderSurface:
          settingsHeaderSurface ?? this.settingsHeaderSurface,
      depositAvatarFill: depositAvatarFill ?? this.depositAvatarFill,
      shadow: shadow ?? this.shadow,
      dropShadow: dropShadow ?? this.dropShadow,
      cardShadow: cardShadow ?? this.cardShadow,
      bookedDayMarker: bookedDayMarker ?? this.bookedDayMarker,
      appBarBackground: appBarBackground ?? this.appBarBackground,
      appBarForeground: appBarForeground ?? this.appBarForeground,
      appBarBorder: appBarBorder ?? this.appBarBorder,
      hijriUnselectedDay: hijriUnselectedDay ?? this.hijriUnselectedDay,
      indigoAccent: indigoAccent ?? this.indigoAccent,
      onError: onError ?? this.onError,
      pieLabel: pieLabel ?? this.pieLabel,
      snackBarBackground: snackBarBackground ?? this.snackBarBackground,
      snackBarForeground: snackBarForeground ?? this.snackBarForeground,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppPalette(
      isDark: t < 0.5 ? isDark : other.isDark,
      background: mix(background, other.background),
      surface: mix(surface, other.surface),
      elevated: mix(elevated, other.elevated),
      recessed: mix(recessed, other.recessed),
      text: mix(text, other.text),
      heading: mix(heading, other.heading),
      secondaryText: mix(secondaryText, other.secondaryText),
      tertiaryText: mix(tertiaryText, other.tertiaryText),
      disabledText: mix(disabledText, other.disabledText),
      primary: mix(primary, other.primary),
      primaryPressed: mix(primaryPressed, other.primaryPressed),
      onPrimary: mix(onPrimary, other.onPrimary),
      selectedSurface: mix(selectedSurface, other.selectedSurface),
      divider: mix(divider, other.divider),
      fieldBorder: mix(fieldBorder, other.fieldBorder),
      borderStrong: mix(borderStrong, other.borderStrong),
      successText: mix(successText, other.successText),
      successSurface: mix(successSurface, other.successSurface),
      warningText: mix(warningText, other.warningText),
      warningSurface: mix(warningSurface, other.warningSurface),
      errorText: mix(errorText, other.errorText),
      errorSurface: mix(errorSurface, other.errorSurface),
      neutralText: mix(neutralText, other.neutralText),
      neutralSurface: mix(neutralSurface, other.neutralSurface),
      netTeal: mix(netTeal, other.netTeal),
      receivedEmerald: mix(receivedEmerald, other.receivedEmerald),
      outstandingOchre: mix(outstandingOchre, other.outstandingOchre),
      outstandingBackground: mix(
        outstandingBackground,
        other.outstandingBackground,
      ),
      outstandingBorder: mix(outstandingBorder, other.outstandingBorder),
      bookingsSlate: mix(bookingsSlate, other.bookingsSlate),
      expensesTerracotta: mix(expensesTerracotta, other.expensesTerracotta),
      warningBannerFill: mix(warningBannerFill, other.warningBannerFill),
      warningBannerBorder: mix(warningBannerBorder, other.warningBannerBorder),
      warningBannerText: mix(warningBannerText, other.warningBannerText),
      warningBannerIcon: mix(warningBannerIcon, other.warningBannerIcon),
      chartReceived: mix(chartReceived, other.chartReceived),
      chartExpenses: mix(chartExpenses, other.chartExpenses),
      chartBookings: mix(chartBookings, other.chartBookings),
      chartNet: mix(chartNet, other.chartNet),
      chartComparisonBReceived: mix(
        chartComparisonBReceived,
        other.chartComparisonBReceived,
      ),
      chartComparisonBExpenses: mix(
        chartComparisonBExpenses,
        other.chartComparisonBExpenses,
      ),
      chartAdvancedBReceived: mix(
        chartAdvancedBReceived,
        other.chartAdvancedBReceived,
      ),
      chartAdvancedBExpenses: mix(
        chartAdvancedBExpenses,
        other.chartAdvancedBExpenses,
      ),
      chartGrid: mix(chartGrid, other.chartGrid),
      chartAxis: mix(chartAxis, other.chartAxis),
      chartTooltip: mix(chartTooltip, other.chartTooltip),
      comparisonAccent: mix(comparisonAccent, other.comparisonAccent),
      categorySalary: mix(categorySalary, other.categorySalary),
      categoryUtilities: mix(categoryUtilities, other.categoryUtilities),
      categoryMaintenance: mix(categoryMaintenance, other.categoryMaintenance),
      categoryOther: mix(categoryOther, other.categoryOther),
      successIcon: mix(successIcon, other.successIcon),
      infoSurface: mix(infoSurface, other.infoSurface),
      infoText: mix(infoText, other.infoText),
      activityBookingSurface: mix(
        activityBookingSurface,
        other.activityBookingSurface,
      ),
      activityExpenseSurface: mix(
        activityExpenseSurface,
        other.activityExpenseSurface,
      ),
      statusCancelledSurface: mix(
        statusCancelledSurface,
        other.statusCancelledSurface,
      ),
      statusPendingSurface: mix(
        statusPendingSurface,
        other.statusPendingSurface,
      ),
      statusConfirmedSurface: mix(
        statusConfirmedSurface,
        other.statusConfirmedSurface,
      ),
      settingsHeaderSurface: mix(
        settingsHeaderSurface,
        other.settingsHeaderSurface,
      ),
      depositAvatarFill: mix(depositAvatarFill, other.depositAvatarFill),
      shadow: mix(shadow, other.shadow),
      dropShadow: mix(dropShadow, other.dropShadow),
      cardShadow: mix(cardShadow, other.cardShadow),
      bookedDayMarker: mix(bookedDayMarker, other.bookedDayMarker),
      appBarBackground: mix(appBarBackground, other.appBarBackground),
      appBarForeground: mix(appBarForeground, other.appBarForeground),
      appBarBorder: mix(appBarBorder, other.appBarBorder),
      hijriUnselectedDay: mix(hijriUnselectedDay, other.hijriUnselectedDay),
      indigoAccent: mix(indigoAccent, other.indigoAccent),
      onError: mix(onError, other.onError),
      pieLabel: mix(pieLabel, other.pieLabel),
      snackBarBackground: mix(snackBarBackground, other.snackBarBackground),
      snackBarForeground: mix(snackBarForeground, other.snackBarForeground),
    );
  }
}

extension AppPaletteContext on BuildContext {
  AppPalette get colors => AppPalette.of(this);
}

/// Forward/disclosure chevron that points left in RTL.
class DisclosureChevron extends StatelessWidget {
  const DisclosureChevron({super.key, this.color, this.size});

  final Color? color;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    return Icon(
      isRtl
          ? Icons.arrow_back_ios_new_rounded
          : Icons.arrow_forward_ios_rounded,
      color: color,
      size: size,
    );
  }
}

abstract final class AppTheme {
  static const fontFamily = 'IBMPlexSansArabic';

  static ThemeData get light => _build(AppPalette.light, Brightness.light);

  static ThemeData get dark => _build(AppPalette.dark, Brightness.dark);

  static ThemeData _build(AppPalette palette, Brightness brightness) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: palette.primary,
          brightness: brightness,
        ).copyWith(
          primary: palette.primary,
          onPrimary: palette.onPrimary,
          primaryContainer: palette.selectedSurface,
          onPrimaryContainer: palette.isDark
              ? palette.primary
              : palette.primaryPressed,
          secondary: palette.primaryPressed,
          onSecondary: palette.onPrimary,
          secondaryContainer: palette.selectedSurface,
          onSecondaryContainer: palette.isDark
              ? palette.primary
              : palette.primaryPressed,
          error: palette.errorText,
          onError: palette.onError,
          errorContainer: palette.errorSurface,
          onErrorContainer: palette.errorText,
          surface: palette.surface,
          onSurface: palette.text,
          onSurfaceVariant: palette.secondaryText,
          outline: palette.fieldBorder,
          outlineVariant: palette.divider,
        );
    final resolvedScheme = palette.isDark
        ? scheme.copyWith(
            surfaceContainerHighest: palette.recessed,
            surfaceContainerHigh: palette.elevated,
            surfaceContainer: palette.surface,
            surfaceContainerLow: palette.surface,
            surfaceContainerLowest: palette.background,
          )
        : scheme;

    final textTheme = _textTheme(palette);
    final radius = BorderRadius.circular(AppRadius.medium);
    final overlay = palette.overlayStyle;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: resolvedScheme,
      scaffoldBackgroundColor: palette.background,
      fontFamily: fontFamily,
      textTheme: textTheme,
      visualDensity: VisualDensity.standard,
      dividerColor: palette.divider,
      extensions: <ThemeExtension<dynamic>>[palette],
      appBarTheme: AppBarTheme(
        backgroundColor: palette.appBarBackground,
        foregroundColor: palette.appBarForeground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        toolbarHeight: 68,
        systemOverlayStyle: overlay,
        titleTextStyle: textTheme.headlineSmall?.copyWith(
          color: palette.appBarForeground,
        ),
        shape: palette.isDark
            ? Border(bottom: BorderSide(color: palette.appBarBorder, width: 1))
            : null,
      ),
      cardTheme: CardThemeData(
        color: palette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: palette.isDark ? 0 : 1,
        shadowColor: palette.cardShadow,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.large),
          side: BorderSide(color: palette.divider),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: palette.divider,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.surface,
        contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
        labelStyle: textTheme.bodyMedium?.copyWith(
          color: palette.secondaryText,
          fontWeight: FontWeight.w500,
        ),
        floatingLabelStyle: textTheme.labelLarge?.copyWith(
          color: palette.isDark ? palette.primary : palette.primaryPressed,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(
          color: palette.secondaryText,
        ),
        helperStyle: textTheme.bodySmall?.copyWith(
          color: palette.secondaryText,
        ),
        errorStyle: textTheme.bodySmall?.copyWith(color: palette.errorText),
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: palette.fieldBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: palette.fieldBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: palette.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: palette.errorText, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: palette.errorText, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: _primaryButtonStyle(radius, palette, textTheme),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: _primaryButtonStyle(
          radius,
          palette,
          textTheme,
        ).copyWith(elevation: const WidgetStatePropertyAll(0)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          padding: const WidgetStatePropertyAll(
            EdgeInsetsDirectional.symmetric(horizontal: 20, vertical: 12),
          ),
          textStyle: WidgetStatePropertyAll(textTheme.labelLarge),
          foregroundColor: WidgetStatePropertyAll(
            palette.isDark ? palette.primary : palette.primaryPressed,
          ),
          side: WidgetStatePropertyAll(
            BorderSide(color: palette.fieldBorder),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: radius),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          padding: const WidgetStatePropertyAll(
            EdgeInsetsDirectional.symmetric(horizontal: 16, vertical: 12),
          ),
          textStyle: WidgetStatePropertyAll(textTheme.labelLarge),
          foregroundColor: WidgetStatePropertyAll(
            palette.isDark ? palette.primary : palette.primaryPressed,
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: radius),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyLarge,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.large),
          side: BorderSide(color: palette.divider),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: palette.neutralSurface,
        selectedColor: palette.selectedSurface,
        disabledColor: palette.neutralSurface,
        labelStyle: textTheme.labelMedium?.copyWith(
          color: palette.neutralText,
        ),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(
          color: palette.isDark ? palette.primary : palette.primaryPressed,
        ),
        side: BorderSide(color: palette.divider),
        shape: RoundedRectangleBorder(borderRadius: radius),
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 10,
          vertical: 6,
        ),
      ),
      dataTableTheme: DataTableThemeData(
        headingTextStyle: textTheme.labelLarge?.copyWith(
          color: palette.heading,
        ),
        dataTextStyle: textTheme.bodyMedium,
        headingRowColor: WidgetStatePropertyAll(palette.neutralSurface),
        dividerThickness: 1,
        horizontalMargin: 16,
        columnSpacing: 24,
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: palette.surface,
        selectedItemColor: palette.isDark
            ? palette.primary
            : palette.primaryPressed,
        unselectedItemColor: palette.secondaryText,
        selectedLabelStyle: textTheme.labelMedium,
        unselectedLabelStyle: textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w500,
        ),
        type: BottomNavigationBarType.fixed,
        elevation: 4,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.surface,
        indicatorColor: palette.selectedSurface,
        surfaceTintColor: Colors.transparent,
        height: 72,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          return textTheme.labelMedium?.copyWith(
            color: states.contains(WidgetState.selected)
                ? (palette.isDark ? palette.primary : palette.primaryPressed)
                : palette.secondaryText,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          return IconThemeData(
            color: states.contains(WidgetState.selected)
                ? (palette.isDark ? palette.primary : palette.primaryPressed)
                : palette.secondaryText,
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.snackBarBackground,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: palette.snackBarForeground,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      iconTheme: IconThemeData(color: palette.secondaryText),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: palette.primary,
      ),
    );
  }

  static ButtonStyle _primaryButtonStyle(
    BorderRadius radius,
    AppPalette palette,
    TextTheme textTheme,
  ) {
    return ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      padding: const WidgetStatePropertyAll(
        EdgeInsetsDirectional.symmetric(horizontal: 20, vertical: 12),
      ),
      textStyle: WidgetStatePropertyAll(textTheme.labelLarge),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: radius),
      ),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return palette.neutralSurface;
        }
        if (states.contains(WidgetState.pressed)) {
          return palette.primaryPressed;
        }
        return palette.primary;
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return palette.secondaryText;
        }
        return palette.onPrimary;
      }),
    );
  }

  static TextTheme _textTheme(AppPalette palette) {
    TextStyle style(
      double size,
      FontWeight weight, {
      Color? color,
      double height = 1.5,
    }) {
      return TextStyle(
        fontFamily: fontFamily,
        fontSize: size,
        fontWeight: weight,
        color: color ?? palette.text,
        height: height,
        letterSpacing: 0,
      );
    }

    return TextTheme(
      displayLarge: style(
        32,
        FontWeight.w700,
        color: palette.heading,
        height: 1.4,
      ),
      displayMedium: style(
        30,
        FontWeight.w700,
        color: palette.heading,
        height: 1.4,
      ),
      displaySmall: style(
        28,
        FontWeight.w700,
        color: palette.heading,
        height: 1.4,
      ),
      headlineLarge: style(
        28,
        FontWeight.w700,
        color: palette.heading,
        height: 1.4,
      ),
      headlineMedium: style(
        26,
        FontWeight.w700,
        color: palette.heading,
        height: 1.4,
      ),
      headlineSmall: style(
        24,
        FontWeight.w700,
        color: palette.heading,
        height: 1.4,
      ),
      titleLarge: style(
        20,
        FontWeight.w600,
        color: palette.heading,
        height: 1.45,
      ),
      titleMedium: style(
        18,
        FontWeight.w600,
        color: palette.heading,
        height: 1.45,
      ),
      titleSmall: style(
        16,
        FontWeight.w600,
        color: palette.heading,
        height: 1.45,
      ),
      bodyLarge: style(16, FontWeight.w400, height: 1.55),
      bodyMedium: style(16, FontWeight.w400, height: 1.55),
      bodySmall: style(
        14,
        FontWeight.w400,
        color: palette.secondaryText,
        height: 1.5,
      ),
      labelLarge: style(15, FontWeight.w600, height: 1.4),
      labelMedium: style(14, FontWeight.w600, height: 1.4),
      labelSmall: style(
        13,
        FontWeight.w500,
        color: palette.secondaryText,
        height: 1.4,
      ),
    );
  }
}

enum _StatusBadgeTone { custom, success, warning, error, neutral }

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.icon,
    required this.foreground,
    required this.background,
  }) : _tone = _StatusBadgeTone.custom;

  final String label;
  final IconData icon;
  final Color? foreground;
  final Color? background;
  final _StatusBadgeTone _tone;

  const StatusBadge.success({super.key, required this.label})
    : icon = Icons.check_circle_outline,
      foreground = null,
      background = null,
      _tone = _StatusBadgeTone.success;

  const StatusBadge.warning({super.key, required this.label})
    : icon = Icons.schedule_outlined,
      foreground = null,
      background = null,
      _tone = _StatusBadgeTone.warning;

  const StatusBadge.error({super.key, required this.label})
    : icon = Icons.error_outline,
      foreground = null,
      background = null,
      _tone = _StatusBadgeTone.error;

  const StatusBadge.neutral({super.key, required this.label})
    : icon = Icons.info_outline,
      foreground = null,
      background = null,
      _tone = _StatusBadgeTone.neutral;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final Color resolvedForeground;
    final Color resolvedBackground;
    switch (_tone) {
      case _StatusBadgeTone.success:
        resolvedForeground = colors.successText;
        resolvedBackground = colors.successSurface;
      case _StatusBadgeTone.warning:
        resolvedForeground = colors.warningText;
        resolvedBackground = colors.warningSurface;
      case _StatusBadgeTone.error:
        resolvedForeground = colors.errorText;
        resolvedBackground = colors.errorSurface;
      case _StatusBadgeTone.neutral:
        resolvedForeground = colors.neutralText;
        resolvedBackground = colors.neutralSurface;
      case _StatusBadgeTone.custom:
        resolvedForeground = foreground!;
        resolvedBackground = background!;
    }

    return Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 10,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: resolvedBackground,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: resolvedForeground.withValues(alpha: 0.28)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: resolvedForeground),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: Theme.of(
                  context,
                ).textTheme.labelMedium?.copyWith(color: resolvedForeground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
