import 'dart:io';
import 'package:test/test.dart';
import 'package:ctls_logging/ctls_logging.dart';

void main() {
  late Directory tempDir;
  late CTLSConfig config;
  late CTLSWriter writer;
  late CTLSReader reader;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ctls_test_');
    config = CTLSConfig(logDirectory: tempDir.path);
    writer = CTLSWriter(config: config);
    reader = CTLSReader();
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('CTLSReader', () {
    test('should return empty list for non-existent file', () async {
      final nonExistent = File('${tempDir.path}/does_not_exist.ctls');
      final entries = await reader.readBlock(nonExistent);
      expect(entries, isEmpty);
    });

    test('should read single entry from block', () async {
      final entry = LogEntry(
        timestamp: DateTime(2026, 1, 18, 12, 0),
        level: LogLevel.info,
        tag: 'TestTag',
        message: 'Test message',
      );

      writer.write(entry);
      await writer.flush();

      final files = await tempDir.list().toList();
      expect(files.length, 1);

      final readEntries = await reader.readBlock(files.first as File);
      expect(readEntries.length, 1);
      expect(readEntries.first, entry);
    });

    test('should read multiple entries from block', () async {
      final entries = [
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 12, 0),
          level: LogLevel.debug,
          tag: 'Tag1',
          message: 'Message 1',
        ),
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 12, 1),
          level: LogLevel.info,
          tag: 'Tag2',
          message: 'Message 2',
        ),
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 12, 2),
          level: LogLevel.warning,
          tag: 'Tag3',
          message: 'Message 3',
        ),
      ];

      for (final entry in entries) {
        writer.write(entry);
      }
      await writer.flush();

      final files = await tempDir.list().toList();
      final readEntries = await reader.readBlock(files.first as File);

      expect(readEntries.length, entries.length);
      for (var i = 0; i < entries.length; i++) {
        expect(readEntries[i], entries[i]);
      }
    });

    test('should handle all log levels', () async {
      final entries = [
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 12, 0),
          level: LogLevel.debug,
          tag: 'Test',
          message: 'Debug',
        ),
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 12, 1),
          level: LogLevel.info,
          tag: 'Test',
          message: 'Info',
        ),
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 12, 2),
          level: LogLevel.warning,
          tag: 'Test',
          message: 'Warning',
        ),
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 12, 3),
          level: LogLevel.error,
          tag: 'Test',
          message: 'Error',
        ),
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 12, 4),
          level: LogLevel.critical,
          tag: 'Test',
          message: 'Critical',
        ),
      ];

      for (final entry in entries) {
        writer.write(entry);
      }
      await writer.flush();

      final files = await tempDir.list().toList();
      final readEntries = await reader.readBlock(files.first as File);

      expect(readEntries.length, entries.length);
      for (var i = 0; i < entries.length; i++) {
        expect(readEntries[i].level, entries[i].level);
      }
    });

    test('should handle duplicate tags', () async {
      final entries = [
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 12, 0),
          level: LogLevel.info,
          tag: 'SameTag',
          message: 'Message 1',
        ),
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 12, 1),
          level: LogLevel.info,
          tag: 'SameTag',
          message: 'Message 2',
        ),
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 12, 2),
          level: LogLevel.info,
          tag: 'DifferentTag',
          message: 'Message 3',
        ),
      ];

      for (final entry in entries) {
        writer.write(entry);
      }
      await writer.flush();

      final files = await tempDir.list().toList();
      final readEntries = await reader.readBlock(files.first as File);

      expect(readEntries[0].tag, 'SameTag');
      expect(readEntries[1].tag, 'SameTag');
      expect(readEntries[2].tag, 'DifferentTag');
    });

    test('should handle large blocks', () async {
      final entries = List.generate(
        1000,
        (i) => LogEntry(
          timestamp: DateTime(2026, 1, 18, 12, 0).add(Duration(seconds: i)),
          level: LogLevel.values[i % LogLevel.values.length],
          tag: 'Tag${i % 10}',
          message: 'Message $i with some content',
        ),
      );

      for (final entry in entries) {
        writer.write(entry);
      }
      await writer.flush();

      final files = await tempDir.list().toList();
      final readEntries = await reader.readBlock(files.first as File);

      expect(readEntries.length, entries.length);
      for (var i = 0; i < entries.length; i++) {
        expect(readEntries[i], entries[i]);
      }
    });

    test('should read multiple blocks', () async {
      // Write first block
      for (var i = 0; i < 5; i++) {
        writer.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 18, 8, i),
            level: LogLevel.info,
            tag: 'Block1',
            message: 'Message $i',
          ),
        );
      }
      await writer.flush();

      // Write second block
      for (var i = 0; i < 5; i++) {
        writer.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 18, 12, i),
            level: LogLevel.info,
            tag: 'Block2',
            message: 'Message $i',
          ),
        );
      }
      await writer.flush();

      final files = await tempDir.list().toList();
      expect(files.length, 2);

      final allEntries = await reader.readBlocks(
        files.map((f) => f as File).toList(),
      );

      expect(allEntries.length, 10);

      // Should be sorted by timestamp
      for (var i = 0; i < allEntries.length - 1; i++) {
        expect(
          allEntries[i].timestamp.isBefore(allEntries[i + 1].timestamp) ||
              allEntries[i].timestamp.isAtSameMomentAs(
                    allEntries[i + 1].timestamp,
                  ),
          isTrue,
        );
      }
    });

    test('should handle special characters in messages', () async {
      final entries = [
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 12, 0),
          level: LogLevel.info,
          tag: 'Test',
          message: 'Message with "quotes"',
        ),
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 12, 1),
          level: LogLevel.info,
          tag: 'Test',
          message: 'Message with\nnewlines',
        ),
        LogEntry(
          timestamp: DateTime(2026, 1, 18, 12, 2),
          level: LogLevel.info,
          tag: 'Test',
          message: 'Message with émojis 🎉🔥',
        ),
      ];

      for (final entry in entries) {
        writer.write(entry);
      }
      await writer.flush();

      final files = await tempDir.list().toList();
      final readEntries = await reader.readBlock(files.first as File);

      expect(readEntries.length, entries.length);
      for (var i = 0; i < entries.length; i++) {
        expect(readEntries[i].message, entries[i].message);
      }
    });

    test('should handle empty messages', () async {
      final entry = LogEntry(
        timestamp: DateTime(2026, 1, 18, 12, 0),
        level: LogLevel.info,
        tag: 'Test',
        message: '',
      );

      writer.write(entry);
      await writer.flush();

      final files = await tempDir.list().toList();
      final readEntries = await reader.readBlock(files.first as File);

      expect(readEntries.first.message, '');
    });

    test('should preserve timestamp precision', () async {
      final timestamp = DateTime.now();
      final entry = LogEntry(
        timestamp: timestamp,
        level: LogLevel.info,
        tag: 'Test',
        message: 'Test',
      );

      writer.write(entry);
      await writer.flush();

      final files = await tempDir.list().toList();
      final readEntries = await reader.readBlock(files.first as File);

      expect(
        readEntries.first.timestamp.millisecondsSinceEpoch,
        timestamp.millisecondsSinceEpoch,
      );
    });
  });
}
