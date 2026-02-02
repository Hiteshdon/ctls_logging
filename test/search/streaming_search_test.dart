import 'dart:io';
import 'package:test/test.dart';
import 'package:ctls_logging/ctls_logging.dart';

void main() {
  group('StreamingSearch', () {
    late Directory tempDir;
    late StreamingSearch streamingSearch;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('streaming_search_test');
      streamingSearch = StreamingSearch();
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    group('searchStream', () {
      test('should stream empty results', () async {
        final stream = streamingSearch.searchStream(
          [],
          const SearchCriteria.all(),
        );

        final results = await streamingSearch.streamToList(stream);
        expect(results, isEmpty);
      });

      test('should stream single file results', () async {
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

        final files = tempDir.listSync().whereType<File>().toList();
        final stream = streamingSearch.searchStream(
          files,
          const SearchCriteria.all(),
        );

        final results = await streamingSearch.streamToList(stream);
        expect(results, hasLength(1));
        expect(results[0].message, 'Test message');
      });

      test('should stream multiple entries progressively', () async {
        final config = CTLSConfig(logDirectory: tempDir.path);
        final writer = CTLSWriter(config: config);

        for (var i = 0; i < 5; i++) {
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
        final stream = streamingSearch.searchStream(
          files,
          const SearchCriteria.all(),
        );

        final results = <LogEntry>[];
        await for (final entry in stream) {
          results.add(entry);
        }

        expect(results, hasLength(5));
      });

      test('should respect limit', () async {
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
        final stream = streamingSearch.searchStream(
          files,
          const SearchCriteria(limit: 5),
        );

        final results = await streamingSearch.streamToList(stream);
        expect(results, hasLength(5));
      });

      test('should filter while streaming', () async {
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
        writer.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 19, 12, 2, 0),
            level: LogLevel.info,
            tag: 'Test',
            message: 'Another info',
          ),
        );

        await writer.flush();

        final files = tempDir.listSync().whereType<File>().toList();
        final stream = streamingSearch.searchStream(
          files,
          SearchCriteria(levels: {LogLevel.error}),
        );

        final results = await streamingSearch.streamToList(stream);
        expect(results, hasLength(1));
        expect(results[0].level, LogLevel.error);
      });
    });

    group('searchStreamSorted', () {
      test('should stream results in chronological order', () async {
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

        // Create second block with earlier timestamp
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
        final stream = streamingSearch.searchStreamSorted(
          files,
          const SearchCriteria.all(),
        );

        final results = await streamingSearch.streamToList(stream);

        expect(results.length, greaterThanOrEqualTo(3));
        expect(results.first.message, 'First');
        expect(results.last.message, 'Third');
      });
    });

    group('searchStreamBatched', () {
      test('should stream in batches', () async {
        final config = CTLSConfig(logDirectory: tempDir.path);
        final writer = CTLSWriter(config: config);

        for (var i = 0; i < 5; i++) {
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
        final stream = streamingSearch.searchStreamBatched(
          files,
          const SearchCriteria.all(),
          batchSize: 2,
        );

        final results = await streamingSearch.streamToList(stream);
        expect(results, hasLength(5));
      });

      test('should respect limit in batched mode', () async {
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
        final stream = streamingSearch.searchStreamBatched(
          files,
          const SearchCriteria(limit: 5),
          batchSize: 2,
        );

        final results = await streamingSearch.streamToList(stream);
        expect(results, hasLength(5));
      });

      test('should sort within batches', () async {
        final config = CTLSConfig(logDirectory: tempDir.path);
        final writer = CTLSWriter(config: config);

        // Write multiple entries in same block
        writer.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 19, 12, 0, 0),
            level: LogLevel.info,
            tag: 'Test',
            message: 'First',
          ),
        );
        writer.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 19, 12, 1, 0),
            level: LogLevel.info,
            tag: 'Test',
            message: 'Second',
          ),
        );
        writer.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 19, 12, 2, 0),
            level: LogLevel.info,
            tag: 'Test',
            message: 'Third',
          ),
        );

        await writer.flush();

        final files = tempDir.listSync().whereType<File>().toList();
        final stream = streamingSearch.searchStreamBatched(
          files,
          const SearchCriteria.all(),
          batchSize: 10,
        );

        final results = await streamingSearch.streamToList(stream);
        expect(results, hasLength(3));
        expect(results[0].message, 'First');
        expect(results[2].message, 'Third');
      });
    });

    group('streamToList helper', () {
      test('should convert stream to list', () async {
        final config = CTLSConfig(logDirectory: tempDir.path);
        final writer = CTLSWriter(config: config);

        writer.write(
          LogEntry(
            timestamp: DateTime(2026, 1, 19, 12, 0, 0),
            level: LogLevel.info,
            tag: 'Test',
            message: 'Test',
          ),
        );

        await writer.flush();

        final files = tempDir.listSync().whereType<File>().toList();
        final stream = streamingSearch.searchStream(
          files,
          const SearchCriteria.all(),
        );

        final results = await streamingSearch.streamToList(stream);
        expect(results, isList);
        expect(results, hasLength(1));
      });
    });
  });
}
