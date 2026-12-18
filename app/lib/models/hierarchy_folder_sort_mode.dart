enum HierarchyFolderSortMode {
  temario,
  custom,
}

extension HierarchyFolderSortModeX on HierarchyFolderSortMode {
  String get label => switch (this) {
        HierarchyFolderSortMode.temario => 'Temario',
        HierarchyFolderSortMode.custom => 'Personalizado',
      };

  String get storageKey => name;
}

HierarchyFolderSortMode hierarchyFolderSortModeFromStorage(String? value) {
  return HierarchyFolderSortMode.values.firstWhere(
    (mode) => mode.storageKey == value,
    orElse: () => HierarchyFolderSortMode.temario,
  );
}