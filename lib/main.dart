import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:work_time/core/services/background_backup_service.dart';
import 'package:work_time/core/services/daily_reminder_service.dart';
import 'package:work_time/core/services/push_notification_service.dart';
import 'package:work_time/core/services/rate_service.dart';
import 'package:work_time/core/services/service_locator.dart';
import 'package:work_time/core/services/telemetry_service.dart';
import 'package:work_time/view_models/penalty_view_model.dart';
import 'package:work_time/view_models/reports_view_model.dart';
import 'package:work_time/view_models/user_view_model.dart';
import 'package:work_time/view_models/attendance_view_model.dart';
import 'package:work_time/view_models/note_view_model.dart';
import 'package:work_time/view_models/backup_view_model.dart';
import 'package:work_time/view_models/purchase_view_model.dart';
import 'package:work_time/view_models/project_view_model.dart';
import 'package:work_time/view_models/work_place_view_model.dart';
import 'package:work_time/view_models/whats_new_view_model.dart';
import 'package:work_time/view_models/theme_view_model.dart';
import 'package:work_time/view_models/currency_view_model.dart';
import 'package:work_time/view_models/locale_view_model.dart';
import 'package:work_time/views/splash_view.dart';

import 'package:work_time/core/theme/theme.dart';
import 'package:work_time/core/utils/cache_helper.dart';
import 'package:work_time/core/utils/secure_storage_helper.dart';
import 'firebase_options.dart';
import 'l10n/app_localizations.dart';

const List<LocalizationsDelegate<dynamic>> _appLocalizationDelegates = [
  AppLocalizations.delegate,
  ...GlobalMaterialLocalizations.delegates,
];

final Set<String> _reportedLocalizationDiagnostics = <String>{};
final Set<String> _reportedMaterialDelegateProbes = <String>{};

void _probeMaterialLocalizationDelegate(Locale locale) {
  final localeTag = locale.toLanguageTag();
  if (!_reportedMaterialDelegateProbes.add(localeTag)) return;

  unawaited(() async {
    final crashlytics = FirebaseCrashlytics.instance;
    final isSupported = GlobalMaterialLocalizations.delegate.isSupported(locale);
    await crashlytics.setCustomKey(
      'loc_material_delegate_supported',
      isSupported,
    );
    try {
      final result = await GlobalMaterialLocalizations.delegate.load(locale);
      await crashlytics.setCustomKey(
        'loc_material_delegate_load',
        'ok:${result.runtimeType}',
      );
      await crashlytics.setCustomKey(
        'loc_material_delegate_type_matches',
        result is MaterialLocalizations,
      );
      await crashlytics.log(
        'Material localization delegate probe: locale=$localeTag, '
        'supported=$isSupported, loaded=${result.runtimeType}, '
        'matchesMaterialUiType=${result is MaterialLocalizations}',
      );
    } catch (error, stackTrace) {
      await crashlytics.setCustomKey(
        'loc_material_delegate_load',
        'error:${error.runtimeType}',
      );
      await crashlytics.recordError(
        error,
        stackTrace,
        reason: 'Material localization delegate probe failed for $localeTag',
        fatal: false,
      );
    }
  }());
}

void _recordLocalizationDiagnostics({
  required String scope,
  required BuildContext context,
  required Locale requestedLocale,
  required bool fallbackApplied,
}) {
  final inheritedLocale =
      Localizations.maybeLocaleOf(context)?.toLanguageTag() ?? 'none';
  final hasMaterialLocalizations =
      Localizations.of<MaterialLocalizations>(context, MaterialLocalizations) !=
          null;
  final hasAppLocalizations = AppLocalizations.of(context) != null;
  final signature =
      '$scope|${requestedLocale.toLanguageTag()}|$inheritedLocale|'
      '$hasMaterialLocalizations|$hasAppLocalizations|$fallbackApplied';
  if (!_reportedLocalizationDiagnostics.add(signature)) return;

  if (scope == 'builder' && fallbackApplied) {
    _probeMaterialLocalizationDelegate(requestedLocale);
  }

  unawaited(() async {
    try {
      final crashlytics = FirebaseCrashlytics.instance;
      await Future.wait<void>([
        crashlytics.setCustomKey('loc_${scope}_requested', requestedLocale.toLanguageTag()),
        crashlytics.setCustomKey('loc_${scope}_inherited', inheritedLocale),
        crashlytics.setCustomKey('loc_${scope}_has_material', hasMaterialLocalizations),
        crashlytics.setCustomKey('loc_${scope}_has_app', hasAppLocalizations),
        crashlytics.setCustomKey('loc_${scope}_fallback_applied', fallbackApplied),
      ]);
      await crashlytics.log(
        'Localization $scope: requested=${requestedLocale.toLanguageTag()}, '
        'inherited=$inheritedLocale, material=$hasMaterialLocalizations, '
        'app=$hasAppLocalizations, fallback=$fallbackApplied',
      );
    } catch (error) {
      debugPrint('Crashlytics localization diagnostics error ($scope): $error');
    }
  }());
}

class _LocalizationDiagnosticsProbe extends StatefulWidget {
  const _LocalizationDiagnosticsProbe({
    required this.requestedLocale,
    required this.fallbackApplied,
    required this.child,
  });

  final Locale requestedLocale;
  final bool fallbackApplied;
  final Widget child;

  @override
  State<_LocalizationDiagnosticsProbe> createState() =>
      _LocalizationDiagnosticsProbeState();
}

class _LocalizationDiagnosticsProbeState
    extends State<_LocalizationDiagnosticsProbe> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _recordLocalizationDiagnostics(
      scope: 'content',
      context: context,
      requestedLocale: widget.requestedLocale,
      fallbackApplied: widget.fallbackApplied,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Replace release-mode grey ErrorWidget with a user-friendly diagnostic screen
  ErrorWidget.builder = (FlutterErrorDetails details) {
    final stackLines = details.stack
            ?.toString()
            .split('\n')
            .where((line) => line.trim().isNotEmpty)
            .take(15)
            .join('\n') ??
        '';
    final errorDetailsText = stackLines.isNotEmpty
        ? '${details.exceptionAsString()}\n\n$stackLines'
        : details.exceptionAsString();

    return Material(
      color: const Color(0xFF0F172A),
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Color(0xFFEA580C),
                  size: 56,
                ),
                const SizedBox(height: 16),
                const Text(
                  'حدث خطأ غير متوقع أثناء عرض الشاشة\nبياناتك محفوظة بأمان ولن تتأثر',
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Cairo',
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  constraints: const BoxConstraints(maxHeight: 220),
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      errorDetailsText,
                      textAlign: TextAlign.left,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        color: Color(0xFF94A3B8),
                        fontSize: 11,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  };

  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  } catch (e) {
    debugPrint("Firebase init error: $e");
  }

  try {
    await CacheHelper.init();
    await SecureStorageHelper.init();
    RateService.trackAppLaunch();
  } on Object catch (e, stack) {
    debugPrint("Storage init error: $e");
    await _recordNonFatalStartupError(e, stack, 'Storage initialization');
  }

  try {
    await DailyReminderService.init();
    await BackgroundBackupService.init();
  } on Object catch (e, stack) {
    debugPrint("DailyReminderService init error: $e");
    await _recordNonFatalStartupError(e, stack, 'Daily reminder initialization');
  }

  // Initialize dependencies with GetIt
  try {
    await setupServiceLocator();
  } on Object catch (e, stack) {
    debugPrint("setupServiceLocator error: $e");
    await _recordNonFatalStartupError(e, stack, 'Service locator initialization');
  }

  // Silent 24h telemetry ping & FCM token registration (unawaited, runs in background)
  PushNotificationService.init();
  TelemetryService.syncTelemetrySilently();

  runApp(const MyApp());
}

Future<void> _recordNonFatalStartupError(
  Object error,
  StackTrace stack,
  String reason,
) async {
  if (Firebase.apps.isEmpty) return;
  try {
    await FirebaseCrashlytics.instance.recordError(
      error,
      stack,
      reason: reason,
      fatal: false,
    );
  } catch (reportingError) {
    debugPrint('Crashlytics reporting error: $reportingError');
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (context) => sl<ThemeViewModel>(),
        ),
        ChangeNotifierProvider(
          create: (context) => sl<UserViewModel>()..getUsers(),
        ),
        ChangeNotifierProvider(
          create: (context) => sl<AttendanceViewModel>(),
        ),
        ChangeNotifierProvider(
          create: (context) => sl<NoteViewModel>()..getNotes(),
        ),
        ChangeNotifierProvider(
          create: (context) => sl<BackupViewModel>()..initGoogleAuth(),
        ),
        ChangeNotifierProvider(
          create: (context) => sl<ReportsViewModel>(),
        ),
        ChangeNotifierProvider(
          create: (context) => sl<PenaltyViewModel>(),
        ),
        ChangeNotifierProvider(
          create: (context) => sl<PurchaseViewModel>(),
        ),
        ChangeNotifierProvider(
          create: (context) => sl<ProjectViewModel>()..loadProjects(),
        ),
        ChangeNotifierProvider(
          create: (context) => sl<WorkPlaceViewModel>()..loadWorkPlaces(),
        ),
        ChangeNotifierProvider(
          create: (context) => sl<WhatsNewViewModel>()..loadWhatsNew(),
        ),
        ChangeNotifierProvider(
          create: (context) => sl<LocaleViewModel>(),
        ),
        ChangeNotifierProvider(
          create: (context) => sl<CurrencyViewModel>()..initCurrency(),
        ),
      ],
      child: Consumer2<ThemeViewModel, LocaleViewModel>(
        builder: (context, themeViewModel, localeViewModel, child) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: localeViewModel.locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: _appLocalizationDelegates,
            title: localeViewModel.isArabic ? 'عُمَّالي' : 'Work Time',
            theme: lightThemeData,
            darkTheme: darkThemeData,
            themeMode: themeViewModel.themeMode,
            builder: (context, child) {
              final requestedLocale = localeViewModel.locale;
              final hasMaterialLocalizations =
                  Localizations.of<MaterialLocalizations>(
                        context,
                        MaterialLocalizations,
                      ) !=
                      null;
              final hasAppLocalizations = AppLocalizations.of(context) != null;
              final fallbackApplied =
                  !hasMaterialLocalizations || !hasAppLocalizations;
              _recordLocalizationDiagnostics(
                scope: 'builder',
                context: context,
                requestedLocale: requestedLocale,
                fallbackApplied: fallbackApplied,
              );
              final app = child ?? const SizedBox.shrink();
              final probe = _LocalizationDiagnosticsProbe(
                requestedLocale: requestedLocale,
                fallbackApplied: fallbackApplied,
                child: app,
              );

              if (!fallbackApplied) {
                return probe;
              }

              // MaterialApp's builder context can sit above the localized
              // Navigator. If resources are missing there, provide the same
              // complete generated delegate set around the app subtree.
              return Localizations(
                locale: requestedLocale,
                delegates: _appLocalizationDelegates,
                child: probe,
              );
            },
            home: const SplashView(),
          );
        },
      ),
    );
  }
}
