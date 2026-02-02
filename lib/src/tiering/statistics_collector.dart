import 'dart:io';
import 'package:ctls_logging/src/tiering/tier_definition.dart';
import 'package:ctls_logging/src/tiering/tier_statistics.dart';
import 'package:ctls_logging/src/ctls_block_header.dart';

/// Collects and aggregates storage statistics across all tiers.
///
/// Scans tier directories and gathers metrics about storage usage,
/// compression ratios, and data distribution.
class StatisticsCollector {
  /// Collects statistics from a directory structure
  ///
  /// Expected structure: baseDir/hot/, baseDir/warm/, baseDir/cold/
  Future<LogStorageStatistics> collectStatistics(String baseDir) async {
    final hotStats = await _collectTierStatistics(baseDir, StorageTier.hot);
    final warmStats = await _collectTierStatistics(baseDir, StorageTier.warm);
    final coldStats = await _collectTierStatistics(baseDir, StorageTier.cold);

    return LogStorageStatistics(
      hot: hotStats,
      warm: warmStats,
      cold: coldStats,
      generatedAt: DateTime.now(),
    );
  }

  /// Collects statistics for a single tier
  Future<TierStatistics> _collectTierStatistics(
    String baseDir,
    StorageTier tier,
  ) async {
    final tierDir = Directory('$baseDir${Platform.pathSeparator}${tier.name}');

    if (!await tierDir.exists()) {
      return TierStatistics.empty();
    }

    final blockFiles = await tierDir
        .list()
        .where((entity) => entity is File && entity.path.endsWith('.ctls'))
        .cast<File>()
        .toList();

    if (blockFiles.isEmpty) {
      return TierStatistics.empty();
    }

    var totalBytes = 0;
    var totalEntries = 0;
    DateTime? oldestCreation;
    DateTime? newestCreation;

    for (final file in blockFiles) {
      final stat = await file.stat();
      totalBytes += stat.size;

      // Read block header to get entry count
      try {
        final bytes = await file.readAsBytes();
        if (bytes.length >= CTLSBlockHeader.headerSize) {
          final header = CTLSBlockHeader.fromBytes(bytes);
          totalEntries += header.entryCount;
        }
      } catch (e) {
        // Skip corrupted files
        continue;
      }

      // Track oldest/newest by file modification time
      final modified = stat.modified;
      if (oldestCreation == null || modified.isBefore(oldestCreation)) {
        oldestCreation = modified;
      }
      if (newestCreation == null || modified.isAfter(newestCreation)) {
        newestCreation = modified;
      }
    }

    final averageSize =
        blockFiles.isNotEmpty ? totalBytes ~/ blockFiles.length : 0;
    final now = DateTime.now();
    final oldestAge =
        oldestCreation != null ? now.difference(oldestCreation) : null;
    final newestAge =
        newestCreation != null ? now.difference(newestCreation) : null;

    // Estimate compression ratio based on tier
    // Hot: no compression (1.0x), Warm: ~2x, Cold: ~4x
    final compressionRatio = tier == StorageTier.hot
        ? 1.0
        : tier == StorageTier.warm
            ? 2.0
            : 4.0;

    return TierStatistics(
      blockCount: blockFiles.length,
      totalBytes: totalBytes,
      averageBlockSize: averageSize,
      oldestBlockAge: oldestAge,
      newestBlockAge: newestAge,
      totalEntries: totalEntries,
      compressionRatio: compressionRatio,
    );
  }

  /// Gets quick statistics without reading file contents
  ///
  /// Faster but less accurate (no entry counts)
  Future<LogStorageStatistics> collectQuickStatistics(String baseDir) async {
    final hotStats =
        await _collectQuickTierStatistics(baseDir, StorageTier.hot);
    final warmStats =
        await _collectQuickTierStatistics(baseDir, StorageTier.warm);
    final coldStats =
        await _collectQuickTierStatistics(baseDir, StorageTier.cold);

    return LogStorageStatistics(
      hot: hotStats,
      warm: warmStats,
      cold: coldStats,
      generatedAt: DateTime.now(),
    );
  }

  /// Quick tier statistics (file sizes only, no header parsing)
  Future<TierStatistics> _collectQuickTierStatistics(
    String baseDir,
    StorageTier tier,
  ) async {
    final tierDir = Directory('$baseDir${Platform.pathSeparator}${tier.name}');

    if (!await tierDir.exists()) {
      return TierStatistics.empty();
    }

    final blockFiles = await tierDir
        .list()
        .where((entity) => entity is File && entity.path.endsWith('.ctls'))
        .cast<File>()
        .toList();

    if (blockFiles.isEmpty) {
      return TierStatistics.empty();
    }

    var totalBytes = 0;
    DateTime? oldestCreation;
    DateTime? newestCreation;

    for (final file in blockFiles) {
      final stat = await file.stat();
      totalBytes += stat.size;

      final modified = stat.modified;
      if (oldestCreation == null || modified.isBefore(oldestCreation)) {
        oldestCreation = modified;
      }
      if (newestCreation == null || modified.isAfter(newestCreation)) {
        newestCreation = modified;
      }
    }

    final averageSize =
        blockFiles.isNotEmpty ? totalBytes ~/ blockFiles.length : 0;
    final now = DateTime.now();
    final oldestAge =
        oldestCreation != null ? now.difference(oldestCreation) : null;
    final newestAge =
        newestCreation != null ? now.difference(newestCreation) : null;

    final compressionRatio = tier == StorageTier.hot
        ? 1.0
        : tier == StorageTier.warm
            ? 2.0
            : 4.0;

    return TierStatistics(
      blockCount: blockFiles.length,
      totalBytes: totalBytes,
      averageBlockSize: averageSize,
      oldestBlockAge: oldestAge,
      newestBlockAge: newestAge,
      totalEntries: 0, // Not counted in quick mode
      compressionRatio: compressionRatio,
    );
  }
}
