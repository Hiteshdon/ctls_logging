import 'dart:io';
import 'package:test/test.dart';
import 'package:ctls_logging/ctls_logging.dart';

void main() {
  late Directory tempDir;
  late CTLSConfig config;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ctls_integration_');
    config = CTLSConfig(logDirectory: tempDir.path);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('CTLS Integration Tests', () {
    test('write-flush-read roundtrip with single entry', () async {
      final writer = CTLSWriter(config: config);
      final reader = CTLSReader();

      final original = LogEntry(
        timestamp: DateTime(2026, 1, 18, 12, 30),
        level: LogLevel.info,
        tag: 'Integration',
        message: 'Roundtrip test',
      );

      writer.write(original);
      await writer.flush();

      final files = await tempDir.list().toList();
      expect(files.length, 1);

      final readEntries = await reader.readBlock(files.first as File);
      expect(readEntries.length, 1);
      expect(readEntries.first, original);
    });

    test('write-flush-read roundtrip with 1000 entries', () async {
      final writer = CTLSWriter(config: config);
      final reader = CTLSReader();

      final originals = List.generate(
        1000,
        (i) => LogEntry(
          timestamp: DateTime(2026, 1, 18, 12, 0).add(Duration(seconds: i)),
          level: LogLevel.values[i % LogLevel.values.length],
          tag: 'Tag${i % 20}',
          message: 'Integration test message $i with some content',
        ),
      );

      for (final entry in originals) {
        writer.write(entry);
      }
      await writer.flush();

      final files = await tempDir.list().toList();
      expect(files.length, 1);

      final readEntries = await reader.readBlock(files.first as File);
      expect(readEntries.length, originals.length);

      for (var i = 0; i < originals.length; i++) {
        expect(readEntries[i], originals[i]);
      }
    });

    test('write-flush-read with compression verification', () async {
      final writer = CTLSWriter(config: config);
      final reader = CTLSReader();

      // Generate 100 entries with sequential timestamps
      final originals = List.generate(
        100,
        (i) => LogEntry(
          timestamp: DateTime(2026, 1, 18, 12, 0).add(Duration(seconds: i)),
          level: LogLevel.info,
          tag: 'Compression',
          message: 'Message $i',
        ),
      );

      for (final entry in originals) {
        writer.write(entry);
      }
      await writer.flush();

      final files = await tempDir.list().toList();
      final blockFile = files.first as File;
      final fileSize = await blockFile.length();

      // Verify compression: 100 entries should use much less than 100 * 8 = 800 bytes
      // for timestamps alone (due to delta encoding)
      // Total file should be significantly smaller than uncompressed
      final uncompressedEstimate =
          100 * (8 + 1 + 20 + 50); // timestamp + level + tag + message
      expect(fileSize, lessThan(uncompressedEstimate ~/ 2));

      final readEntries = await reader.readBlock(blockFile);
      expect(readEntries, originals);
    });

    test('multiple write-flush cycles create separate blocks', () async {
      final writer = CTLSWriter(config: config);
      final reader = CTLSReader();

      // First flush
      writer.write(
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 8, 0),
          level: LogLevel.info,
          tag: 'Cycle1',
          message: 'First cycle',
        ),
      );
      await writer.flush();

      // Second flush
      writer.write(
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 12, 0),
          level: LogLevel.info,
          tag: 'Cycle2',
          message: 'Second cycle',
        ),
      );
      await writer.flush();

      // Third flush
      writer.write(
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 16, 0),
          level: LogLevel.info,
          tag: 'Cycle3',
          message: 'Third cycle',
        ),
      );
      await writer.flush();

      final files = await tempDir.list().toList();
      expect(files.length, 3);

      final allEntries = await reader.readBlocks(
        files.map((f) => f as File).toList(),
      );
      expect(allEntries.length, 3);
    });

    test('auto-flush at buffer capacity creates valid blocks', () async {
      final smallConfig = CTLSConfig(
        logDirectory: tempDir.path,
        bufferCapacity: 50,
      );
      final writer = CTLSWriter(config: smallConfig);
      final reader = CTLSReader();

      // Write 150 entries (should trigger 3 auto-flushes)
      for (var i = 0; i < 150; i++) {
        writer.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 18, 12, 0).add(Duration(seconds: i)),
            level: LogLevel.info,
            tag: 'AutoFlush',
            message: 'Message $i',
          ),
        );
      }

      // Final flush for remaining entries
      await writer.flush();

      final files = await tempDir.list().toList();
      expect(files.length, greaterThan(0));

      // Read all blocks
      final allEntries = await reader.readBlocks(
        files.map((f) => f as File).toList(),
      );

      // Should have all 150 entries
      expect(allEntries.length, 150);
    });

    test('performance: write 10000 entries in <100ms', () async {
      final writer = CTLSWriter(config: config);

      final stopwatch = Stopwatch()..start();

      for (var i = 0; i < 10000; i++) {
        writer.write(
          LogEntry(
            timestamp: DateTime.now(),
            level: LogLevel.info,
            tag: 'Performance',
            message: 'Message $i',
          ),
        );
      }

      stopwatch.stop();

      // Should complete in <100ms (target: <1μs per write)
      expect(stopwatch.elapsedMilliseconds, lessThan(100));
    });

    test('performance: read 10000 entries in <500ms', () async {
      final writer = CTLSWriter(config: config);
      final reader = CTLSReader();

      // Write 10000 entries
      for (var i = 0; i < 10000; i++) {
        writer.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 18, 12, 0).add(Duration(seconds: i)),
            level: LogLevel.info,
            tag: 'Performance',
            message: 'Message $i',
          ),
        );
      }
      await writer.flush();

      final files = await tempDir.list().toList();
      final blockFile = files.first as File;

      final stopwatch = Stopwatch()..start();
      final entries = await reader.readBlock(blockFile);
      stopwatch.stop();

      expect(entries.length, 10000);
      expect(stopwatch.elapsedMilliseconds, lessThan(500));
    });

    test('block files are correctly named by timestamp', () async {
      final writer = CTLSWriter(config: config);

      // Write entry in 00-04 block
      writer.write(
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 2, 30),
          level: LogLevel.info,
          tag: 'Naming',
          message: 'Early morning',
        ),
      );
      await writer.flush();

      // Write entry in 12-16 block
      writer.write(
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 14, 30),
          level: LogLevel.info,
          tag: 'Naming',
          message: 'Afternoon',
        ),
      );
      await writer.flush();

      final files =
          await tempDir.list().where((f) => f.path.endsWith('.ctls')).toList();

      expect(files.length, 2);

      final fileNames =
          files.map((f) => f.path.split(Platform.pathSeparator).last).toList();
      expect(
        fileNames.any((name) => name.contains('2026-01-18_00-04')),
        isTrue,
      );
      expect(
        fileNames.any((name) => name.contains('2026-01-18_12-16')),
        isTrue,
      );
    });

    test('handles real-world logging scenario', () async {
      final writer = CTLSWriter(config: config);
      final reader = CTLSReader();

      // Simulate real app logging over time
      final scenarios = [
        ('App', LogLevel.info, 'Application started'),
        ('Auth', LogLevel.info, 'User authentication initiated'),
        ('Network', LogLevel.debug, 'HTTP GET /api/users'),
        ('Auth', LogLevel.info, 'User authenticated successfully'),
        ('Database', LogLevel.debug, 'Query: SELECT * FROM users WHERE id=123'),
        ('UI', LogLevel.info, 'Main screen loaded'),
        ('Network', LogLevel.warning, 'Slow response from server (2.5s)'),
        ('UI', LogLevel.debug, 'User clicked button: submit_form'),
        ('Validation', LogLevel.error, 'Invalid email format'),
        ('UI', LogLevel.info, 'Error message displayed to user'),
      ];

      var timestamp = DateTime(2026, 1, 18, 14, 0);
      for (final (tag, level, message) in scenarios) {
        writer.write(
          LogEntry(
            timestamp: timestamp,
            level: level,
            tag: tag,
            message: message,
          ),
        );
        timestamp = timestamp.add(Duration(milliseconds: 100));
      }

      await writer.flush();

      final files = await tempDir.list().toList();
      final readEntries = await reader.readBlock(files.first as File);

      expect(readEntries.length, scenarios.length);

      // Verify all scenarios were preserved
      for (var i = 0; i < scenarios.length; i++) {
        expect(readEntries[i].tag, scenarios[i].$1);
        expect(readEntries[i].level, scenarios[i].$2);
        expect(readEntries[i].message, scenarios[i].$3);
      }
    });
  });
}
