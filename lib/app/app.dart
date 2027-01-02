import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:dynamic_color/dynamic_color.dart';

import '../theme/app_tokens.dart';
import '../viewmodels/theme_viewmodel.dart';
import '../viewmodels/auth_viewmodel.dart';
import '../viewmodels/transaction_viewmodel.dart';
import '../viewmodels/category_viewmodel.dart';
import '../viewmodels/notification_viewmodel.dart';
import '../viewmodels/split_viewmodel.dart';
import '../viewmodels/update_viewmodel.dart';
import '../views/auth/auth_gate.dart';

/// Root application widget with providers and theme configuration.
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthViewModel()),
        ChangeNotifierProvider(create: (_) => TransactionViewModel()),
        ChangeNotifierProvider(create: (_) => CategoryViewModel()),
        ChangeNotifierProvider(create: (_) => ThemeViewModel()),
        ChangeNotifierProvider(create: (_) => SplitViewModel()),
        ChangeNotifierProvider(create: (_) => NotificationViewModel()),
        ChangeNotifierProvider(create: (_) => UpdateViewModel()),
      ],
      child: Selector<ThemeViewModel, ({ThemeMode mode, bool useDynamic})>(
        selector: (_, vm) =>
            (mode: vm.themeMode, useDynamic: vm.useDynamicColor),
        builder: (context, themeConfig, _) {
          return DynamicColorBuilder(
            builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
              ColorScheme lightColorScheme;
              ColorScheme darkColorScheme;

              if (themeConfig.useDynamic &&
                  lightDynamic != null &&
                  darkDynamic != null) {
                lightColorScheme = lightDynamic.harmonized();
                darkColorScheme = darkDynamic.harmonized().copyWith(
                  surface: const Color(0xFF0A0A0A),
                );
              } else {
                lightColorScheme = ColorScheme.fromSeed(
                  seedColor: const Color(0xFF4F46E5),
                );
                darkColorScheme = ColorScheme.fromSeed(
                  seedColor: const Color(0xFF818CF8),
                  brightness: Brightness.dark,
                  surface: const Color(0xFF0A0A0A),
                );
              }

              final lightTheme = ThemeData(
                fontFamily: 'Roboto',
                colorScheme: lightColorScheme,
                typography: Typography.material2025(
                  colorScheme: lightColorScheme,
                ),
                useMaterial3: true,
                extensions: const [AppSemanticColors.light],
                filledButtonTheme: const FilledButtonThemeData(
                  variant: StyleVariant.material3Expressive,
                ),
                outlinedButtonTheme: const OutlinedButtonThemeData(
                  variant: StyleVariant.material3Expressive,
                ),
                textButtonTheme: const TextButtonThemeData(
                  variant: StyleVariant.material3Expressive,
                ),
                elevatedButtonTheme: const ElevatedButtonThemeData(
                  variant: StyleVariant.material3Expressive,
                ),
                iconButtonTheme: const IconButtonThemeData(
                  variant: StyleVariant.material3Expressive,
                ),
                floatingActionButtonTheme: const FloatingActionButtonThemeData(
                  variant: StyleVariant.material3Expressive,
                ),
                loadingIndicatorTheme: LoadingIndicatorThemeData(
                  color: lightColorScheme.onPrimaryContainer,
                  containerColor: lightColorScheme.primaryContainer,
                ),
                progressIndicatorTheme: ProgressIndicatorThemeData(
                  borderRadius: AppRadii.pillBorder,
                  linearTrackColor: lightColorScheme.outline.withValues(
                    alpha: 0.12,
                  ),
                  stopIndicatorRadius: 0,
                  trackGap: 4,
                  // Opt into the modern M3 rounded progress indicator.
                  // ignore: deprecated_member_use
                  year2023: false,
                ),
                inputDecorationTheme: InputDecorationThemeData(
                  filled: true,
                  fillColor: lightColorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.4),
                  border: const OutlineInputBorder(
                    borderRadius: AppRadii.mdBorder,
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: const OutlineInputBorder(
                    borderRadius: AppRadii.mdBorder,
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: AppRadii.mdBorder,
                    borderSide: BorderSide(
                      color: lightColorScheme.primary.withValues(alpha: 0.55),
                      width: 1.6,
                    ),
                  ),
                ),
                appBarTheme: const AppBarTheme(
                  centerTitle: true,
                  elevation: 0,
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  systemOverlayStyle: SystemUiOverlayStyle(
                    statusBarColor: Colors.transparent,
                    statusBarIconBrightness: Brightness.dark,
                    statusBarBrightness: Brightness.light,
                  ),
                ),
                cardTheme: CardThemeData(
                  color: lightColorScheme.surface,
                  elevation: 0,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadii.lgBorder,
                    side: BorderSide(
                      color: lightColorScheme.outline.withValues(alpha: 0.1),
                    ),
                  ),
                ),
                bottomSheetTheme: BottomSheetThemeData(
                  backgroundColor: lightColorScheme.surface,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(AppRadii.hero),
                    ),
                  ),
                ),
                dialogTheme: DialogThemeData(
                  backgroundColor: lightColorScheme.surface,
                  insetPadding: AppDialogTokens.insetPadding,
                  actionsPadding: AppDialogTokens.actionsPadding,
                  constraints: AppDialogTokens.constraints,
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppRadii.heroBorder,
                  ),
                ),
                snackBarTheme: const SnackBarThemeData(
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadii.mdBorder,
                  ),
                ),
              );

              final darkTheme = ThemeData(
                fontFamily: 'Roboto',
                brightness: Brightness.dark,
                scaffoldBackgroundColor: Colors.black,
                colorScheme: darkColorScheme,
                typography: Typography.material2025(
                  colorScheme: darkColorScheme,
                ),
                extensions: const [AppSemanticColors.dark],
                filledButtonTheme: const FilledButtonThemeData(
                  variant: StyleVariant.material3Expressive,
                ),
                outlinedButtonTheme: const OutlinedButtonThemeData(
                  variant: StyleVariant.material3Expressive,
                ),
                textButtonTheme: const TextButtonThemeData(
                  variant: StyleVariant.material3Expressive,
                ),
                elevatedButtonTheme: const ElevatedButtonThemeData(
                  variant: StyleVariant.material3Expressive,
                ),
                iconButtonTheme: const IconButtonThemeData(
                  variant: StyleVariant.material3Expressive,
                ),
                floatingActionButtonTheme: const FloatingActionButtonThemeData(
                  variant: StyleVariant.material3Expressive,
                ),
                loadingIndicatorTheme: LoadingIndicatorThemeData(
                  color: darkColorScheme.onPrimaryContainer,
                  containerColor: darkColorScheme.primaryContainer,
                ),
                progressIndicatorTheme: ProgressIndicatorThemeData(
                  borderRadius: AppRadii.pillBorder,
                  linearTrackColor: Colors.white.withValues(alpha: 0.10),
                  stopIndicatorRadius: 0,
                  trackGap: 4,
                  // Opt into the modern M3 rounded progress indicator.
                  // ignore: deprecated_member_use
                  year2023: false,
                ),
                inputDecorationTheme: InputDecorationThemeData(
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.05),
                  border: const OutlineInputBorder(
                    borderRadius: AppRadii.mdBorder,
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: const OutlineInputBorder(
                    borderRadius: AppRadii.mdBorder,
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: AppRadii.mdBorder,
                    borderSide: BorderSide(
                      color: darkColorScheme.primary.withValues(alpha: 0.55),
                      width: 1.6,
                    ),
                  ),
                ),
                appBarTheme: const AppBarTheme(
                  centerTitle: true,
                  elevation: 0,
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  systemOverlayStyle: SystemUiOverlayStyle(
                    statusBarColor: Colors.transparent,
                    statusBarIconBrightness: Brightness.light,
                    statusBarBrightness: Brightness.dark,
                  ),
                ),
                cardTheme: CardThemeData(
                  color: const Color(0xFF0A0A0A),
                  elevation: 0,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadii.lgBorder,
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.06),
                    ),
                  ),
                ),
                bottomSheetTheme: const BottomSheetThemeData(
                  backgroundColor: Color(0xFF0A0A0A),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(AppRadii.hero),
                    ),
                  ),
                ),
                dialogTheme: DialogThemeData(
                  backgroundColor: const Color(0xFF121216),
                  insetPadding: AppDialogTokens.insetPadding,
                  actionsPadding: AppDialogTokens.actionsPadding,
                  constraints: AppDialogTokens.constraints,
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadii.heroBorder,
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                snackBarTheme: const SnackBarThemeData(
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadii.mdBorder,
                  ),
                ),
                useMaterial3: true,
              );

              return MaterialApp(
                title: 'Expense Tracker',
                debugShowCheckedModeBanner: false,
                builder: (context, child) => GestureDetector(
                  onTap: () {
                    FocusManager.instance.primaryFocus?.unfocus();
                  },
                  child: child,
                ),
                themeMode: themeConfig.mode,
                theme: lightTheme,
                darkTheme: darkTheme,
                home: const AuthGate(),
              );
            },
          );
        },
      ),
    );
  }
}
