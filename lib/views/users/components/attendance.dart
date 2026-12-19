import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:work_time/core/config/app_config.dart';
import 'package:work_time/core/theme/app_colors.dart';
import 'package:work_time/core/utils/extensions/context_extension.dart';

import '../../../core/utils/cache_helper.dart';
import '../../../core/utils/secure_storage_helper.dart';
import '../../../core/utils/global_methods.dart';
import '../../../data/models/attendance.dart';
import '../../../data/models/user.dart';
import '../../../view_models/attendance_view_model.dart';
import '../../../view_models/project_view_model.dart';
import '../../../view_models/work_place_view_model.dart';
import '../../components/constant.dart';
import '../../components/custom_textField.dart';
import '../../components/functions.dart';
import 'day_ratio_selector.dart';

class AttendanceWidget extends StatefulWidget {
  const AttendanceWidget({required this.user, super.key});
  final User user;

  @override
  State<AttendanceWidget> createState() => _AttendanceWidgetState();
}

class _AttendanceWidgetState extends State<AttendanceWidget> {
  final _formKey = GlobalKey<FormState>();
  final _workPlaceController = TextEditingController();
  bool _hasInitializedWorkPlace = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<AttendanceViewModel>(context, listen: false).getWorkPlaces();
    });
  }

  @override
  void dispose() {
    _workPlaceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final attendanceViewModel = Provider.of<AttendanceViewModel>(context, listen: true);
    final projectViewModel = Provider.of<ProjectViewModel>(context, listen: true);
    final activeProjects = projectViewModel.activeProjects;
    final isPresent = attendanceViewModel.attendanceModel.isNotEmpty &&
        attendanceViewModel.attendanceModel.last.status == 1;
    final isAbsent = attendanceViewModel.attendanceModel.isNotEmpty &&
        attendanceViewModel.attendanceModel.last.status == 0;

    // Pre-populate workplace: first from today's record, then from the most recent previous location
    if (!_hasInitializedWorkPlace) {
      String? placeToFill;

      // Priority 1: today's already-recorded attendance
      if (attendanceViewModel.attendanceModel.isNotEmpty) {
        final currentPlace = attendanceViewModel.attendanceModel.last.workPlace;
        if (currentPlace.isNotEmpty && currentPlace != 'لا يوجد' && currentPlace != context.l10n.noWorkplace) {
          placeToFill = currentPlace;
        }
      }

      // Priority 2: most recently used workplace (first item from DB query)
      if (placeToFill == null && attendanceViewModel.previousWorkPlaces.isNotEmpty) {
        placeToFill = attendanceViewModel.previousWorkPlaces.first;
      }

      if (placeToFill != null) {
        _workPlaceController.text = placeToFill;
        _hasInitializedWorkPlace = true;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ─── Segmented Control [ حاضر | غائب ] ─────────────────────────────
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
            ),
          ),
          child: Row(
            children: [
              // Button: حاضر (Success Green #10B981 when selected)
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () async {
                    final bool isExpired = AppConfig.isPlayStore
                        ? await SecureStorageHelper.isTrialExpired()
                        : ((attendanceViewModel.attendanceUser.length) >= AppConfig.maxTrialAttendanceDays && trial);

                    if (isExpired) {
                      if (context.mounted) showFlushBar(context);
                      return;
                    }
                    if (_formKey.currentState!.validate()) {
                      final placeText = _workPlaceController.text.trim();
                      final defaultRatio = widget.user.defaultDayRatio;
                      final earnedSalary = Attendance.calculateSalaryForRatio(
                          widget.user.salary, defaultRatio);

                      if (attendanceViewModel.attendanceModel.isEmpty) {
                        final Attendance attendance = Attendance(
                          userId: widget.user.id!,
                          weekEnd: '${GlobalMethods.getWeekDay(attendanceViewModel.dateTimeAttendance)}',
                          todayDate: '${attendanceViewModel.dateTimeAttendance}',
                          workPlace: placeText.isNotEmpty ? placeText : context.l10n.defaultWorkplace,
                          weekId: await attendanceViewModel.setWeekId(userId: widget.user.id!),
                          weekStatus: 0,
                          overTimeStatus: 0,
                          salary: earnedSalary,
                          status: 1,
                          salaryReceived: '0',
                          dayRatio: defaultRatio,
                        );
                        attendanceViewModel.addAttendance(attendance);
                        if (placeText.isNotEmpty && placeText != context.l10n.defaultWorkplace) {
                          Provider.of<WorkPlaceViewModel>(context, listen: false).addWorkPlace(placeText);
                        }
                        attendanceViewModel.getAttendanceUserToDay(userId: widget.user.id!);
                        attendanceViewModel.getWeeks(widget.user.id!);
                        attendanceViewModel.getWorkPlaces();
                      } else {
                        if (attendanceViewModel.attendanceModel.last.status == 0) {
                          showDialog(
                            context: context,
                            builder: (ctx) => alert(
                              context: context,
                              txt: context.l10n.present,
                              color: AppColors.success,
                              onPressed: () {
                                final attendance = Attendance(
                                  id: attendanceViewModel.attendanceModel.last.id,
                                  workPlace: placeText.isNotEmpty ? placeText : attendanceViewModel.attendanceModel.last.workPlace,
                                  userId: widget.user.id!,
                                  todayDate: '${attendanceViewModel.dateTimeAttendance}',
                                  weekEnd: attendanceViewModel.attendanceModel.last.weekEnd,
                                  weekId: attendanceViewModel.attendanceModel.last.weekId,
                                  weekStatus: attendanceViewModel.attendanceModel.last.weekStatus,
                                  status: 1,
                                  overTimeStatus: 0,
                                  salary: earnedSalary,
                                  salaryReceived: '0',
                                  dayRatio: defaultRatio,
                                );

                                attendanceViewModel.updateAttendance(attendance: attendance);
                                attendanceViewModel.getAttendanceUserToDay(userId: widget.user.id!);
                                attendanceViewModel.getWorkPlaces();
                                pop(context);
                              },
                            ),
                          );
                        } else {
                          showToast(context, context.l10n.attendanceAlreadyPresent);
                        }
                      }
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: isPresent ? AppColors.success : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          size: 18,
                          color: isPresent
                              ? Colors.white
                              : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          context.l10n.present,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: isPresent
                                ? Colors.white
                                : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                            fontFamily: 'Cairo',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 4),

              // Button: غائب (Danger Red #EF4444 when selected)
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () async {
                    final bool isExpired = AppConfig.isPlayStore
                        ? await SecureStorageHelper.isTrialExpired()
                        : ((attendanceViewModel.attendanceUser.length) >= AppConfig.maxTrialAttendanceDays && trial);

                    if (isExpired) {
                      if (context.mounted) showFlushBar(context);
                      return;
                    }

                    if (attendanceViewModel.attendanceModel.isEmpty) {
                      final Attendance attendance = Attendance(
                        userId: widget.user.id!,
                        todayDate: '${attendanceViewModel.dateTimeAttendance}',
                        weekEnd: '${GlobalMethods.getWeekDay(attendanceViewModel.dateTimeAttendance)}',
                        weekId: await attendanceViewModel.setWeekId(userId: widget.user.id!),
                        status: 0,
                        weekStatus: 0,
                        overTimeStatus: 0,
                        salary: '0',
                        salaryReceived: '0',
                        workPlace: context.l10n.noWorkplace,
                      );
                      attendanceViewModel.addAttendance(attendance);
                      attendanceViewModel.getAttendanceUserToDay(userId: widget.user.id!);
                      attendanceViewModel.getWeeks(widget.user.id!);
                    } else {
                      if (attendanceViewModel.attendanceModel.last.status == 1) {
                        showDialog(
                          context: context,
                          builder: (ctx) => alert(
                            context: context,
                            txt: context.l10n.absent,
                            color: AppColors.danger,
                            onPressed: () {
                              final attendance = Attendance(
                                id: attendanceViewModel.attendanceModel.last.id,
                                userId: widget.user.id!,
                                todayDate: '${attendanceViewModel.dateTimeAttendance}',
                                weekEnd: attendanceViewModel.attendanceModel.last.weekEnd,
                                weekId: attendanceViewModel.attendanceModel.last.weekId,
                                weekStatus: attendanceViewModel.attendanceModel.last.weekStatus,
                                status: 0,
                                overTimeStatus: 0,
                                salary: '0',
                                salaryReceived: '0',
                                workPlace: context.l10n.noWorkplace,
                              );
                              attendanceViewModel.updateAttendance(attendance: attendance);
                              attendanceViewModel.getAttendanceUserToDay(userId: widget.user.id!);
                              pop(context);
                            },
                          ),
                        );
                      } else {
                        showToast(context, context.l10n.attendanceAlreadyAbsent);
                      }
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: isAbsent ? AppColors.danger : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.cancel_rounded,
                          size: 18,
                          color: isAbsent
                              ? Colors.white
                              : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          context.l10n.absent,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: isAbsent
                                ? Colors.white
                                : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                            fontFamily: 'Cairo',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // ─── Shift / Day Ratio Selector (Full-day, Half-day, Custom) ─────────
        if (isPresent)
          DayRatioSelector(
            currentRatio: attendanceViewModel.attendanceModel.last.dayRatio,
            baseSalary: widget.user.salary,
            onRatioChanged: (newRatio) async {
              await attendanceViewModel.updateDayRatio(
                attendance: attendanceViewModel.attendanceModel.last,
                dayRatio: newRatio,
                baseSalary: widget.user.salary,
              );
              if (context.mounted) {
                showToast(context, '${context.l10n.saveEdit} ✅');
              }
            },
          ),

        const SizedBox(height: 14),

        // ─── Work Location Field with Quick Suggestion Chips ─────────────────
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CustomTextField(
                controller: _workPlaceController,
                label: context.l10n.workplaceLabel,
                hint: context.l10n.workplaceHint,
                prefixIcon: const Icon(Icons.location_on_outlined, size: 20, color: AppColors.primaryAmber),
              ),
              Builder(
                builder: (context) {
                  final activeProjectNames = activeProjects.map((p) => p.name).toSet();
                  final wpViewModel = Provider.of<WorkPlaceViewModel>(context, listen: true);
                  final Set<String> placesSet = {
                    ...wpViewModel.names,
                    ...attendanceViewModel.previousWorkPlaces,
                  }..removeWhere((p) => activeProjectNames.contains(p) || p.isEmpty || p == 'لا يوجد' || p == context.l10n.noWorkplace);
                  final otherPlaces = placesSet.take(8).toList();

                  if (activeProjects.isEmpty && otherPlaces.isEmpty) {
                    return const SizedBox.shrink();
                  }

                  return Padding(
                    padding: const EdgeInsets.only(top: 8.0),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: [
                          // 1. Active Projects (Highlighted with construction icon)
                          ...activeProjects.map((project) {
                            final isSelected = _workPlaceController.text == project.name;
                            return Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: ActionChip(
                                avatar: Icon(
                                  Icons.construction_rounded,
                                  size: 14,
                                  color: isSelected ? Colors.white : AppColors.primaryAmber,
                                ),
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                backgroundColor: isSelected
                                    ? AppColors.primaryAmber
                                    : (isDark ? AppColors.darkSurface : AppColors.lightAmber),
                                side: BorderSide(
                                  color: isSelected
                                      ? AppColors.primaryAmber
                                      : AppColors.primaryAmber.withValues(alpha: 0.5),
                                  width: isSelected ? 1.5 : 1,
                                ),
                                label: Text(
                                  project.name,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                    color: isSelected
                                        ? Colors.white
                                        : (isDark ? AppColors.textPrimaryDark : AppColors.primaryAmber),
                                  ),
                                ),
                                onPressed: () {
                                  setState(() {
                                    _workPlaceController.text = project.name;
                                  });
                                },
                              ),
                            );
                          }),

                          // 2. Previously used locations (not registered as projects)
                          ...otherPlaces.map((place) {
                            final isSelected = _workPlaceController.text == place;
                            return Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: ActionChip(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                backgroundColor: isDark ? AppColors.darkSurface : AppColors.lightSurface,
                                side: BorderSide(
                                  color: isSelected
                                      ? AppColors.primaryAmber
                                      : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
                                  width: 1,
                                ),
                                label: Text(
                                  place,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                    color: isSelected
                                        ? AppColors.primaryAmber
                                        : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                                  ),
                                ),
                                onPressed: () {
                                  setState(() {
                                    _workPlaceController.text = place;
                                  });
                                },
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
