import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:work_time/core/config/app_config.dart';
import 'package:work_time/core/theme/app_colors.dart';
import 'package:work_time/core/utils/cache_helper.dart';
import 'package:work_time/core/utils/extensions/context_extension.dart';
import 'package:work_time/core/utils/secure_storage_helper.dart';
import 'package:work_time/view_models/user_view_model.dart';

import '../../components/functions.dart';
import 'bottom_sheet/addingUser_bottomSheet.dart';

class CustomAddButton extends StatelessWidget {
  const CustomAddButton(this.keyScaffold, {super.key});
  final GlobalKey<ScaffoldState> keyScaffold;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: AppColors.accentGradient,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: AppColors.accent.withValues(alpha: 0.3),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            final provider = Provider.of<UserViewModel>(context, listen: false);
            final bool isExpired = AppConfig.isPlayStore
                ? await SecureStorageHelper.isTrialExpired()
                : ((provider.users.length + provider.usersTrash.length) >= AppConfig.maxTrialWorkers && trial);

            if (isExpired) {
              if (context.mounted) showFlushBar(context);
              return;
            }
            keyScaffold.currentState!
                .showBottomSheet((context) => const AddingUserBottomSheet());
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.person_add_alt_1_rounded, size: 18, color: Colors.white),
                const SizedBox(width: 6),
                Text(
                  context.isArabic ? 'إضافة' : 'Add',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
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
}
