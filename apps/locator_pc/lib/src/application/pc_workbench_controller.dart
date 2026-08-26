import 'package:flutter/foundation.dart';

import '../domain/pc_module.dart';
import '../domain/repositories/pc_workbench_repository.dart';
import '../domain/workbench_models.dart';

final class PcWorkbenchController extends ChangeNotifier {
  PcWorkbenchController({required PcWorkbenchRepository repository})
    : _repository = repository,
      _snapshot = repository.readSnapshot();

  final PcWorkbenchRepository _repository;
  PcWorkbenchSnapshot _snapshot;

  PcModule _selectedModule = PcModule.dashboard;
  String _searchQuery = '';
  IssueSeverity? _issueSeverity;
  PositionProfileSummary? _selectedProfile;

  PcModule get selectedModule => _selectedModule;
  String get searchQuery => _searchQuery;
  IssueSeverity? get issueSeverity => _issueSeverity;
  PositionProfileSummary? get selectedProfile => _selectedProfile;
  PcWorkbenchSnapshot get snapshot => _snapshot;

  List<PositionProfileSummary> get visibleProfiles {
    final String normalizedQuery = _searchQuery.trim().toLowerCase();
    if (normalizedQuery.isEmpty) {
      return _snapshot.profiles;
    }
    return _snapshot.profiles
        .where(
          (PositionProfileSummary profile) =>
              profile.serviceSiteCode.toLowerCase().contains(normalizedQuery) ||
              profile.address.toLowerCase().contains(normalizedQuery) ||
              profile.boxCode.toLowerCase().contains(normalizedQuery) ||
              profile.meterAssetCode.toLowerCase().contains(normalizedQuery),
        )
        .toList(growable: false);
  }

  List<IssueRecord> get visibleIssues {
    final IssueSeverity? selectedSeverity = _issueSeverity;
    if (selectedSeverity == null) {
      return _snapshot.issues;
    }
    return _snapshot.issues
        .where((IssueRecord issue) => issue.severity == selectedSeverity)
        .toList(growable: false);
  }

  void selectModule(PcModule module) {
    if (_selectedModule == module) {
      return;
    }
    _selectedModule = module;
    notifyListeners();
  }

  void updateSearchQuery(String query) {
    if (_searchQuery == query) {
      return;
    }
    _searchQuery = query;
    notifyListeners();
  }

  void setIssueSeverity(IssueSeverity? severity) {
    if (_issueSeverity == severity) {
      return;
    }
    _issueSeverity = severity;
    notifyListeners();
  }

  void inspectProfile(PositionProfileSummary? profile) {
    if (_selectedProfile == profile) {
      return;
    }
    _selectedProfile = profile;
    notifyListeners();
  }

  /// Reloads the current projection after an atomic repository mutation.
  ///
  /// The selected profile is rebound to the new immutable projection by its
  /// stable service-site code. A removed profile cannot leave a stale object
  /// selected in the inspector.
  void reloadSnapshot() {
    final String? selectedSiteCode = _selectedProfile?.serviceSiteCode;
    final PcWorkbenchSnapshot next = _repository.readSnapshot();
    _snapshot = next;
    _selectedProfile = selectedSiteCode == null
        ? null
        : _profileBySiteCode(next.profiles, selectedSiteCode);
    notifyListeners();
  }

  PositionProfileSummary? _profileBySiteCode(
    List<PositionProfileSummary> profiles,
    String serviceSiteCode,
  ) {
    for (final PositionProfileSummary profile in profiles) {
      if (profile.serviceSiteCode == serviceSiteCode) {
        return profile;
      }
    }
    return null;
  }
}
