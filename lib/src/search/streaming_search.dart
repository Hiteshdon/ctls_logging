import 'dart:async';
import 'dart:io';

import 'package:ctls_logging/src/models/log_entry.dart';
import 'package:ctls_logging/src/ctls_reader.dart';
import 'package:ctls_logging/src/search/search_criteria.dart';

/// Delivers search results progressively as a stream for real-time updates.
///
/// [StreamingSearch] returns results as they're found instead of waiting for
/// all files to be processed, enabling live UI updates and improved perceived
/// performance. Perfect for large result sets or when you want to show results
/// immediately.
///
/// ## When to Use
///
/// Use streaming search when:
/// - You have many results and want to show them progressively
/// - Real-time UI updates are important (e.g., log viewer)
/// - You want better perceived performance
/// - You may not need all results (can stop early)
///
/// ## Usage Example
///
/// ```dart
/// import 'dart:io';
/// import 'package:ctls_logging/ctls_logging.dart';
///
/// final streamingSearch = StreamingSearch();
/// final blockFiles = Directory('/path/to/logs')
///     .listSync()
///     .whereType<File>()
///     .where((f) => f.path.endsWith('.ctls'))
///     .toList();
///
/// final criteria = SearchCriteria(levels: {LogLevel.error});
///
/// // Stream results as they're found
/// await for (final entry in streamingSearch.searchStream(blockFiles, criteria)) {
///   print('Found: ${entry.timestamp} - ${entry.message}');
///   // Update UI here - don't wait for all results!
/// }
/// ```
///
/// See also:
/// - [CTLSReader.search] for standard batch search
/// - [ParallelSearch] for parallel processing
class StreamingSearch {
  final CTLSReader _reader = CTLSReader();

  /// Streams log entries as they're found, one file at a time.
  ///
  /// Results are emitted immediately as each file is processed, allowing
  /// UI updates before all files are searched. Results are NOT sorted by
  /// timestamp - they're in file processing order.
  ///
  /// ## Usage Example
  ///
  /// ```dart
  /// final stream = streamingSearch.searchStream(blockFiles, criteria);
  ///
  /// // Process results as they arrive
  /// await for (final entry in stream) {
  ///   print('${entry.level}: ${entry.message}');
  ///   // Update UI immediately
  /// }
  /// ```
  ///
  /// Automatically stops when [SearchCriteria.limit] is reached.
  Stream<LogEntry> searchStream(
    List<File> blockFiles,
    SearchCriteria criteria,
  ) async* {
    if (blockFiles.isEmpty) {
      return;
    }

    var count = 0;

    for (final file in blockFiles) {
      final entries = await _reader.searchBlock(file, criteria);

      for (final entry in entries) {
        yield entry;
        count++;

        // Stop if limit reached
        if (criteria.limit != null && count >= criteria.limit!) {
          return;
        }
      }
    }
  }

  /// Streams results sorted by timestamp (chronological order).
  ///
  /// Collects all results first, sorts them by timestamp, then streams them
  /// in chronological order. Use this when you need results in time order
  /// but still want streaming delivery.
  ///
  /// **Note:** This method buffers all results before streaming, so there's
  /// a delay before the first result. For immediate streaming without sorting,
  /// use [searchStream].
  ///
  /// Example:
  /// ```dart
  /// // Get results in chronological order
  /// await for (final entry in streamingSearch.searchStreamSorted(blockFiles, criteria)) {
  ///   print('${entry.timestamp}: ${entry.message}');
  /// }
  /// ```
  Stream<LogEntry> searchStreamSorted(
    List<File> blockFiles,
    SearchCriteria criteria,
  ) async* {
    // Collect all results first
    final allEntries = <LogEntry>[];

    await for (final entry in searchStream(blockFiles, criteria)) {
      allEntries.add(entry);
    }

    // Sort by timestamp
    allEntries.sort((a, b) => a.timestamp.compareTo(b.timestamp));

    // Stream sorted results
    for (final entry in allEntries) {
      yield entry;
    }
  }

  /// Streams results in batches with partial sorting.
  ///
  /// Processes files in batches, sorts each batch, then streams results.
  /// Good balance between immediate feedback and chronological accuracy.
  /// Results are sorted within each batch but not globally.
  ///
  /// The [batchSize] parameter controls how many files are processed before
  /// results are streamed. Larger batches improve sort accuracy but delay
  /// first result. Default is 10 files per batch.
  ///
  /// ## Usage Example
  ///
  /// ```dart
  /// // Process 5 files at a time
  /// final stream = streamingSearch.searchStreamBatched(
  ///   blockFiles,
  ///   criteria,
  ///   batchSize: 5,
  /// );
  ///
  /// await for (final entry in stream) {
  ///   print(entry.message);
  ///   // Results are sorted within each 5-file batch
  /// }
  /// ```
  ///
  /// Best for: Large file sets where you want partial sorting and progressive updates.
  Stream<LogEntry> searchStreamBatched(
    List<File> blockFiles,
    SearchCriteria criteria, {
    int batchSize = 10,
  }) async* {
    if (blockFiles.isEmpty) {
      return;
    }

    var totalCount = 0;

    for (var i = 0; i < blockFiles.length; i += batchSize) {
      final end = (i + batchSize < blockFiles.length)
          ? i + batchSize
          : blockFiles.length;
      final batch = blockFiles.sublist(i, end);

      // Process batch
      final batchEntries = <LogEntry>[];
      for (final file in batch) {
        final entries = await _reader.searchBlock(file, criteria);
        batchEntries.addAll(entries);
      }

      // Sort batch results
      batchEntries.sort((a, b) => a.timestamp.compareTo(b.timestamp));

      // Stream batch
      for (final entry in batchEntries) {
        yield entry;
        totalCount++;

        // Stop if limit reached
        if (criteria.limit != null && totalCount >= criteria.limit!) {
          return;
        }
      }
    }
  }

  /// Converts a stream of log entries to a list.
  ///
  /// Helper method for testing and cases where you need all results in a list.
  /// Collects all stream items into memory.
  ///
  /// Example:
  /// ```dart
  /// final stream = streamingSearch.searchStream(blockFiles, criteria);
  /// final list = await streamingSearch.streamToList(stream);
  /// print('Total results: ${list.length}');
  /// ```
  Future<List<LogEntry>> streamToList(Stream<LogEntry> stream) async {
    final results = <LogEntry>[];
    await for (final entry in stream) {
      results.add(entry);
    }
    return results;
  }
}
