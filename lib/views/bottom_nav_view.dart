import 'dart:async';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/material.dart';
import 'package:iconly_plus/iconly_plus.dart';
import 'package:provider/provider.dart';
import 'package:work_time/core/theme/app_colors.dart';
import 'package:work_time/core/utils/extensions/context_extension.dart';
import 'package:work_time/l10n/app_localizations.dart';
import 'package:work_time/view_models/locale_view_model.dart';

import 'home/home_view.dart';
import 'note/note_view.dart';
import 'users/trash/trash_view.dart';

class BottomNavView extends StatefulWidget {
  const BottomNavView({super.key});

  @override
  State<BottomNavView> createState() => _BottomNavViewState();
}

class _BottomNavViewState extends State<BottomNavView> {
  int _selectedIndex = 0;
  String? _lastLocalizationDiagnostic;
  final List _pages = [
    HomeView(),
    NoteView(),
    const TrashView(),
  ];

  void _selectedPage(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _recordLocalizationDiagnostics();
  }

  void _recordLocalizationDiagnostics() {
    final localeViewModel = Provider.of<LocaleViewModel>(context, listen: false);
    final inheritedLocale = Localizations.maybeLocaleOf(context)?.toLanguageTag() ?? 'none';
    final requestedLocale = localeViewModel.locale.toLanguageTag();
    final hasMaterialLocalizations =
        Localizations.of<MaterialLocalizations>(context, MaterialLocalizations) != null;
    final hasAppLocalizations = AppLocalizations.of(context) != null;
    final signature =
        '$requestedLocale|$inheritedLocale|$hasMaterialLocalizations|$hasAppLocalizations';
    if (_lastLocalizationDiagnostic == signature) return;
    _lastLocalizationDiagnostic = signature;

    unawaited(_sendLocalizationDiagnostics(
      requestedLocale: requestedLocale,
      inheritedLocale: inheritedLocale,
      hasMaterialLocalizations: hasMaterialLocalizations,
      hasAppLocalizations: hasAppLocalizations,
    ));
  }

  Future<void> _sendLocalizationDiagnostics({
    required String requestedLocale,
    required String inheritedLocale,
    required bool hasMaterialLocalizations,
    required bool hasAppLocalizations,
  }) async {
    try {
      final crashlytics = FirebaseCrashlytics.instance;
      await Future.wait<void>([
        crashlytics.setCustomKey('bottom_nav_requested_locale', requestedLocale),
        crashlytics.setCustomKey('bottom_nav_inherited_locale', inheritedLocale),
        crashlytics.setCustomKey(
          'bottom_nav_has_material_localizations',
          hasMaterialLocalizations,
        ),
        crashlytics.setCustomKey(
          'bottom_nav_has_app_localizations',
          hasAppLocalizations,
        ),
      ]);
      await crashlytics.log(
        'BottomNav localization scope: requested=$requestedLocale, '
        'inherited=$inheritedLocale, material=$hasMaterialLocalizations, '
        'app=$hasAppLocalizations',
      );
    } catch (error) {
      debugPrint('Crashlytics localization diagnostics error: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LocaleViewModel>().locale;

    // Keep the full generated localization set directly above this route's
    // Material widgets and pages.
    return Localizations(
      locale: locale,
      delegates: AppLocalizations.localizationsDelegates,
      child: Builder(
        builder: (localizedContext) {
          final isDark = Theme.of(localizedContext).brightness == Brightness.dark;
          final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;

          return Scaffold(
            body: _pages[_selectedIndex],
            bottomNavigationBar: Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: borderColor, width: 1),
                ),
              ),
              child: BottomNavigationBar(
                onTap: _selectedPage,
                currentIndex: _selectedIndex,
                items: bottomNavigationBarItems(localizedContext, isDark),
              ),
            ),
          );
        },
      ),
    );
  }

  List<BottomNavigationBarItem> bottomNavigationBarItems(BuildContext context, bool isDark) {
    return [
      BottomNavigationBarItem(
        icon: _buildNavItem(
          icon: _selectedIndex == 0 ? IconlyBold.home : IconlyLight.home,
          isSelected: _selectedIndex == 0,
          isDark: isDark,
        ),
        label: context.l10n.home,
      ),
      BottomNavigationBarItem(
        icon: _buildNavItem(
          icon: _selectedIndex == 1 ? IconlyBold.document : IconlyLight.document,
          isSelected: _selectedIndex == 1,
          isDark: isDark,
        ),
        label: context.l10n.notes,
      ),
      BottomNavigationBarItem(
        icon: _buildNavItem(
          icon: _selectedIndex == 2 ? IconlyBold.delete : IconlyLight.delete,
          isSelected: _selectedIndex == 2,
          isDark: isDark,
        ),
        label: context.l10n.outOfWork,
      ),
    ];
  }

  Widget _buildNavItem({
    required IconData icon,
    required bool isSelected,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: isSelected
            ? (isDark ? AppColors.primary.withValues(alpha: 0.3) : AppColors.primaryLight)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Icon(
        icon,
        color: isSelected
            ? AppColors.primary
            : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
      ),
    );
  }
}
