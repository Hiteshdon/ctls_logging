import 'dart:io';
import 'package:test/test.dart';
import 'package:ctls_logging/ctls_logging.dart';

void main() {
  group('ParallelSearch', () {
    late Directory tempDir;
    late ParallelSearch parallelSearch;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('parallel_search_test');
      parallelSearch = const ParallelSearch(maxConcurrency: 2);
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    group('basic search', () {
      test('should search empty file list', () async {
        final results = await parallelSearch.search(
          [],
          const SearchCriteria.all(),
        );
        expect(results, isEmpty);
      });

      test('should search single file', () async {
        // Create test block
        final config = CTLSConfig(logDirectory: tempDir.path);
        final writer = CTLSWriter(config: config);

        writer.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 19, 12, 0, 0),
            level: LogLevel.info,
            tag: 'Test',
            message: 'Test message',
          ),
        );

        await writer.flush();

        // Find the created block file
        final files = tempDir.listSync().whereType<File>().toList();
        expect(files, hasLength(1));

        // Search
        final results = await parallelSearch.search(
          files,
          const SearchCriteria.all(),
        );

        expect(results, hasLength(1));
        expect(results[0].message, 'Test message');
      });

      test('should search multiple files', () async {
        final config = CTLSConfig(logDirectory: tempDir.path);
        final writer = CTLSWriter(config: config);

        // Create first block (different hour for different filename)
        writer.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 19, 10, 0, 0),
            level: LogLevel.info,
            tag: 'Test',
            message: 'Message 1',
          ),
        );
        await writer.flush();

        // Create second block (5 hours later to ensure different block file)
        writer.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 19, 16, 0, 0),
            level: LogLevel.info,
            tag: 'Test',
            message: 'Message 2',
          ),
        );
        await writer.flush();

        final files = tempDir.listSync().whereType<File>().toList();

        // Search all files (should have at least 1 file with 2 entries)
        final results = await parallelSearch.search(
          files,
          const SearchCriteria.all(),
        );

        expect(results.length, greaterThanOrEqualTo(2));
      });
    });

    group('filtering', () {
      test('should filter by level', () async {
        final config = CTLSConfig(logDirectory: tempDir.path);
        final writer = CTLSWriter(config: config);

        writer.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 19, 12, 0, 0),
            level: LogLevel.info,
            tag: 'Test',
            message: 'Info message',
          ),
        );
        writer.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 19, 12, 1, 0),
            level: LogLevel.error,
            tag: 'Test',
            message: 'Error message',
          ),
        );

        await writer.flush();

        final files = tempDir.listSync().whereType<File>().toList();

        // Search for errors only
        final results = await parallelSearch.search(
          files,
          SearchCriteria(levels: {LogLevel.error}),
        );

        expect(results, hasLength(1));
        expect(results[0].level, LogLevel.error);
      });

      test('should filter by tag', () async {
        final config = CTLSConfig(logDirectory: tempDir.path);
        final writer = CTLSWriter(config: config);

        writer.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 19, 12, 0, 0),
            level: LogLevel.info,
            tag: 'Auth',
            message: 'Auth message',
          ),
        );
        writer.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 19, 12, 1, 0),
            level: LogLevel.info,
            tag: 'Database',
            message: 'DB message',
          ),
        );

        await writer.flush();

        final files = tempDir.listSync().whereType<File>().toList();

        // Search for Auth only
        final results = await parallelSearch.search(
          files,
          const SearchCriteria(tags: {'Auth'}),
        );

        expect(results, hasLength(1));
        expect(results[0].tag, 'Auth');
      });

      test('should filter by message text', () async {
        final config = CTLSConfig(logDirectory: tempDir.path);
        final writer = CTLSWriter(config: config);

        writer.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 19, 12, 0, 0),
            level: LogLevel.info,
            tag: 'Test',
            message: 'User logged in',
          ),
        );
        writer.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 19, 12, 1, 0),
            level: LogLevel.info,
            tag: 'Test',
            message: 'User logged out',
          ),
        );

        await writer.flush();

        final files = tempDir.listSync().whereType<File>().toList();

        // Search for "logged in"
        final results = await parallelSearch.search(
          files,
          const SearchCriteria(messageContains: 'logged in'),
        );

        expect(results, hasLength(1));
        expect(results[0].message, contains('logged in'));
      });
    });

    group('result ordering', () {
      test('should return results sorted by timestamp', () async {
        final config = CTLSConfig(logDirectory: tempDir.path);

        // Create first block with later timestamps
        final writer1 = CTLSWriter(config: config);
        writer1.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 19, 14, 0, 0),
            level: LogLevel.info,
            tag: 'Test',
            message: 'Second',
          ),
        );
        writer1.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 19, 15, 0, 0),
            level: LogLevel.info,
            tag: 'Test',
            message: 'Third',
          ),
        );
        await writer1.flush();

        // Create second block with earlier timestamp (different hour = different file)
        final writer2 = CTLSWriter(config: config);
        writer2.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 19, 10, 0, 0),
            level: LogLevel.info,
            tag: 'Test',
            message: 'First',
          ),
        );
        await writer2.flush();

        final files = tempDir.listSync().whereType<File>().toList();

        final results = await parallelSearch.search(
          files,
          const SearchCriteria.all(),
        );

        expect(results.length, greaterThanOrEqualTo(3));
        // Should be sorted by timestamp
        expect(results.first.message, 'First');
        expect(results.last.message, 'Third');
      });
    });

    group('limit handling', () {
      test('should respect result limit', () async {
        final config = CTLSConfig(logDirectory: tempDir.path);
        final writer = CTLSWriter(config: config);

        for (var i = 0; i < 10; i++) {
          writer.write(
            LogEntry(
              timestamp: DateTime(2026, 1, 19, 12, i, 0),
              level: LogLevel.info,
              tag: 'Test',
              message: 'Message $i',
            ),
          );
        }

        await writer.flush();

        final files = tempDir.listSync().whereType<File>().toList();

        final results = await parallelSearch.search(
          files,
          const SearchCriteria(limit: 5),
        );

        expect(results, hasLength(5));
      });
    });

    group('estimateOptimalConcurrency', () {
      test('should return 1 for single file', () {
        final concurrency = ParallelSearch.estimateOptimalConcurrency(1);
        expect(concurrency, 1);
      });

      test('should return file count for small counts', () {
        expect(ParallelSearch.estimateOptimalConcurrency(2), 2);
        expect(ParallelSearch.estimateOptimalConcurrency(3), 3);
        expect(ParallelSearch.estimateOptimalConcurrency(4), 4);
      });

      test('should cap at core count for large file counts', () {
        final concurrency = ParallelSearch.estimateOptimalConcurrency(100);
        expect(concurrency, lessThanOrEqualTo(4)); // Assuming 4 cores
      });
    });
  });
}
