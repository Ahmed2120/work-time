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
            bottomNavigationBar: SafeArea(
              top: false,
              child: Container(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: borderColor, width: 1),
                  ),
                ),
                child: Material(
                  color: Theme.of(localizedContext).scaffoldBackgroundColor,
                  child: Row(
                    children: [
                      _buildBottomNavigationItem(
                        index: 0,
                        icon: IconlyLight.home,
                        selectedIcon: IconlyBold.home,
                        label: localizedContext.l10n.home,
                        isDark: isDark,
                      ),
                      _buildBottomNavigationItem(
                        index: 1,
                        icon: IconlyLight.document,
                        selectedIcon: IconlyBold.document,
                        label: localizedContext.l10n.notes,
                        isDark: isDark,
                      ),
                      _buildBottomNavigationItem(
                        index: 2,
                        icon: IconlyLight.delete,
                        selectedIcon: IconlyBold.delete,
                        label: localizedContext.l10n.outOfWork,
                        isDark: isDark,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildBottomNavigationItem({
    required int index,
    required IconData icon,
    required IconData selectedIcon,
    required String label,
    required bool isDark,
  }) {
    final isSelected = _selectedIndex == index;

    return Expanded(
      child: Semantics(
        button: true,
        selected: isSelected,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _selectedPage(index),
          child: SizedBox(
            height: 64,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildNavItem(
                  icon: isSelected ? selectedIcon : icon,
                  isSelected: isSelected,
                  isDark: isDark,
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isSelected
                        ? AppColors.primary
                        : (isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight),
                    fontSize: 11,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    fontFamily: 'Cairo',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
