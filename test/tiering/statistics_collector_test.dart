import 'dart:io';
import 'package:test/test.dart';
import 'package:ctls_logging/ctls_logging.dart';

void main() {
  group('StatisticsCollector', () {
    late StatisticsCollector collector;
    late Directory tempDir;

    setUp(() async {
      collector = StatisticsCollector();
      tempDir = await Directory.systemTemp.createTemp('stats_collector_test');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('should return empty statistics for non-existent directory', () async {
      final stats = await collector.collectStatistics(
        '${tempDir.path}/nonexistent',
      );

      expect(stats.totalBlocks, 0);
      expect(stats.totalBytes, 0);
      expect(stats.totalEntries, 0);
    });

    test('should return empty statistics for empty directories', () async {
      // Create tier directories but leave them empty
      await Directory('${tempDir.path}/hot').create(recursive: true);
      await Directory('${tempDir.path}/warm').create(recursive: true);
      await Directory('${tempDir.path}/cold').create(recursive: true);

      final stats = await collector.collectStatistics(tempDir.path);

      expect(stats.totalBlocks, 0);
      expect(stats.totalBytes, 0);
      expect(stats.totalEntries, 0);
      expect(stats.hot.blockCount, 0);
      expect(stats.warm.blockCount, 0);
      expect(stats.cold.blockCount, 0);
    });

    test('should collect statistics from block files', () async {
      // Create test block files with valid headers
      final hotDir =
          await Directory('${tempDir.path}/hot').create(recursive: true);
      final warmDir =
          await Directory('${tempDir.path}/warm').create(recursive: true);

      // Create test blocks with headers
      final writer = CTLSWriter(
        config: CTLSConfig(
          logDirectory: hotDir.path,
          bufferCapacity: 10,
        ),
      );

      // Write some entries to hot tier
      for (var i = 0; i < 15; i++) {
        writer.write(LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.info,
          tag: 'Test',
          message: 'Test message $i',
        ));
      }
      await writer.flush();

      // Write some entries to warm tier
      final warmWriter = CTLSWriter(
        config: CTLSConfig(
          logDirectory: warmDir.path,
          bufferCapacity: 10,
        ),
      );
      for (var i = 0; i < 25; i++) {
        warmWriter.write(LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.warning,
          tag: 'Test',
          message: 'Warm message $i',
        ));
      }
      await warmWriter.flush();

      // Collect statistics
      final stats = await collector.collectStatistics(tempDir.path);

      expect(stats.totalBlocks, greaterThan(0));
      expect(stats.totalBytes, greaterThan(0));
      expect(stats.hot.blockCount, greaterThan(0));
      expect(stats.warm.blockCount, greaterThan(0));
      expect(stats.cold.blockCount, 0); // No cold tier blocks created
    });

    test('should calculate tier distribution percentages', () async {
      final hotDir =
          await Directory('${tempDir.path}/hot').create(recursive: true);
      final warmDir =
          await Directory('${tempDir.path}/warm').create(recursive: true);
      final coldDir =
          await Directory('${tempDir.path}/cold').create(recursive: true);

      // Create blocks in each tier
      final hotWriter = CTLSWriter(
        config: CTLSConfig(logDirectory: hotDir.path, bufferCapacity: 5),
      );
      for (var i = 0; i < 5; i++) {
        hotWriter.write(LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.info,
          tag: 'Hot',
          message: 'Hot message',
        ));
      }
      await hotWriter.flush();

      final warmWriter = CTLSWriter(
        config: CTLSConfig(logDirectory: warmDir.path, bufferCapacity: 5),
      );
      for (var i = 0; i < 5; i++) {
        warmWriter.write(LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.info,
          tag: 'Warm',
          message: 'Warm message',
        ));
      }
      await warmWriter.flush();

      final coldWriter = CTLSWriter(
        config: CTLSConfig(logDirectory: coldDir.path, bufferCapacity: 5),
      );
      for (var i = 0; i < 5; i++) {
        coldWriter.write(LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.info,
          tag: 'Cold',
          message: 'Cold message',
        ));
      }
      await coldWriter.flush();

      final stats = await collector.collectStatistics(tempDir.path);
      final dist = stats.tierDistribution;

      // All tiers should have some percentage
      expect(dist[StorageTier.hot], greaterThan(0));
      expect(dist[StorageTier.warm], greaterThan(0));
      expect(dist[StorageTier.cold], greaterThan(0));

      // Total should be 100%
      final total = dist[StorageTier.hot]! +
          dist[StorageTier.warm]! +
          dist[StorageTier.cold]!;
      expect(total, closeTo(100.0, 0.1));
    });

    test('should collect quick statistics without entry counts', () async {
      final hotDir =
          await Directory('${tempDir.path}/hot').create(recursive: true);

      final writer = CTLSWriter(
        config: CTLSConfig(logDirectory: hotDir.path, bufferCapacity: 10),
      );
      for (var i = 0; i < 20; i++) {
        writer.write(LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.info,
          tag: 'Test',
          message: 'Test message',
        ));
      }
      await writer.flush();

      final quickStats = await collector.collectQuickStatistics(tempDir.path);

      expect(quickStats.totalBlocks, greaterThan(0));
      expect(quickStats.totalBytes, greaterThan(0));
      expect(quickStats.hot.blockCount, greaterThan(0));

      // Quick stats don't count entries
      expect(quickStats.hot.totalEntries, 0);
    });

    test('should skip corrupted block files gracefully', () async {
      final hotDir =
          await Directory('${tempDir.path}/hot').create(recursive: true);

      // Create a corrupted file (too small for header)
      final corruptedFile = File('${hotDir.path}/corrupted.ctls');
      await corruptedFile.writeAsString('invalid');

      // Create a valid file
      final writer = CTLSWriter(
        config: CTLSConfig(logDirectory: hotDir.path, bufferCapacity: 5),
      );
      for (var i = 0; i < 5; i++) {
        writer.write(LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.info,
          tag: 'Test',
          message: 'Valid message',
        ));
      }
      await writer.flush();

      // Should collect stats without crashing
      final stats = await collector.collectStatistics(tempDir.path);

      expect(stats.totalBlocks, greaterThan(0));
      expect(stats.totalBytes, greaterThan(0));
    });

    test('should track block ages', () async {
      final hotDir =
          await Directory('${tempDir.path}/hot').create(recursive: true);

      final writer = CTLSWriter(
        config: CTLSConfig(logDirectory: hotDir.path, bufferCapacity: 5),
      );
      for (var i = 0; i < 5; i++) {
        writer.write(LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.info,
          tag: 'Test',
          message: 'Test message',
        ));
      }
      await writer.flush();

      final stats = await collector.collectStatistics(tempDir.path);

      expect(stats.hot.oldestBlockAge, isNotNull);
      expect(stats.hot.newestBlockAge, isNotNull);
      expect(stats.hot.oldestBlockAge!.inSeconds, greaterThanOrEqualTo(0));
      expect(stats.hot.newestBlockAge!.inSeconds, greaterThanOrEqualTo(0));
    });

    test('should estimate compression ratios correctly', () async {
      final hotDir =
          await Directory('${tempDir.path}/hot').create(recursive: true);
      final warmDir =
          await Directory('${tempDir.path}/warm').create(recursive: true);
      final coldDir =
          await Directory('${tempDir.path}/cold').create(recursive: true);

      // Create files in each tier
      for (final tierData in [
        (hotDir, 'hot'),
        (warmDir, 'warm'),
        (coldDir, 'cold'),
      ]) {
        final writer = CTLSWriter(
          config: CTLSConfig(logDirectory: tierData.$1.path, bufferCapacity: 5),
        );
        for (var i = 0; i < 5; i++) {
          writer.write(LogEntry(
            timestamp: DateTime.now(),
            level: LogLevel.info,
            tag: tierData.$2,
            message: 'Message',
          ));
        }
        await writer.flush();
      }

      final stats = await collector.collectStatistics(tempDir.path);

      // Hot: no compression (1.0x)
      expect(stats.hot.compressionRatio, 1.0);

      // Warm: 2x compression
      expect(stats.warm.compressionRatio, 2.0);

      // Cold: 4x compression
      expect(stats.cold.compressionRatio, 4.0);

      // Overall should be between 1.0 and 4.0
      expect(stats.overallCompressionRatio, greaterThan(1.0));
      expect(stats.overallCompressionRatio, lessThan(4.0));
    });
  });
}
