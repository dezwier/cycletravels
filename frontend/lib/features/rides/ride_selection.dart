class RideSelection {
  bool selectAllMatchingFilter = false;
  final Set<String> selectedIds = {};
  final Set<String> excludedIds = {};

  bool get hasSelection =>
      selectAllMatchingFilter || selectedIds.isNotEmpty;

  int selectedCount(int total) {
    if (selectAllMatchingFilter) {
      final remaining = total - excludedIds.length;
      return remaining < 0 ? 0 : remaining;
    }
    return selectedIds.length;
  }

  bool isSelected(String id) {
    if (selectAllMatchingFilter) return !excludedIds.contains(id);
    return selectedIds.contains(id);
  }

  void toggle(String id) {
    if (selectAllMatchingFilter) {
      if (!excludedIds.add(id)) {
        excludedIds.remove(id);
      }
      if (excludedIds.isNotEmpty && selectedCount(excludedIds.length) == 0) {
        // Keep flag until caller clears against the real total.
      }
      return;
    }
    if (!selectedIds.add(id)) {
      selectedIds.remove(id);
    }
  }

  void selectAll() {
    selectAllMatchingFilter = true;
    selectedIds.clear();
    excludedIds.clear();
  }

  void clear() {
    selectAllMatchingFilter = false;
    selectedIds.clear();
    excludedIds.clear();
  }

  Map<String, dynamic> toAssignPayload({
    required Map<String, dynamic> filters,
  }) {
    if (selectAllMatchingFilter) {
      return {
        'select_all': true,
        'exclude_ids': excludedIds.toList(),
        'filters': filters,
      };
    }
    return {
      'select_all': false,
      'activity_ids': selectedIds.toList(),
    };
  }
}
