/// Represents a single log entry in the CTLS logging system.
///
/// A [LogEntry] is an immutable record containing all information about a log event.
/// Each entry consists of a timestamp, severity level, component tag, message, and
/// optional metadata.
///
/// ## Usage Example
///
/// ```dart
/// // Create a simple log entry
/// final entry = LogEntry(
///   timestamp: DateTime.now(),
///   level: LogLevel.info,
///   tag: 'Auth',
///   message: 'User login successful',
/// );
///
/// // Create a log entry with metadata
/// final errorEntry = LogEntry(
///   timestamp: DateTime.now(),
///   level: LogLevel.error,
///   tag: 'Database',
///   message: 'Connection timeout',
///   metadata: {
///     'userId': '12345',
///     'retryCount': 3,
///     'host': 'db.example.com',
///   },
/// );
/// ```
///
/// See also:
/// - [LogLevel] for available severity levels
/// - [CTLSWriter.write] for writing log entries
class LogEntry {
  /// The exact time when this log entry was created.
  ///
  /// This timestamp is used for chronological ordering and time-range searches.
  final DateTime timestamp;

  /// The severity level of this log entry.
  ///
  /// Used to filter logs by importance. Common values:
  /// - [LogLevel.debug] for development information
  /// - [LogLevel.info] for normal operation
  /// - [LogLevel.warning] for potential issues
  /// - [LogLevel.error] for recoverable errors
  /// - [LogLevel.critical] for severe failures
  final LogLevel level;

  /// The component or category that generated this log.
  ///
  /// Tags help organize logs by functional area. Common examples:
  /// - 'Auth' for authentication/authorization
  /// - 'Network' for network requests
  /// - 'Database' for data persistence
  /// - 'UI' for user interface events
  ///
  /// Tags are indexed and searchable for fast filtering.
  final String tag;

  /// The human-readable log message describing the event.
  ///
  /// Keep messages concise but informative. Use [metadata] for
  /// additional structured data.
  final String message;

  /// Optional structured data associated with this log entry.
  ///
  /// Use metadata to store additional context like user IDs, request IDs,
  /// stack traces, or any other relevant information. This data is stored
  /// separately from the message for efficient querying.
  ///
  /// Example:
  /// ```dart
  /// metadata: {
  ///   'userId': '12345',
  ///   'requestId': 'abc-def-123',
  ///   'duration': 1234,  // milliseconds
  /// }
  /// ```
  final Map<String, dynamic>? metadata;

  /// Creates a new immutable log entry.
  ///
  /// All parameters except [metadata] are required. The entry cannot be
  /// modified after creation.
  ///
  /// Example:
  /// ```dart
  /// final entry = LogEntry(
  ///   timestamp: DateTime.now(),
  ///   level: LogLevel.info,
  ///   tag: 'MyApp',
  ///   message: 'Application started',
  /// );
  /// ```
  const LogEntry({
    required this.timestamp,
    required this.level,
    required this.tag,
    required this.message,
    this.metadata,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LogEntry &&
          runtimeType == other.runtimeType &&
          timestamp == other.timestamp &&
          level == other.level &&
          tag == other.tag &&
          message == other.message;

  @override
  int get hashCode =>
      timestamp.hashCode ^ level.hashCode ^ tag.hashCode ^ message.hashCode;

  @override
  String toString() {
    return 'LogEntry{timestamp: $timestamp, level: $level, tag: $tag, message: $message}';
  }
}

/// Severity levels for log entries, from least to most severe.
///
/// Log levels help filter and prioritize logs based on their importance.
/// Each level has a numeric value for efficient storage and comparison.
///
/// ## Usage Example
///
/// ```dart
/// // Write logs at different severity levels
/// writer.write(LogEntry(
///   timestamp: DateTime.now(),
///   level: LogLevel.debug,
///   tag: 'App',
///   message: 'Loading user preferences',
/// ));
///
/// writer.write(LogEntry(
///   timestamp: DateTime.now(),
///   level: LogLevel.error,
///   tag: 'Network',
///   message: 'Failed to connect to server',
/// ));
///
/// // Search for specific log levels
/// final criteria = SearchCriteria(
///   levels: {LogLevel.error, LogLevel.critical},
/// );
/// ```
///
/// See also:
/// - [LogEntry] for creating log entries
/// - [SearchCriteria] for filtering by log level
enum LogLevel {
  /// Debug-level logs for detailed diagnostic information.
  ///
  /// Use for verbose logging during development. These logs are typically
  /// disabled in production.
  ///
  /// Example: "User preferences loaded: {...}"
  debug(0),

  /// Informational logs for normal application operations.
  ///
  /// Use for tracking the flow of the application and recording
  /// significant events.
  ///
  /// Example: "User logged in", "Payment processed"
  info(1),

  /// Warning logs for potentially harmful situations.
  ///
  /// Use when something unexpected happened, but the application
  /// can continue normally.
  ///
  /// Example: "Disk space low", "API rate limit approaching"
  warning(2),

  /// Error logs for failures that don't crash the application.
  ///
  /// Use when an operation failed but the application can recover
  /// or continue with reduced functionality.
  ///
  /// Example: "Failed to save preferences", "Network request timeout"
  error(3),

  /// Critical logs for severe errors or crashes.
  ///
  /// Use for failures that may cause data loss or require immediate
  /// attention. These typically indicate bugs or serious issues.
  ///
  /// Example: "Database corruption detected", "Out of memory"
  critical(4);

  /// Numeric value used for storage and comparison.
  ///
  /// Lower values indicate less severity. Used internally for efficient
  /// storage in columnar format.
  final int value;

  const LogLevel(this.value);

  /// Converts a numeric value back to a [LogLevel].
  ///
  /// Used when reading log levels from storage.
  ///
  /// Throws [ArgumentError] if the value doesn't correspond to a valid level.
  ///
  /// Example:
  /// ```dart
  /// final level = LogLevel.fromValue(3);  // Returns LogLevel.error
  /// ```
  static LogLevel fromValue(int value) {
    return LogLevel.values.firstWhere(
      (level) => level.value == value,
      orElse: () => throw ArgumentError('Invalid LogLevel value: $value'),
    );
  }
}
