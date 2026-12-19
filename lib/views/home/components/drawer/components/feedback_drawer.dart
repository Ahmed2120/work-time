import 'package:material_ui/material_ui.dart';
import 'package:iconly_plus/iconly_plus.dart';
import 'package:work_time/core/theme/app_colors.dart';
import 'package:work_time/views/components/constant.dart';
import 'package:work_time/views/feedback/feedback_view.dart';
import '../../../../../core/utils/extensions/context_extension.dart';

/// عنصر القائمة الجانبية للتنقل لشاشة المقترحات والآراء
class FeedbackDrawer extends StatelessWidget {
  const FeedbackDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.0, horizontal: 12),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            Navigator.pop(context); // إغلاق القائمة الجانبية أولاً
            push(screen: const FeedbackView(), context: context);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.darkSurface : const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    IconlyLight.chat,
                    size: 20,
                    color: Color(0xFF3B82F6), // Friendly Blue
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    context.l10n.feedback,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                      fontFamily: 'Cairo',
                    ),
                  ),
                ),
                Transform.flip(
                  flipX: context.isArabic,
                  child: Icon(
                    Icons.arrow_back_ios_new_outlined,
                    size: 20,
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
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
