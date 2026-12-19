import 'package:material_ui/material_ui.dart';
import 'package:work_time/core/config/app_config.dart';
import 'package:work_time/core/utils/cache_helper.dart';
import 'package:work_time/core/utils/extensions/context_extension.dart';
import 'package:work_time/core/utils/secure_storage_helper.dart';
import 'package:work_time/views/start_view.dart';

import 'components/constant.dart';
import 'login_view.dart';

class SplashView extends StatefulWidget {
  const SplashView({super.key});

  @override
  State<SplashView> createState() => _SplashViewState();
}

class _SplashViewState extends State<SplashView> {
  bool _precached = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _navigateAfterSplash();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_precached) {
      _precached = true;
      precacheImage(
        const AssetImage('assets/images/logo.png'),
        context,
        onError: (exception, stackTrace) {
          debugPrint('Splash logo precache error: $exception');
        },
      );
    }
  }

  Future<void> _navigateAfterSplash() async {
    await Future.delayed(const Duration(milliseconds: 2200));
    if (!mounted) return;

    final bool userExists = await _isExistUser();
    if (!mounted) return;

    // ─── Play Store Mode ─────────────────────────────────────────────────────
    if (AppConfig.isPlayStore) {
      if (!userExists) {
        // First launch on Play Store starts in Trial mode automatically
        await SecureStorageHelper.setTrial(true);
      }
      pushReplacement(context: context, screen: const LoginView());
      return;
    }

    // ─── Standalone APK Mode (Freelance/Direct) ──────────────────────────────
    final bool isTrialActive = await SecureStorageHelper.isTrial() || trial;
    if (userExists || isTrialActive) {
      pushReplacement(context: context, screen: const LoginView());
    } else {
      pushReplacement(context: context, screen: const StartView());
    }
  }

  Future<bool> _isExistUser() async {
    final bool isExist = await SecureStorageHelper.isUserExist();
    return isExist;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A), // Deep Slate — brand dark
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Logo with dark background fills nicely on dark splash
            Image.asset(
              'assets/images/logo.png',
              width: 160,
              height: 160,
              cacheWidth: 480,
              cacheHeight: 480,
              errorBuilder: (context, error, stackTrace) => Container(
                width: 160,
                height: 160,
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(32),
                ),
                child: const Icon(
                  Icons.engineering_rounded,
                  size: 72,
                  color: Color(0xFFEA580C),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              context.l10n.appTitle,
              style: const TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Colors.white,
                fontFamily: 'Cairo',
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              context.l10n.appSlogan,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFFEA580C),
                fontFamily: 'Cairo',
                letterSpacing: 0.5,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
