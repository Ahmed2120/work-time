import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:work_time/core/theme/app_colors.dart';
import 'package:work_time/core/utils/extensions/context_extension.dart';
import 'package:work_time/data/models/attendance.dart';
import 'package:work_time/view_models/attendance_view_model.dart';
import 'package:work_time/view_models/user_view_model.dart';
import 'package:work_time/views/EmptyScreen/empty_screen.dart';
import 'package:work_time/views/components/app_card.dart';
import 'package:work_time/views/components/constant.dart';

import '../../../data/models/user.dart';
import '../../users/user_detail.dart';
import 'custom_status.dart';

class UsersStatusListview extends StatelessWidget {
  final bool shrinkWrap;
  final ScrollPhysics? physics;

  const UsersStatusListview({
    super.key,
    this.shrinkWrap = false,
    this.physics,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final attendProvider = Provider.of<AttendanceViewModel>(context);

    return Consumer<UserViewModel>(
      builder: (ctx, userViewModel, _) {
        // ─── 1. Search Mode (Searches ALL users regardless of active filters) ──
        if (userViewModel.isSearching) {
          final searchList = userViewModel.searchResults;

          if (searchList.isEmpty) {
            return SingleChildScrollView(
              child: EmptyScreen(
                title: '${context.l10n.noWorkersFound} "${userViewModel.searchQuery}"',
              ),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Text(
                  '${context.l10n.searchResults} (${searchList.length} ${context.l10n.workerUnit})',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppColors.indigoAccent : AppColors.primary,
                    fontFamily: 'Cairo',
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  physics: const BouncingScrollPhysics(),
                  itemCount: searchList.length,
                  padding: const EdgeInsets.only(bottom: 20),
                  itemBuilder: (context, index) {
                    return _buildUserCard(
                      context: context,
                      user: searchList[index],
                      userViewModel: userViewModel,
                      attendProvider: attendProvider,
                      isDark: isDark,
                    );
                  },
                ),
              ),
            ],
          );
        }

        // ─── 2. Regular Filter Mode ──────────────────────────────────────────
        final List<User> allUsers = userViewModel.users;
        final String statusFilter = userViewModel.statusFilter;

        if (allUsers.isEmpty) {
          final emptyWidget = EmptyScreen(title: context.l10n.addWorkerToTrack);
          return shrinkWrap ? emptyWidget : SingleChildScrollView(child: emptyWidget);
        }

        return FutureBuilder<List<User>>(
          future: _getFilteredUsers(allUsers, attendProvider, statusFilter),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
              return const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              );
            }

            final filteredList = snapshot.data ?? allUsers;

            if (filteredList.isEmpty) {
              String displayStatus = statusFilter;
              if (statusFilter == 'حاضر') {
                displayStatus = context.l10n.present;
              } else if (statusFilter == 'غائب') {
                displayStatus = context.l10n.absent;
              } else if (statusFilter == 'لم يسجل') {
                displayStatus = context.l10n.notRecorded;
              }

              final emptyWidget = EmptyScreen(
                title: '${context.l10n.noWorkersWithStatus} "$displayStatus" ${context.l10n.currently}',
              );
              return shrinkWrap ? emptyWidget : SingleChildScrollView(child: emptyWidget);
            }

            return ListView.builder(
              shrinkWrap: shrinkWrap,
              physics: physics ?? const BouncingScrollPhysics(),
              itemCount: filteredList.length,
              padding: EdgeInsets.only(bottom: shrinkWrap ? 16 : kBottomNavigationBarHeight),
              itemBuilder: (context, index) {
                return _buildUserCard(
                  context: context,
                  user: filteredList[index],
                  userViewModel: userViewModel,
                  attendProvider: attendProvider,
                  isDark: isDark,
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildUserCard({
    required BuildContext context,
    required User user,
    required UserViewModel userViewModel,
    required AttendanceViewModel attendProvider,
    required bool isDark,
  }) {
    final trimmedName = user.name.trim();
    final String firstLetter =
        trimmedName.isNotEmpty ? trimmedName[0].toUpperCase() : '?';

    return AppCard(
      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 16),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
      onTap: () async {
        final userId = user.id;
        if (userId == null) return;
        userViewModel.setUser(user);
        attendProvider.getWeeks(userId);
        attendProvider.getAttendanceUserToDay(userId: userId);
        attendProvider.getAttendanceUser(userId);
        push(screen: UserDetail(), context: context);
      },
      child: Row(
        children: [
          // Circular Avatar Initial
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark
                  ? AppColors.primary.withValues(alpha: 0.3)
                  : AppColors.primaryLight,
            ),
            child: Center(
              child: Text(
                firstLetter,
                style: TextStyle(
                  color: isDark ? AppColors.indigoAccent : AppColors.primary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'Cairo',
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Employee Details
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.name,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.textPrimaryLight,
                    fontFamily: 'Cairo',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (user.job.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    user.job,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                      fontFamily: 'Cairo',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),

          // Status Badge (حاضر / غائب / لم يسجل) - O(1) Memory Cache
          Builder(
            builder: (context) {
              final Attendance? attend = user.id != null
                  ? attendProvider.getAttendanceFromCache(user.id!)
                  : null;
              final title = attend == null
                  ? 'لم يسجل'
                  : attend.status == 1
                      ? 'حاضر'
                      : 'غائب';
              return CustomStatusText(title);
            },
          ),
        ],
      ),
    );
  }

  Future<List<User>> _getFilteredUsers(
    List<User> users,
    AttendanceViewModel attendProvider,
    String statusFilter,
  ) async {
    final userIds = users.where((u) => u.id != null).map((u) => u.id!).toList();
    await attendProvider.preloadTodayAttendance(userIds);

    if (statusFilter == 'الكل') return users;

    final List<User> result = [];
    for (var user in users) {
      final userId = user.id;
      if (userId == null) continue;
      final Attendance? attend = attendProvider.getAttendanceFromCache(userId);
      if (statusFilter == 'حاضر' && attend != null && attend.status == 1) {
        result.add(user);
      } else if (statusFilter == 'غائب' && attend != null && attend.status == 0) {
        result.add(user);
      } else if (statusFilter == 'لم يسجل' && attend == null) {
        result.add(user);
      }
    }
    return result;
  }
}
