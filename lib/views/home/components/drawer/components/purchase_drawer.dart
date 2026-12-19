import 'package:material_ui/material_ui.dart';
import 'package:work_time/core/config/app_config.dart';
import 'package:work_time/core/theme/app_colors.dart';
import 'package:work_time/core/utils/extensions/context_extension.dart';
import 'package:work_time/core/utils/secure_storage_helper.dart';

import '../../../../components/constant.dart';
import '../../../../purchase/purchase_app.dart';

class PurchaseDrawer extends StatelessWidget {
  const PurchaseDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return FutureBuilder<Map<String, dynamic>>(
      future: _loadTrialStatus(),
      builder: (context, snapshot) {
        final data = snapshot.data ?? {
          'isSubscribed': false,
          'remainingDays': AppConfig.trialDurationDays,
          'isExpired': false,
        };

        final bool isSubscribed = data['isSubscribed'] as bool;
        final int remainingDays = data['remainingDays'] as int;
        final bool isExpired = data['isExpired'] as bool;
        final bool wasSubscribed = data['wasSubscribed'] as bool? ?? false;

        String title = AppConfig.isPlayStore ? context.l10n.upgradeAndSubscription : context.l10n.activateLicenseDrawer;
        String? badgeText;
        Color badgeBg = AppColors.lightAmber;
        Color badgeFg = AppColors.primaryAmber;

        if (AppConfig.isPlayStore) {
          if (isSubscribed) {
            title = context.l10n.unlimitedVersion;
            badgeText = context.l10n.activeSubscriptionBadge;
            badgeBg = AppColors.successBgLight;
            badgeFg = AppColors.successText;
          } else if (isExpired) {
            title = wasSubscribed ? context.l10n.renewSubscriptionDrawer : context.l10n.upgradeAccountDrawer;
            badgeText = wasSubscribed ? context.l10n.subscriptionEndedBadge : context.l10n.trialEndedBadge;
            badgeBg = AppColors.dangerBgLight;
            badgeFg = AppColors.dangerText;
          } else {
            title = context.l10n.upgradeAndSubscription;
            badgeText = '${context.l10n.remainingDays} $remainingDays ${context.l10n.dayUnit}';
            badgeBg = AppColors.lightAmber;
            badgeFg = AppColors.primaryAmber;
          }
        }

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2.0, horizontal: 12),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                push(screen: const PurchaseApp(), context: context);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.darkSurface : AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.workspace_premium_rounded,
                        size: 20,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                              fontFamily: 'Cairo',
                            ),
                          ),
                          if (badgeText != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isDark ? badgeBg.withValues(alpha: 0.2) : badgeBg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: badgeFg.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Text(
                                badgeText,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: badgeFg,
                                  fontFamily: 'Cairo',
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                        ],
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_ios,
                      size: 20,
                      color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<Map<String, dynamic>> _loadTrialStatus() async {
    final bool isSubscribed = await SecureStorageHelper.isUserExist();
    final int remainingDays = await SecureStorageHelper.getRemainingTrialDays();
    final bool isExpired = await SecureStorageHelper.isTrialExpired();
    final bool wasSubscribed = await SecureStorageHelper.wasSubscribedBefore();
    return {
      'isSubscribed': isSubscribed,
      'remainingDays': remainingDays,
      'isExpired': isExpired,
      'wasSubscribed': wasSubscribed,
    };
  }
}
