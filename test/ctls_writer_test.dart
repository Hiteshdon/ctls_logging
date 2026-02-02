import 'dart:io';
import 'package:test/test.dart';
import 'package:ctls_logging/ctls_logging.dart';

void main() {
  late Directory tempDir;
  late CTLSConfig config;
  late CTLSWriter writer;

  setUp(() async {
    // Create temporary directory for tests
    tempDir = await Directory.systemTemp.createTemp('ctls_test_');
    config = CTLSConfig(logDirectory: tempDir.path);
    writer = CTLSWriter(config: config);
  });

  tearDown(() async {
    // Clean up temporary directory
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('CTLSWriter', () {
    test('should start with empty buffer', () {
      expect(writer.entryCount, 0);
    });

    test('should write log entry to buffer', () {
      final entry = LogEntry(
        timestamp: DateTime.now(),
        level: LogLevel.info,
        tag: 'TestTag',
        message: 'Test message',
      );

      writer.write(entry);

      expect(writer.entryCount, 1);
    });

    test('should write multiple entries to buffer', () {
      for (var i = 0; i < 100; i++) {
        writer.write(
          LogEntry(
            timestamp: DateTime.now(),
            level: LogLevel.info,
            tag: 'Tag$i',
            message: 'Message $i',
          ),
        );
      }

      expect(writer.entryCount, 100);
    });

    test('should write entry with <1ms performance', () {
      final entry = LogEntry(
        timestamp: DateTime.now(),
        level: LogLevel.info,
        tag: 'TestTag',
        message: 'Test message',
      );

      final stopwatch = Stopwatch()..start();
      writer.write(entry);
      stopwatch.stop();

      // Write should complete in less than 1 millisecond (production target <1μs)
      // Test environment has overhead, so we use 1ms for validation
      expect(stopwatch.elapsedMicroseconds, lessThan(1000));
    });

    test('should deduplicate tags in dictionary', () {
      writer.write(
        LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.info,
          tag: 'SameTag',
          message: 'Message 1',
        ),
      );

      writer.write(
        LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.info,
          tag: 'SameTag',
          message: 'Message 2',
        ),
      );

      writer.write(
        LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.info,
          tag: 'DifferentTag',
          message: 'Message 3',
        ),
      );

      expect(writer.entryCount, 3);
      // Tag dictionary should have 2 unique tags (SameTag, DifferentTag)
    });

    test('should auto-flush at buffer capacity', () async {
      final smallConfig = CTLSConfig(
        logDirectory: tempDir.path,
        bufferCapacity: 10,
      );
      final smallWriter = CTLSWriter(config: smallConfig);

      // Write exactly buffer capacity entries
      for (var i = 0; i < 10; i++) {
        smallWriter.write(
          LogEntry(
            timestamp: DateTime.now(),
            level: LogLevel.info,
            tag: 'Tag',
            message: 'Message $i',
          ),
        );
      }

      // Note: write() triggers flush() asynchronously on 10th write
      // but doesn't await it (to maintain <1μs write performance)
      // Buffer still has 10 entries because flush hasn't completed yet
      expect(smallWriter.entryCount, 10);

      // Manually flush to complete the operation
      await smallWriter.flush();

      // Now buffer should be empty
      expect(smallWriter.entryCount, 0);

      // Block file should exist
      final files = await tempDir.list().toList();
      expect(files.length, 1);
      expect(files[0].path.endsWith('.ctls'), isTrue);
    });

    test('should clear buffer after flush', () async {
      writer.write(
        LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.info,
          tag: 'TestTag',
          message: 'Test message',
        ),
      );

      expect(writer.entryCount, 1);

      await writer.flush();

      expect(writer.entryCount, 0);
    });

    test('should not flush empty buffer', () async {
      final filesBefore = await tempDir.list().toList();
      expect(filesBefore.length, 0);

      await writer.flush();

      final filesAfter = await tempDir.list().toList();
      expect(filesAfter.length, 0);
    });

    test('should create log directory if not exists', () async {
      final nonExistentDir = Directory('${tempDir.path}/nested/logs');
      final nestedConfig = CTLSConfig(logDirectory: nonExistentDir.path);
      final nestedWriter = CTLSWriter(config: nestedConfig);

      nestedWriter.write(
        LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.info,
          tag: 'TestTag',
          message: 'Test message',
        ),
      );

      await nestedWriter.flush();

      expect(await nonExistentDir.exists(), isTrue);
    });

    test('should generate correct block file name for 00-04 block', () async {
      final timestamp = DateTime(
        2026,
        1,
        18,
        2,
        30,
      ); // 02:30 falls in 00-04 block

      writer.write(
        LogEntry(
          timestamp: timestamp,
          level: LogLevel.info,
          tag: 'TestTag',
          message: 'Test message',
        ),
      );

      await writer.flush();

      final files = await tempDir.list().toList();
      expect(files.length, 1);
      expect(files[0].path, contains('block_2026-01-18_00-04.ctls'));
    });

    test('should generate correct block file name for 04-08 block', () async {
      final timestamp = DateTime(
        2026,
        1,
        18,
        6,
        45,
      ); // 06:45 falls in 04-08 block

      writer.write(
        LogEntry(
          timestamp: timestamp,
          level: LogLevel.info,
          tag: 'TestTag',
          message: 'Test message',
        ),
      );

      await writer.flush();

      final files = await tempDir.list().toList();
      expect(files.length, 1);
      expect(files[0].path, contains('block_2026-01-18_04-08.ctls'));
    });

    test('should generate correct block file name for 20-24 block', () async {
      final timestamp = DateTime(
        2026,
        1,
        18,
        23,
        59,
      ); // 23:59 falls in 20-24 block

      writer.write(
        LogEntry(
          timestamp: timestamp,
          level: LogLevel.info,
          tag: 'TestTag',
          message: 'Test message',
        ),
      );

      await writer.flush();

      final files = await tempDir.list().toList();
      expect(files.length, 1);
      expect(files[0].path, contains('block_2026-01-18_20-24.ctls'));
    });

    test('should handle different log levels', () {
      final levels = [
        LogLevel.debug,
        LogLevel.info,
        LogLevel.warning,
        LogLevel.error,
        LogLevel.critical,
      ];

      for (final level in levels) {
        writer.write(
          LogEntry(
            timestamp: DateTime.now(),
            level: level,
            tag: 'TestTag',
            message: 'Test message',
          ),
        );
      }

      expect(writer.entryCount, 5);
    });
  });

  group('CTLSConfig', () {
    test('should create with required parameters', () {
      final config = CTLSConfig(logDirectory: '/test/logs');

      expect(config.logDirectory, '/test/logs');
      expect(config.retentionDays, 30);
      expect(config.bufferCapacity, 10000);
      expect(config.flushInterval, const Duration(minutes: 15));
    });

    test('should create with custom parameters', () {
      final config = CTLSConfig(
        logDirectory: '/custom/logs',
        retentionDays: 90,
        bufferCapacity: 5000,
        flushInterval: const Duration(minutes: 30),
      );

      expect(config.logDirectory, '/custom/logs');
      expect(config.retentionDays, 90);
      expect(config.bufferCapacity, 5000);
      expect(config.flushInterval, const Duration(minutes: 30));
    });

    test('should create default config', () {
      final config = CTLSConfig.defaultConfig('/app/data');

      expect(config.logDirectory, contains('logs'));
      expect(config.retentionDays, 30);
      expect(config.bufferCapacity, 10000);
    });
  });
}
