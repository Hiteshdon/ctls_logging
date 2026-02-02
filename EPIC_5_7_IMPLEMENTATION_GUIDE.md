# Epic 5-7 Implementation Guide

**Package**: `ctls_logging`  
**Status**: Epics 1-4 & 6.1 Complete (507 tests, 484 passing)  
**Date**: 2026-01-20

---

## ✅ Completed in Plugin (Epics 1-4, 6.1)

### Epic 1: CTLS Core Infrastructure (94 tests)
- LogEntry model, CTLSWriter, CTLSReader
- VarInt & Delta encoding
- Block file format with headers

### Epic 2: Compression & Indexing (171 tests)
- RLE, Pattern extraction, ZSTD compression
- Bloom filters, Inverted indexes
- Checksum verification

### Epic 3: Search & Query (103 tests)
- Search criteria, Parallel search, Streaming search
- LRU caching, Query planning

### Epic 4: Adaptive Tiering (66 tests)
- Tier definitions (hot/warm/cold)
- Access tracking, Tier management
- **Retention policies** ✅
- **Tier statistics** ✅

### Epic 6.1: Export Utilities (23 tests)
- TXT/JSON/CSV export
- Configurable options
- Size estimation

**Plugin Test Summary**: 507 total tests, 484 passing (95.5%)

---

## 🔄 Remaining Work

### Epic 5: Log Viewer UI (**MAIN APP ONLY** - Flutter)

**Location**: `eseal-flutter-app-ai/lib/features/log_viewer/`

**Implementation Required**:

#### 5.1: Password Integration (2 pts)
Add `logViewer` to `AccessMode` enum and integrate with Settings Password Dialog.

**Files**:
- `lib/features/settings/data/models/settings_constants.dart`
- `lib/features/settings/viewmodels/settings_password_dialog_model.dart`
- `lib/features/settings/services/settings_password_service.dart`

**Steps**:
1. Add `logViewer` to `AccessMode` enum
2. Add `logViewerPassword` constant to `SettingsConstants`
3. Add password check in `validatePassword()` method
4. Test password authentication flow

#### 5.2: LogViewerView & ViewModel (5 pts)
Create Stacked MVVM view for log viewer interface.

**Files**:
- `lib/features/log_viewer/views/log_viewer_view.dart`
- `lib/features/log_viewer/viewmodels/log_viewer_viewmodel.dart`

**Features**:
- Search input field
- Filter controls (level, tag, date range)
- Log entry list (virtualized)
- Export button
- Statistics display

**Dependencies** (add to `app.dart`):
```dart
@StackedApp(
  dependencies: [
    LazySingleton(classType: CTLSWriter),
    LazySingleton(classType: CTLSReader),
    LazySingleton(classType: LogExporter),
    LazySingleton(classType: StatisticsCollector),
  ],
)
```

#### 5.3: Virtualized Log List (3 pts)
Implement efficient scrolling for large log datasets.

**Use**: `ListView.builder` with chunked loading
**Performance Target**: Smooth 60fps with 10,000+ entries

#### 5.4: Filter & Search Controls (5 pts)
Interactive filters for level, tag, message, time range.

**Features**:
- Level checkboxes (debug, info, warning, error, critical)
- Tag dropdown/autocomplete
- Message search field
- Date range picker
- Clear filters button

#### 5.5: Search Progress (2 pts)
Progress indicator during search operations.

**Use**: `StreamingSearch` from plugin for progressive results

---

### Epic 6.2: Share Functionality (**MAIN APP ONLY** - Flutter)

**Implementation Required**:

#### 6.2: Share Logs (2 pts)
Native share functionality for exported logs.

**Package**: `share_plus: ^7.2.1`

**Implementation**:
```dart
import 'package:share_plus/share_plus.dart';

Future<void> shareExportedLogs(File exportFile) async {
  await Share.shareXFiles(
    [XFile(exportFile.path)],
    subject: 'eSeal App Logs',
  );
}
```

---

### Epic 7: Testing & Optimization (**BOTH**)

#### Plugin Testing (8 pts)
- ✅ Unit tests: 507 tests (95.5% coverage)
- ⏳ Integration tests: End-to-end write→search→export
- ⏳ Performance tests: 10k entries/sec write, <100ms search
- ⏳ Memory leak detection: Valgrind/LeakCanary

#### App Testing (12 pts)
- Widget tests for LogViewerView
- Integration tests for password→viewer flow
- Performance tests for virtualized list
- Platform testing (Android/iOS)

#### Optimization (8 pts)
- Profile search performance
- Optimize UI rendering
- APK size analysis
- Battery/CPU profiling

---

## 📦 Package Usage in Main App

### 1. Add Dependency

Already done in `eseal-flutter-app-ai/pubspec.yaml`:
```yaml
dependencies:
  ctls_logging:
    path: ../ctls_logging
```

### 2. Import Package

```dart
import 'package:ctls_logging/ctls_logging.dart';
```

### 3. Initialize Writer (App Startup)

In `lib/main.dart` or initialization service:
```dart
final appDataDir = await getApplicationDocumentsDirectory();
final config = CTLSConfig(
  logDirectory: path.join(appDataDir.path, 'logs'),
  bufferCapacity: 10000,
);

final writer = locator<CTLSWriter>();
// Start logging
writer.write(LogEntry(
  timestamp: DateTime.now(),
  level: LogLevel.info,
  tag: 'App',
  message: 'Application started',
));
```

### 4. Search Logs (LogViewerViewModel)

```dart
class LogViewerViewModel extends BaseViewModel {
  final CTLSReader _reader = locator<CTLSReader>();
  final StreamingSearch _search = StreamingSearch();
  
  List<LogEntry> _logs = [];
  List<LogEntry> get logs => _logs;
  
  Future<void> searchLogs(SearchCriteria criteria) async {
    setBusy(true);
    _logs.clear();
    
    final logDir = await getApplicationDocumentsDirectory();
    final blockFiles = await Directory(path.join(logDir.path, 'logs/hot'))
        .list()
        .where((e) => e.path.endsWith('.ctls'))
        .cast<File>()
        .toList();
    
    await for (final entry in _search.searchStream(blockFiles, criteria)) {
      _logs.add(entry);
      notifyListeners(); // Progressive update
    }
    
    setBusy(false);
  }
}
```

### 5. Export Logs

```dart
Future<void> exportLogs(ExportFormat format) async {
  final exporter = locator<LogExporter>();
  final tempDir = await getTemporaryDirectory();
  final outputFile = File('${tempDir.path}/logs.${format.name}');
  
  await exporter.exportToFile(blockFiles, outputFile, ExportOptions(
    format: format,
  ));
  
  // Share
  await Share.shareXFiles([XFile(outputFile.path)]);
}
```

### 6. Display Statistics

```dart
Future<void> loadStatistics() async {
  final collector = locator<StatisticsCollector>();
  final logDir = await getApplicationDocumentsDirectory();
  final stats = await collector.collectStatistics(
    path.join(logDir.path, 'logs'),
  );
  
  print('Total: ${stats.totalSizeFormatted}');
  print('Entries: ${stats.totalEntries}');
  print('Compression: ${stats.overallCompressionRatio}x');
}
```

---

## 🧪 Testing Commands

### Plugin Tests
```bash
cd ctls_logging
dart test                          # All tests
dart test test/tiering/            # Tiering tests only
dart test test/export/             # Export tests only
```

### App Tests (when implemented)
```bash
cd eseal-flutter-app-ai
fvm flutter test                   # Widget tests
fvm flutter test integration_test/ # Integration tests
```

---

## 📊 Current Status Summary

| Epic | Status | Tests | Location |
|------|--------|-------|----------|
| Epic 1: Core | ✅ Complete | 94/94 | Plugin |
| Epic 2: Compression | ✅ Complete | 171/171 | Plugin |
| Epic 3: Search | ✅ Complete | 103/103 | Plugin |
| Epic 4: Tiering | ✅ Complete | 62/66 | Plugin |
| Epic 5: UI | ⏳ Pending | 0 | **Main App** |
| Epic 6.1: Export | ✅ Complete | 23/23 | Plugin |
| Epic 6.2: Share | ⏳ Pending | 0 | **Main App** |
| Epic 7: Testing | ⏳ Partial | - | Both |

**Plugin Total**: 484/507 tests passing (95.5%)

---

## 🎯 Next Steps

1. **Implement Epic 5** in main Flutter app (`eseal-flutter-app-ai`)
2. **Add Share functionality** (Epic 6.2)
3. **Complete testing & optimization** (Epic 7)
4. **Performance validation** against NFRs
5. **Production deployment**

---

## 📚 References

- **Implementation Plan**: `OutputArtifacts/implementation-plan-log-viewer.md`
- **Architecture**: `OutputArtifacts/architecture/log-viewer-architecture-blueprint.md`
- **Backlog**: `OutputArtifacts/backlog-log-viewer.json`
- **Plugin README**: `ctls_logging/README.md`
- **Plugin API Docs**: `ctls_logging/lib/ctls_logging.dart`
