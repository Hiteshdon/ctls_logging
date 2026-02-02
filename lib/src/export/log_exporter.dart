import 'dart:convert';
import 'dart:io';
import 'package:ctls_logging/src/models/log_entry.dart';
import 'package:ctls_logging/src/ctls_reader.dart';

/// Supported export formats for log entries.
///
/// See also:
/// - [ExportOptions] for configuring export behavior
/// - [LogExporter] for performing exports
enum ExportFormat {
  /// Plain text format for human-readable logs.
  ///
  /// Example output:
  /// ```
  /// 2026-01-29 10:30:45.123 | INFO | Auth | User logged in
  /// 2026-01-29 10:31:12.456 | ERROR | Database | Connection failed
  /// ```
  txt,

  /// JSON format for machine-readable structured data.
  ///
  /// Example output:
  /// ```json
  /// [
  ///   {
  ///     "timestamp": "2026-01-29T10:30:45.123Z",
  ///     "level": "info",
  ///     "tag": "Auth",
  ///     "message": "User logged in"
  ///   }
  /// ]
  /// ```
  json,

  /// CSV format compatible with spreadsheet applications.
  ///
  /// Example output:
  /// ```
  /// timestamp,level,tag,message
  /// 2026-01-29T10:30:45.123Z,info,Auth,User logged in
  /// 2026-01-29T10:31:12.456Z,error,Database,Connection failed
  /// ```
  csv,
}

/// Configuration options for log export.
///
/// Controls which fields are included and how the export is formatted.
///
/// ## Usage Example
///
/// ```dart
/// // Use default options
/// final txtOptions = ExportOptions.txt();
/// final jsonOptions = ExportOptions.json();
/// final csvOptions = ExportOptions.csv();
///
/// // Customize options
/// final customOptions = ExportOptions(
///   format: ExportFormat.txt,
///   includeTimestamp: true,
///   includeLevel: true,
///   includeTag: false,  // Skip tags
/// );
/// ```
class ExportOptions {
  /// The output format for the export.
  final ExportFormat format;

  /// Whether to include timestamps in the output.
  ///
  /// Default: `true`
  final bool includeTimestamp;

  /// Whether to include log level information.
  ///
  /// Default: `true`
  final bool includeLevel;

  /// Whether to include tag/component information.
  ///
  /// Default: `true`
  final bool includeTag;

  /// Custom date format string (not currently implemented).
  ///
  /// Reserved for future use. Currently timestamps use ISO 8601 format.
  final String? dateFormat;

  /// Whether to pretty-print JSON output with indentation.
  ///
  /// Only applies to [ExportFormat.json]. Default: `true`
  final bool prettyJson;

  /// Creates export options with the specified configuration.
  const ExportOptions({
    required this.format,
    this.includeTimestamp = true,
    this.includeLevel = true,
    this.includeTag = true,
    this.dateFormat,
    this.prettyJson = true,
  });

  /// Creates default options for plain text export.
  ///
  /// Includes all fields with human-readable formatting.
  factory ExportOptions.txt() {
    return const ExportOptions(format: ExportFormat.txt);
  }

  /// Creates default options for JSON export.
  ///
  /// By default, JSON is pretty-printed with indentation.
  /// Set [pretty] to `false` for compact output.
  factory ExportOptions.json({bool pretty = true}) {
    return ExportOptions(format: ExportFormat.json, prettyJson: pretty);
  }

  /// Creates default options for CSV export.
  ///
  /// Includes all fields in spreadsheet-compatible format.
  factory ExportOptions.csv() {
    return const ExportOptions(format: ExportFormat.csv);
  }
}

/// Exports log entries to various text formats (TXT, JSON, CSV).
///
/// [LogExporter] reads CTLS block files and converts them to common formats
/// for sharing, analysis, or importing into other tools.
///
/// ## Usage Example
///
/// ```dart
/// import 'dart:io';
/// import 'package:ctls_logging/ctls_logging.dart';
///
/// final exporter = LogExporter();
///
/// // Get block files
/// final logDir = Directory('/path/to/logs');
/// final blockFiles = logDir
///     .listSync()
///     .whereType<File>()
///     .where((f) => f.path.endsWith('.ctls'))
///     .toList();
///
/// // Export to text
/// final txtContent = await exporter.exportToString(
///   blockFiles,
///   ExportOptions.txt(),
/// );
///
/// // Export to JSON
/// final jsonContent = await exporter.exportToString(
///   blockFiles,
///   ExportOptions.json(pretty: true),
/// );
///
/// // Export to CSV
/// final csvContent = await exporter.exportToString(
///   blockFiles,
///   ExportOptions.csv(),
/// );
///
/// // Save to file
/// await File('logs.json').writeAsString(jsonContent);
/// ```
///
/// See also:
/// - [ExportOptions] for configuring export behavior
/// - [ExportFormat] for available formats
class LogExporter {
  final CTLSReader _reader = CTLSReader();

  /// Exports log entries from block files to a formatted string.
  ///
  /// Reads all entries from the specified block files and formats them
  /// according to the [options]. Returns the complete export as a string
  /// ready to be saved to a file or transmitted.
  ///
  /// ## Usage Example
  ///
  /// ```dart
  /// final exporter = LogExporter();
  ///
  /// // Export last 7 days to JSON
  /// final logs = await exporter.exportToString(
  ///   blockFiles,
  ///   ExportOptions.json(pretty: true),
  /// );
  ///
  /// // Save to file
  /// await File('export.json').writeAsString(logs);
  /// ```
  ///
  /// Returns a formatted string in the specified format.
  Future<String> exportToString(
    List<File> blockFiles,
    ExportOptions options,
  ) async {
    final entries = await _reader.readBlocks(blockFiles);

    switch (options.format) {
      case ExportFormat.txt:
        return _exportToText(entries, options);
      case ExportFormat.json:
        return _exportToJson(entries, options);
      case ExportFormat.csv:
        return _exportToCsv(entries, options);
    }
  }

  /// Exports log entries directly to a file
  Future<void> exportToFile(
    List<File> blockFiles,
    File outputFile,
    ExportOptions options,
  ) async {
    final content = await exportToString(blockFiles, options);
    await outputFile.writeAsString(content);
  }

  /// Exports to plain text format
  String _exportToText(List<LogEntry> entries, ExportOptions options) {
    final buffer = StringBuffer();

    for (final entry in entries) {
      final parts = <String>[];

      if (options.includeTimestamp) {
        final timestamp = _formatTimestamp(entry.timestamp, options.dateFormat);
        parts.add('[$timestamp]');
      }

      if (options.includeLevel) {
        parts.add('[${entry.level.name.toUpperCase()}]');
      }

      if (options.includeTag) {
        parts.add('[${entry.tag}]');
      }

      parts.add(entry.message);

      buffer.writeln(parts.join(' '));
    }

    return buffer.toString();
  }

  /// Exports to JSON format
  String _exportToJson(List<LogEntry> entries, ExportOptions options) {
    final list = entries.map((entry) {
      final map = <String, dynamic>{};

      if (options.includeTimestamp) {
        map['timestamp'] = entry.timestamp.toIso8601String();
      }

      if (options.includeLevel) {
        map['level'] = entry.level.name;
      }

      if (options.includeTag) {
        map['tag'] = entry.tag;
      }

      map['message'] = entry.message;

      if (entry.metadata != null && entry.metadata!.isNotEmpty) {
        map['metadata'] = entry.metadata;
      }

      return map;
    }).toList();

    if (options.prettyJson) {
      const encoder = JsonEncoder.withIndent('  ');
      return encoder.convert(list);
    } else {
      return jsonEncode(list);
    }
  }

  /// Exports to CSV format
  String _exportToCsv(List<LogEntry> entries, ExportOptions options) {
    final buffer = StringBuffer();

    // Write header
    final headers = <String>[];
    if (options.includeTimestamp) headers.add('Timestamp');
    if (options.includeLevel) headers.add('Level');
    if (options.includeTag) headers.add('Tag');
    headers.add('Message');

    buffer.writeln(headers.join(','));

    // Write data rows
    for (final entry in entries) {
      final row = <String>[];

      if (options.includeTimestamp) {
        final timestamp = _formatTimestamp(entry.timestamp, options.dateFormat);
        row.add(_escapeCsv(timestamp));
      }

      if (options.includeLevel) {
        row.add(_escapeCsv(entry.level.name));
      }

      if (options.includeTag) {
        row.add(_escapeCsv(entry.tag));
      }

      row.add(_escapeCsv(entry.message));

      buffer.writeln(row.join(','));
    }

    return buffer.toString();
  }

  /// Formats timestamp according to options
  String _formatTimestamp(DateTime timestamp, String? format) {
    if (format != null) {
      // Custom format would require intl package
      // For now, use ISO 8601
      return timestamp.toIso8601String();
    }
    return timestamp.toIso8601String();
  }

  /// Escapes a value for CSV format
  String _escapeCsv(String value) {
    // If value contains comma, newline, or quote, wrap in quotes and escape quotes
    if (value.contains(',') || value.contains('\n') || value.contains('"')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  /// Estimates export size before actually exporting
  ///
  /// Useful for checking if export will fit in available storage
  Future<int> estimateExportSize(
    List<File> blockFiles,
    ExportFormat format,
  ) async {
    final entries = await _reader.readBlocks(blockFiles);

    // Rough estimation based on average entry size
    var avgBytesPerEntry = 0;

    switch (format) {
      case ExportFormat.txt:
        // ~100 bytes per entry (timestamp + level + tag + message)
        avgBytesPerEntry = 100;
        break;
      case ExportFormat.json:
        // ~150 bytes per entry (JSON overhead)
        avgBytesPerEntry = 150;
        break;
      case ExportFormat.csv:
        // ~80 bytes per entry (compact format)
        avgBytesPerEntry = 80;
        break;
    }

    return entries.length * avgBytesPerEntry;
  }
}
