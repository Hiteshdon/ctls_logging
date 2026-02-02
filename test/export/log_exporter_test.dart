import 'dart:io';
import 'dart:convert';
import 'package:test/test.dart';
import 'package:ctls_logging/ctls_logging.dart';

void main() {
  group('LogExporter', () {
    late LogExporter exporter;
    late Directory tempDir;
    late List<File> testBlockFiles;

    setUp(() async {
      exporter = LogExporter();
      tempDir = await Directory.systemTemp.createTemp('log_exporter_test');

      // Create test data
      final writer = CTLSWriter(
        config: CTLSConfig(
          logDirectory: tempDir.path,
          bufferCapacity: 10,
        ),
      );

      // Write diverse test logs
      final testEntries = [
        LogEntry(
          timestamp: DateTime(2026, 1, 20, 10, 0, 0),
          level: LogLevel.info,
          tag: 'App',
          message: 'Application started',
        ),
        LogEntry(
          timestamp: DateTime(2026, 1, 20, 10, 5, 0),
          level: LogLevel.warning,
          tag: 'Auth',
          message: 'Login attempt failed',
        ),
        LogEntry(
          timestamp: DateTime(2026, 1, 20, 10, 10, 0),
          level: LogLevel.error,
          tag: 'Database',
          message: 'Connection timeout',
        ),
        LogEntry(
          timestamp: DateTime(2026, 1, 20, 10, 15, 0),
          level: LogLevel.debug,
          tag: 'Network',
          message: 'Request completed',
        ),
        LogEntry(
          timestamp: DateTime(2026, 1, 20, 10, 20, 0),
          level: LogLevel.critical,
          tag: 'System',
          message: 'Out of memory',
        ),
      ];

      for (final entry in testEntries) {
        writer.write(entry);
      }
      await writer.flush();

      testBlockFiles = await tempDir
          .list()
          .where((entity) => entity is File && entity.path.endsWith('.ctls'))
          .cast<File>()
          .toList();
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    group('Text Export', () {
      test('should export to text format with all fields', () async {
        final output = await exporter.exportToString(
          testBlockFiles,
          ExportOptions.txt(),
        );

        expect(output, contains('[INFO]'));
        expect(output, contains('[WARNING]'));
        expect(output, contains('[ERROR]'));
        expect(output, contains('[DEBUG]'));
        expect(output, contains('[CRITICAL]'));
        expect(output, contains('[App]'));
        expect(output, contains('[Auth]'));
        expect(output, contains('Application started'));
        expect(output, contains('Login attempt failed'));
      });

      test('should export text without timestamps', () async {
        final output = await exporter.exportToString(
          testBlockFiles,
          const ExportOptions(
            format: ExportFormat.txt,
            includeTimestamp: false,
          ),
        );

        expect(output, isNot(contains('2026-01-20')));
        expect(output, contains('[INFO]'));
        expect(output, contains('Application started'));
      });

      test('should export text without levels', () async {
        final output = await exporter.exportToString(
          testBlockFiles,
          const ExportOptions(
            format: ExportFormat.txt,
            includeLevel: false,
          ),
        );

        expect(output, isNot(contains('[INFO]')));
        expect(output, isNot(contains('[ERROR]')));
        expect(output, contains('Application started'));
      });

      test('should export text without tags', () async {
        final output = await exporter.exportToString(
          testBlockFiles,
          const ExportOptions(
            format: ExportFormat.txt,
            includeTag: false,
          ),
        );

        expect(output, isNot(contains('[App]')));
        expect(output, isNot(contains('[Auth]')));
        expect(output, contains('Application started'));
      });

      test('should export text with only messages', () async {
        final output = await exporter.exportToString(
          testBlockFiles,
          const ExportOptions(
            format: ExportFormat.txt,
            includeTimestamp: false,
            includeLevel: false,
            includeTag: false,
          ),
        );

        expect(
            output,
            'Application started\n'
            'Login attempt failed\n'
            'Connection timeout\n'
            'Request completed\n'
            'Out of memory\n');
      });
    });

    group('JSON Export', () {
      test('should export to JSON format', () async {
        final output = await exporter.exportToString(
          testBlockFiles,
          ExportOptions.json(),
        );

        final parsed = jsonDecode(output) as List;
        expect(parsed.length, 5);

        final first = parsed[0] as Map<String, dynamic>;
        expect(first['timestamp'], contains('2026-01-20'));
        expect(first['level'], 'info');
        expect(first['tag'], 'App');
        expect(first['message'], 'Application started');
      });

      test('should export JSON without timestamps', () async {
        final output = await exporter.exportToString(
          testBlockFiles,
          const ExportOptions(
            format: ExportFormat.json,
            includeTimestamp: false,
          ),
        );

        final parsed = jsonDecode(output) as List;
        final first = parsed[0] as Map<String, dynamic>;
        expect(first.containsKey('timestamp'), isFalse);
        expect(first['level'], 'info');
      });

      test('should export compact JSON', () async {
        final output = await exporter.exportToString(
          testBlockFiles,
          ExportOptions.json(pretty: false),
        );

        // Compact JSON has no indentation
        expect(output, isNot(contains('  ')));
        expect(output, startsWith('['));

        final parsed = jsonDecode(output) as List;
        expect(parsed.length, 5);
      });

      test('should export pretty JSON with indentation', () async {
        final output = await exporter.exportToString(
          testBlockFiles,
          ExportOptions.json(pretty: true),
        );

        // Pretty JSON has indentation
        expect(output, contains('  '));
        expect(output, contains('\n'));

        final parsed = jsonDecode(output) as List;
        expect(parsed.length, 5);
      });
    });

    group('CSV Export', () {
      test('should export to CSV format with header', () async {
        final output = await exporter.exportToString(
          testBlockFiles,
          ExportOptions.csv(),
        );

        final lines = output.split('\n');
        expect(lines[0], 'Timestamp,Level,Tag,Message');
        expect(lines[1], contains('info'));
        expect(lines[1], contains('App'));
        expect(lines[1], contains('Application started'));
      });

      test('should escape CSV values with commas', () async {
        // Create entry with comma in message
        final writer = CTLSWriter(
          config: CTLSConfig(
            logDirectory: tempDir.path,
            bufferCapacity: 10,
          ),
        );
        writer.write(LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.info,
          tag: 'Test',
          message: 'Message with, comma',
        ));
        await writer.flush();

        final files = await tempDir
            .list()
            .where((entity) => entity is File && entity.path.endsWith('.ctls'))
            .cast<File>()
            .toList();

        final output = await exporter.exportToString(
          files,
          ExportOptions.csv(),
        );

        // CSV should wrap in quotes
        expect(output, contains('"Message with, comma"'));
      });

      test('should escape CSV values with quotes', () async {
        final writer = CTLSWriter(
          config: CTLSConfig(
            logDirectory: tempDir.path,
            bufferCapacity: 10,
          ),
        );
        writer.write(LogEntry(
          timestamp: DateTime.now(),
          level: LogLevel.info,
          tag: 'Test',
          message: 'Message with "quotes"',
        ));
        await writer.flush();

        final files = await tempDir
            .list()
            .where((entity) => entity is File && entity.path.endsWith('.ctls'))
            .cast<File>()
            .toList();

        final output = await exporter.exportToString(
          files,
          ExportOptions.csv(),
        );

        // CSV should escape quotes with double quotes
        expect(output, contains('"Message with ""quotes"""'));
      });

      test('should export CSV without timestamps', () async {
        final output = await exporter.exportToString(
          testBlockFiles,
          const ExportOptions(
            format: ExportFormat.csv,
            includeTimestamp: false,
          ),
        );

        final lines = output.split('\n');
        expect(lines[0], 'Level,Tag,Message');
        expect(lines[1], isNot(contains('2026-01-20')));
      });
    });

    group('File Export', () {
      test('should export to file', () async {
        final outputFile = File('${tempDir.path}/export.txt');

        await exporter.exportToFile(
          testBlockFiles,
          outputFile,
          ExportOptions.txt(),
        );

        expect(await outputFile.exists(), isTrue);
        final content = await outputFile.readAsString();
        expect(content, contains('Application started'));
      });

      test('should export JSON to file', () async {
        final outputFile = File('${tempDir.path}/export.json');

        await exporter.exportToFile(
          testBlockFiles,
          outputFile,
          ExportOptions.json(),
        );

        expect(await outputFile.exists(), isTrue);
        final content = await outputFile.readAsString();
        final parsed = jsonDecode(content) as List;
        expect(parsed.length, 5);
      });

      test('should export CSV to file', () async {
        final outputFile = File('${tempDir.path}/export.csv');

        await exporter.exportToFile(
          testBlockFiles,
          outputFile,
          ExportOptions.csv(),
        );

        expect(await outputFile.exists(), isTrue);
        final content = await outputFile.readAsString();
        expect(content, startsWith('Timestamp,Level,Tag,Message'));
      });
    });

    group('Size Estimation', () {
      test('should estimate export size for text', () async {
        final size = await exporter.estimateExportSize(
          testBlockFiles,
          ExportFormat.txt,
        );

        expect(size, greaterThan(0));
        expect(size, 5 * 100); // 5 entries * 100 bytes estimate
      });

      test('should estimate export size for JSON', () async {
        final size = await exporter.estimateExportSize(
          testBlockFiles,
          ExportFormat.json,
        );

        expect(size, greaterThan(0));
        expect(size, 5 * 150); // 5 entries * 150 bytes estimate
      });

      test('should estimate export size for CSV', () async {
        final size = await exporter.estimateExportSize(
          testBlockFiles,
          ExportFormat.csv,
        );

        expect(size, greaterThan(0));
        expect(size, 5 * 80); // 5 entries * 80 bytes estimate
      });

      test('should return 0 for empty block files', () async {
        final emptyDir = await Directory.systemTemp.createTemp('empty');
        final size = await exporter.estimateExportSize([], ExportFormat.txt);

        expect(size, 0);

        await emptyDir.delete(recursive: true);
      });
    });

    group('Edge Cases', () {
      test('should handle empty block files', () async {
        final output = await exporter.exportToString(
          [],
          ExportOptions.txt(),
        );

        expect(output, isEmpty);
      });

      test('should handle all formats with minimal options', () async {
        final options = const ExportOptions(
          format: ExportFormat.txt,
          includeTimestamp: false,
          includeLevel: false,
          includeTag: false,
        );

        final output = await exporter.exportToString(testBlockFiles, options);
        expect(output, isNotEmpty);
      });

      test('should preserve entry order', () async {
        final output = await exporter.exportToString(
          testBlockFiles,
          ExportOptions.txt(),
        );

        final lines = output.split('\n').where((l) => l.isNotEmpty).toList();
        expect(lines[0], contains('Application started'));
        expect(lines[1], contains('Login attempt failed'));
        expect(lines[2], contains('Connection timeout'));
        expect(lines[3], contains('Request completed'));
        expect(lines[4], contains('Out of memory'));
      });
    });
  });
}
