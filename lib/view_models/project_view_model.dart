import 'package:material_ui/material_ui.dart';
import 'package:work_time/core/services/service_locator.dart';
import 'package:work_time/data/models/project.dart';
import 'package:work_time/data/models/project_stats.dart';
import 'package:work_time/data/repositories/i_project_repository.dart';

class ProjectViewModel with ChangeNotifier {
  final IProjectRepository _repository;

  ProjectViewModel({IProjectRepository? repository})
      : _repository = repository ?? sl<IProjectRepository>();

  List<Project> _projects = [];
  List<Project> get projects => _projects;

  // ─── Cached filtered lists (Problem 3) ───────────────────────────────────
  // بدل ما نعمل .toList() في كل getter call، بنحسبهم مرة واحدة
  List<Project> _activeProjects = [];
  List<Project> _completedProjects = [];

  List<Project> get activeProjects => _activeProjects;
  List<Project> get completedProjects => _completedProjects;

  /// بيُحدّث الـ cached lists — بيُستدعى فقط لما _projects يتغير.
  void _updateCachedFilters() {
    _activeProjects    = _projects.where((p) => p.status == 'active').toList();
    _completedProjects = _projects.where((p) => p.status == 'completed').toList();
  }

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  // Cache of stats per project name
  final Map<String, ProjectStats> _statsCache = {};

  Future<void> loadProjects() async {
    _isLoading = true;
    notifyListeners();
    _projects = await _repository.retrieveAll();
    _statsCache.clear();
    _updateCachedFilters(); // ← هنا بس
    _isLoading = false;
    notifyListeners();
  }

  Future<void> addProject(Project project) async {
    final id = await _repository.insert(project);
    _projects.insert(0, project.copyWith(id: id));
    _updateCachedFilters(); // ← بعد أي تغيير في _projects
    notifyListeners();
  }

  Future<void> updateProject(Project project) async {
    await _repository.update(project);
    final index = _projects.indexWhere((p) => p.id == project.id);
    if (index != -1) {
      _projects[index] = project;
      _statsCache.remove(project.name);
      _updateCachedFilters(); // ← بعد أي تغيير في _projects
      notifyListeners();
    }
  }

  Future<void> deleteProject(int id) async {
    await _repository.delete(id);
    _projects.removeWhere((p) => p.id == id);
    _updateCachedFilters(); // ← بعد أي تغيير في _projects
    notifyListeners();
  }

  /// Returns cached stats or fetches from DB
  Future<ProjectStats> getStats(String projectName, {bool forceRefresh = false}) async {
    if (!forceRefresh && _statsCache.containsKey(projectName)) {
      return _statsCache[projectName]!;
    }
    final stats = await _repository.getProjectStats(projectName);
    _statsCache[projectName] = stats;
    return stats;
  }

  void clearStatsCache([String? projectName]) {
    if (projectName != null) {
      _statsCache.remove(projectName);
    } else {
      _statsCache.clear();
    }
    notifyListeners();
  }
}
