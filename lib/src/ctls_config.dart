import 'package:path/path.dart' as path;

/// Configuration settings for the CTLS logging system.
///
/// [CTLSConfig] controls how logs are stored, when they're flushed to disk,
/// and how long they're retained. Create one config and reuse it across
/// multiple [CTLSWriter] instances if needed.
///
/// ## Usage Example
///
/// ```dart
/// // Basic configuration
/// final config = CTLSConfig(
///   logDirectory: '/path/to/logs',
/// );
///
/// // Configuration with custom settings
/// final customConfig = CTLSConfig(
///   logDirectory: '/path/to/logs',
///   retentionDays: 7,           // Keep logs for 1 week only
///   bufferCapacity: 5000,       // Flush after 5000 entries
///   flushInterval: Duration(minutes: 5),  // Or flush every 5 minutes
/// );
///
/// // Use with path_provider for mobile apps
/// import 'package:path_provider/path_provider.dart';
///
/// final appDir = await getApplicationDocumentsDirectory();
/// final config = CTLSConfig.defaultConfig(appDir.path);
/// ```
///
/// See also:
/// - [CTLSWriter] for writing logs with this configuration
/// - [CTLSReader] for reading logs from the configured directory
class CTLSConfig {
  /// The directory path where log block files (.ctls) are stored.
  ///
  /// This directory will be created automatically if it doesn't exist.
  /// All log files will be written to this location.
  ///
  /// Example: '/data/user/0/com.example.app/logs'
  final String logDirectory;

  /// Number of days to retain log files before automatic deletion.
  ///
  /// Set to 0 to disable automatic log rotation (logs will never be deleted).
  /// Default is 30 days.
  ///
  /// Rotation runs automatically during [CTLSWriter.flush], deleting files
  /// whose modification date is older than this many days.
  ///
  /// Example values:
  /// - 7 for one week retention
  /// - 30 for one month retention (default)
  /// - 90 for three months retention
  /// - 0 to keep logs forever
  final int retentionDays;

  /// Maximum number of log entries to buffer in memory before auto-flush.
  ///
  /// When this limit is reached, logs are automatically written to disk.
  /// Default is 10,000 entries.
  ///
  /// Larger values use more memory but flush less frequently. Smaller values
  /// use less memory but flush more often.
  ///
  /// Recommended values:
  /// - 1000 for low-memory devices
  /// - 10000 for typical apps (default)
  /// - 50000 for high-throughput logging
  final int bufferCapacity;

  /// Time interval for automatic periodic flushing.
  ///
  /// Logs are flushed to disk after this duration, even if the buffer
  /// isn't full. Default is 15 minutes.
  ///
  /// Shorter intervals ensure logs are persisted quickly but may impact
  /// performance. Longer intervals reduce disk writes but risk losing
  /// more logs if the app crashes.
  ///
  /// Recommended values:
  /// - Duration(minutes: 1) for critical logging
  /// - Duration(minutes: 15) for typical apps (default)
  /// - Duration(hours: 1) for low-priority logging
  final Duration flushInterval;

  /// Creates a new CTLS configuration.
  ///
  /// The [logDirectory] is required and must be a valid path. All other
  /// parameters have sensible defaults.
  ///
  /// Example:
  /// ```dart
  /// final config = CTLSConfig(
  ///   logDirectory: '/var/log/myapp',
  ///   retentionDays: 14,
  ///   bufferCapacity: 5000,
  /// );
  /// ```
  const CTLSConfig({
    required this.logDirectory,
    this.retentionDays = 30,
    this.bufferCapacity = 10000,
    this.flushInterval = const Duration(minutes: 15),
  });

  /// Creates a default configuration using the application's data directory.
  ///
  /// This is a convenience factory that creates a 'logs' subdirectory in
  /// the given app data directory and uses all default settings.
  ///
  /// Perfect for mobile apps using `path_provider`:
  ///
  /// ```dart
  /// import 'package:path_provider/path_provider.dart';
  ///
  /// final appDir = await getApplicationDocumentsDirectory();
  /// final config = CTLSConfig.defaultConfig(appDir.path);
  /// // Log directory will be: /data/user/0/com.example.app/documents/logs
  /// ```
  factory CTLSConfig.defaultConfig(String appDataDir) {
    return CTLSConfig(logDirectory: path.join(appDataDir, 'logs'));
  }
}
