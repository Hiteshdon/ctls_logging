import 'package:ctls_logging/src/models/log_entry.dart';

/// Defines search filters for querying log entries.
///
/// [SearchCriteria] allows you to filter logs by severity level, component tag,
/// message content, and time range. All filters are optional and can be combined.
///
/// ## Usage Examples
///
/// ```dart
/// // Find all errors in the last hour
/// final criteria = SearchCriteria(
///   levels: {LogLevel.error, LogLevel.critical},
///   startTime: DateTime.now().subtract(Duration(hours: 1)),
/// );
///
/// // Find network-related warnings
/// final networkWarnings = SearchCriteria(
///   levels: {LogLevel.warning},
///   tags: {'Network'},
/// );
///
/// // Search for timeout errors
/// final timeouts = SearchCriteria(
///   messageContains: 'timeout',
///   levels: {LogLevel.error},
/// );
///
/// // Get last 100 logs from today
/// final today = SearchCriteria(
///   startTime: DateTime.now().copyWith(hour: 0, minute: 0, second: 0),
///   limit: 100,
/// );
///
/// // Match all logs (no filters)
/// final all = SearchCriteria.all();
/// ```
///
/// See also:
/// - [CTLSReader.search] for executing searches
/// - [LogEntry] for the structure of returned results
/// - [LogLevel] for available severity levels
class SearchCriteria {
  /// Filter by one or more log severity levels.
  ///
  /// If empty, logs of all severity levels are included.
  /// If specified, only logs matching one of these levels are returned.
  ///
  /// Example:
  /// ```dart
  /// // Only errors and critical logs
  /// levels: {LogLevel.error, LogLevel.critical}
  ///
  /// // All levels (default)
  /// levels: {}
  /// ```
  final Set<LogLevel> levels;

  /// Filter by one or more component tags.
  ///
  /// If empty, logs from all components are included.
  /// If specified, only logs with one of these tags are returned.
  ///
  /// Tags are case-sensitive and must match exactly.
  ///
  /// Example:
  /// ```dart
  /// // Only Auth and Database logs
  /// tags: {'Auth', 'Database'}
  ///
  /// // All tags (default)
  /// tags: {}
  /// ```
  final Set<String> tags;

  /// Filter by text content in log messages.
  ///
  /// If null or empty, no message filtering is applied.
  /// If specified, only logs whose message contains this text are returned.
  ///
  /// Search is case-insensitive and supports partial matching.
  ///
  /// Example:
  /// ```dart
  /// // Find logs mentioning "timeout"
  /// messageContains: 'timeout'
  ///
  /// // Find logs with "user 123"
  /// messageContains: 'user 123'
  ///
  /// // No message filtering (default)
  /// messageContains: null
  /// ```
  final String? messageContains;

  /// Filter by start of time range (inclusive).
  ///
  /// If null, no lower time bound is applied (includes all older logs).
  /// If specified, only logs at or after this time are returned.
  ///
  /// Example:
  /// ```dart
  /// // Logs from last 24 hours
  /// startTime: DateTime.now().subtract(Duration(hours: 24))
  ///
  /// // Logs from specific date
  /// startTime: DateTime(2026, 1, 1)
  ///
  /// // No start time limit (default)
  /// startTime: null
  /// ```
  final DateTime? startTime;

  /// Filter by end of time range (inclusive).
  ///
  /// If null, no upper time bound is applied (includes all newer logs).
  /// If specified, only logs at or before this time are returned.
  ///
  /// Example:
  /// ```dart
  /// // Logs up to now
  /// endTime: DateTime.now()
  ///
  /// // Logs before specific date
  /// endTime: DateTime(2026, 1, 31)
  ///
  /// // No end time limit (default)
  /// endTime: null
  /// ```
  final DateTime? endTime;

  /// Maximum number of results to return.
  ///
  /// If null, all matching logs are returned (use with caution on large datasets).
  /// If specified, at most this many results are returned.
  ///
  /// Results are returned in chronological order, so this limits the earliest
  /// matching logs.
  ///
  /// Example:
  /// ```dart
  /// // Get only 100 most recent matches
  /// limit: 100
  ///
  /// // Return all matches (default)
  /// limit: null
  /// ```
  final int? limit;

  /// Creates search criteria with the specified filters.
  ///
  /// All parameters are optional. An empty criteria matches all logs.
  ///
  /// Example:
  /// ```dart
  /// final criteria = SearchCriteria(
  ///   levels: {LogLevel.error},
  ///   startTime: DateTime.now().subtract(Duration(hours: 1)),
  ///   limit: 50,
  /// );
  /// ```
  const SearchCriteria({
    this.levels = const {},
    this.tags = const {},
    this.messageContains,
    this.startTime,
    this.endTime,
    this.limit,
  });

  /// Creates criteria that matches all log entries without any filters.
  ///
  /// Equivalent to `SearchCriteria()` with no parameters.
  ///
  /// Example:
  /// ```dart
  /// final allLogs = SearchCriteria.all();
  /// ```
  const SearchCriteria.all() : this();

  /// Tests whether a log entry matches this search criteria.
  ///
  /// Returns `true` if the entry satisfies all specified filters,
  /// `false` otherwise.
  ///
  /// Used internally by search implementations to filter results.
  ///
  /// Example:
  /// ```dart
  /// final criteria = SearchCriteria(levels: {LogLevel.error});
  /// final entry = LogEntry(
  ///   timestamp: DateTime.now(),
  ///   level: LogLevel.error,
  ///   tag: 'App',
  ///   message: 'Test',
  /// );
  /// print(criteria.matches(entry));  // true
  /// ```
  bool matches(LogEntry entry) {
    // Check level filter
    if (levels.isNotEmpty && !levels.contains(entry.level)) {
      return false;
    }

    // Check tag filter
    if (tags.isNotEmpty && !tags.contains(entry.tag)) {
      return false;
    }

    // Check message text filter
    if (messageContains != null && messageContains!.isNotEmpty) {
      if (!entry.message.toLowerCase().contains(
            messageContains!.toLowerCase(),
          )) {
        return false;
      }
    }

    // Check time range filter
    if (startTime != null && entry.timestamp.isBefore(startTime!)) {
      return false;
    }

    if (endTime != null && entry.timestamp.isAfter(endTime!)) {
      return false;
    }

    return true;
  }

  /// Returns `true` if this criteria has no filters and would match all logs.
  ///
  /// A criteria matches all logs when no filters are specified (all fields
  /// are empty or null).
  ///
  /// This is useful for optimization - if criteria matches all logs, you can
  /// skip filtering entirely.
  ///
  /// Example:
  /// ```dart
  /// final criteria = SearchCriteria();
  /// print(criteria.matchesAll);  // true
  ///
  /// final filtered = SearchCriteria(levels: {LogLevel.error});
  /// print(filtered.matchesAll);  // false
  /// ```
  bool get matchesAll {
    return levels.isEmpty &&
        tags.isEmpty &&
        (messageContains == null || messageContains!.isEmpty) &&
        startTime == null &&
        endTime == null;
  }

  @override
  String toString() {
    final parts = <String>[];
    if (levels.isNotEmpty) parts.add('levels: $levels');
    if (tags.isNotEmpty) parts.add('tags: $tags');
    if (messageContains != null) parts.add('message: "$messageContains"');
    if (startTime != null) parts.add('start: $startTime');
    if (endTime != null) parts.add('end: $endTime');
    if (limit != null) parts.add('limit: $limit');

    return parts.isEmpty
        ? 'SearchCriteria.all'
        : 'SearchCriteria(${parts.join(", ")})';
  }
}
