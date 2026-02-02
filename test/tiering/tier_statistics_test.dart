import 'package:test/test.dart';
import 'package:ctls_logging/ctls_logging.dart';

void main() {
  group('TierStatistics', () {
    test('should create statistics with all fields', () {
      final stats = TierStatistics(
        blockCount: 10,
        totalBytes: 1024 * 1024 * 50, // 50 MB
        averageBlockSize: 1024 * 1024 * 5, // 5 MB
        oldestBlockAge: Duration(days: 7),
        newestBlockAge: Duration(hours: 1),
        totalEntries: 100000,
        compressionRatio: 2.5,
      );

      expect(stats.blockCount, 10);
      expect(stats.totalBytes, 1024 * 1024 * 50);
      expect(stats.totalMB, closeTo(50.0, 0.1));
      expect(stats.totalEntries, 100000);
      expect(stats.compressionRatio, 2.5);
    });

    test('should create empty statistics', () {
      final stats = TierStatistics.empty();

      expect(stats.blockCount, 0);
      expect(stats.totalBytes, 0);
      expect(stats.totalMB, 0.0);
      expect(stats.totalEntries, 0);
      expect(stats.compressionRatio, 1.0);
    });

    test('should format size correctly', () {
      final bytes = TierStatistics(
        blockCount: 1,
        totalBytes: 512,
        averageBlockSize: 512,
        totalEntries: 100,
        compressionRatio: 1.0,
      );
      expect(bytes.totalSizeFormatted, '512 B');

      final kb = TierStatistics(
        blockCount: 1,
        totalBytes: 1024 * 5,
        averageBlockSize: 1024 * 5,
        totalEntries: 100,
        compressionRatio: 1.0,
      );
      expect(kb.totalSizeFormatted, '5.0 KB');

      final mb = TierStatistics(
        blockCount: 1,
        totalBytes: 1024 * 1024 * 10,
        averageBlockSize: 1024 * 1024 * 10,
        totalEntries: 100,
        compressionRatio: 1.0,
      );
      expect(mb.totalSizeFormatted, '10.0 MB');

      final gb = TierStatistics(
        blockCount: 1,
        totalBytes: 1024 * 1024 * 1024 * 2,
        averageBlockSize: 1024 * 1024 * 1024 * 2,
        totalEntries: 100,
        compressionRatio: 1.0,
      );
      expect(gb.totalSizeFormatted, '2.00 GB');
    });

    test('should have useful toString', () {
      final stats = TierStatistics(
        blockCount: 5,
        totalBytes: 1024 * 1024 * 25,
        averageBlockSize: 1024 * 1024 * 5,
        totalEntries: 50000,
        compressionRatio: 3.0,
      );

      final str = stats.toString();
      expect(str, contains('5'));
      expect(str, contains('25.0 MB'));
      expect(str, contains('50000'));
      expect(str, contains('3.00'));
    });
  });

  group('LogStorageStatistics', () {
    late TierStatistics hotStats;
    late TierStatistics warmStats;
    late TierStatistics coldStats;
    late LogStorageStatistics logStats;

    setUp(() {
      hotStats = TierStatistics(
        blockCount: 10,
        totalBytes: 1024 * 1024 * 100, // 100 MB
        averageBlockSize: 1024 * 1024 * 10,
        totalEntries: 100000,
        compressionRatio: 1.0, // Hot: no compression
      );

      warmStats = TierStatistics(
        blockCount: 20,
        totalBytes: 1024 * 1024 * 200, // 200 MB (compressed from 400MB)
        averageBlockSize: 1024 * 1024 * 10,
        totalEntries: 200000,
        compressionRatio: 2.0, // Warm: 2x compression
      );

      coldStats = TierStatistics(
        blockCount: 30,
        totalBytes: 1024 * 1024 * 300, // 300 MB (compressed from 1200MB)
        averageBlockSize: 1024 * 1024 * 10,
        totalEntries: 300000,
        compressionRatio: 4.0, // Cold: 4x compression
      );

      logStats = LogStorageStatistics(
        hot: hotStats,
        warm: warmStats,
        cold: coldStats,
        generatedAt: DateTime.now(),
      );
    });

    test('should calculate total blocks', () {
      expect(logStats.totalBlocks, 60); // 10 + 20 + 30
    });

    test('should calculate total bytes', () {
      expect(logStats.totalBytes, 1024 * 1024 * 600); // 600 MB
      expect(logStats.totalMB, closeTo(600.0, 0.1));
    });

    test('should calculate total entries', () {
      expect(logStats.totalEntries, 600000); // 100k + 200k + 300k
    });

    test('should calculate overall compression ratio', () {
      // Original: 100MB*1 + 400MB + 1200MB = 1700MB
      // Compressed: 600MB
      // Ratio: 1700 / 600 = 2.83x
      expect(logStats.overallCompressionRatio, closeTo(2.83, 0.1));
    });

    test('should calculate tier distribution', () {
      final dist = logStats.tierDistribution;

      expect(dist[StorageTier.hot], closeTo(16.67, 0.1)); // 100/600 = 16.67%
      expect(dist[StorageTier.warm], closeTo(33.33, 0.1)); // 200/600 = 33.33%
      expect(dist[StorageTier.cold], closeTo(50.0, 0.1)); // 300/600 = 50%

      // Total should be 100%
      final total = dist[StorageTier.hot]! +
          dist[StorageTier.warm]! +
          dist[StorageTier.cold]!;
      expect(total, closeTo(100.0, 0.1));
    });

    test('should handle zero bytes correctly', () {
      final emptyStats = LogStorageStatistics(
        hot: TierStatistics.empty(),
        warm: TierStatistics.empty(),
        cold: TierStatistics.empty(),
        generatedAt: DateTime.now(),
      );

      expect(emptyStats.totalBlocks, 0);
      expect(emptyStats.totalBytes, 0);
      expect(emptyStats.totalEntries, 0);
      expect(emptyStats.overallCompressionRatio, 1.0);

      final dist = emptyStats.tierDistribution;
      expect(dist[StorageTier.hot], 0.0);
      expect(dist[StorageTier.warm], 0.0);
      expect(dist[StorageTier.cold], 0.0);
    });

    test('should format total size', () {
      expect(logStats.totalSizeFormatted, '600.0 MB');
    });

    test('should have comprehensive toString', () {
      final str = logStats.toString();

      expect(str, contains('600.0 MB'));
      expect(str, contains('600000 entries'));
      expect(str, contains('60 blocks'));
      expect(str, contains('16.7%')); // Hot tier percentage
      expect(str, contains('33.3%')); // Warm tier percentage
      expect(str, contains('50.0%')); // Cold tier percentage
      expect(str, contains('2.83x')); // Compression ratio
    });
  });
}
