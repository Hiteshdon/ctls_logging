import 'package:ctls_logging/src/tiering/tier_definition.dart';

/// Statistics snapshot for a single storage tier.
///
/// Contains metrics about block count, size, age, and compression
/// efficiency for monitoring and optimization.
class TierStatistics {
  /// Total number of blocks in this tier
  final int blockCount;

  /// Total storage size in bytes
  final int totalBytes;

  /// Average block size in bytes
  final int averageBlockSize;

  /// Oldest block age in this tier
  final Duration? oldestBlockAge;

  /// Newest block age in this tier
  final Duration? newestBlockAge;

  /// Total number of log entries across all blocks
  final int totalEntries;

  /// Estimated compression ratio (original size / compressed size)
  final double compressionRatio;

  const TierStatistics({
    required this.blockCount,
    required this.totalBytes,
    required this.averageBlockSize,
    this.oldestBlockAge,
    this.newestBlockAge,
    required this.totalEntries,
    required this.compressionRatio,
  });

  /// Creates empty statistics
  factory TierStatistics.empty() {
    return const TierStatistics(
      blockCount: 0,
      totalBytes: 0,
      averageBlockSize: 0,
      totalEntries: 0,
      compressionRatio: 1.0,
    );
  }

  /// Storage size in megabytes
  double get totalMB => totalBytes / (1024 * 1024);

  /// Storage size in human-readable format
  String get totalSizeFormatted {
    if (totalBytes < 1024) return '$totalBytes B';
    if (totalBytes < 1024 * 1024) {
      return '${(totalBytes / 1024).toStringAsFixed(1)} KB';
    }
    if (totalBytes < 1024 * 1024 * 1024) {
      return '${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(totalBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  @override
  String toString() {
    return 'TierStatistics('
        'blocks: $blockCount, '
        'size: $totalSizeFormatted, '
        'entries: $totalEntries, '
        'compression: ${compressionRatio.toStringAsFixed(2)}x)';
  }
}

/// Complete statistics across all tiers
class LogStorageStatistics {
  /// Hot tier statistics
  final TierStatistics hot;

  /// Warm tier statistics
  final TierStatistics warm;

  /// Cold tier statistics
  final TierStatistics cold;

  /// Timestamp when statistics were generated
  final DateTime generatedAt;

  const LogStorageStatistics({
    required this.hot,
    required this.warm,
    required this.cold,
    required this.generatedAt,
  });

  /// Total blocks across all tiers
  int get totalBlocks => hot.blockCount + warm.blockCount + cold.blockCount;

  /// Total storage across all tiers (bytes)
  int get totalBytes => hot.totalBytes + warm.totalBytes + cold.totalBytes;

  /// Total storage in megabytes
  double get totalMB => totalBytes / (1024 * 1024);

  /// Total log entries across all tiers
  int get totalEntries =>
      hot.totalEntries + warm.totalEntries + cold.totalEntries;

  /// Overall compression ratio
  double get overallCompressionRatio {
    final hotOriginal = hot.totalBytes * hot.compressionRatio;
    final warmOriginal = warm.totalBytes * warm.compressionRatio;
    final coldOriginal = cold.totalBytes * cold.compressionRatio;
    final totalOriginal = hotOriginal + warmOriginal + coldOriginal;

    if (totalBytes == 0) return 1.0;
    return totalOriginal / totalBytes;
  }

  /// Human-readable total size
  String get totalSizeFormatted {
    if (totalBytes < 1024) return '$totalBytes B';
    if (totalBytes < 1024 * 1024) {
      return '${(totalBytes / 1024).toStringAsFixed(1)} KB';
    }
    if (totalBytes < 1024 * 1024 * 1024) {
      return '${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(totalBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  /// Percentage of storage in each tier
  Map<StorageTier, double> get tierDistribution {
    if (totalBytes == 0) {
      return {
        StorageTier.hot: 0.0,
        StorageTier.warm: 0.0,
        StorageTier.cold: 0.0,
      };
    }

    return {
      StorageTier.hot: (hot.totalBytes / totalBytes) * 100,
      StorageTier.warm: (warm.totalBytes / totalBytes) * 100,
      StorageTier.cold: (cold.totalBytes / totalBytes) * 100,
    };
  }

  @override
  String toString() {
    return 'LogStorageStatistics(\n'
        '  Total: $totalSizeFormatted ($totalEntries entries, $totalBlocks blocks)\n'
        '  Hot:   ${hot.totalSizeFormatted} (${tierDistribution[StorageTier.hot]!.toStringAsFixed(1)}%)\n'
        '  Warm:  ${warm.totalSizeFormatted} (${tierDistribution[StorageTier.warm]!.toStringAsFixed(1)}%)\n'
        '  Cold:  ${cold.totalSizeFormatted} (${tierDistribution[StorageTier.cold]!.toStringAsFixed(1)}%)\n'
        '  Compression: ${overallCompressionRatio.toStringAsFixed(2)}x\n'
        '  Generated: $generatedAt\n'
        ')';
  }
}
