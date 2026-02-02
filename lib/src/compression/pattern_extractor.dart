import 'dart:convert';

/// Pattern-based compression for log messages with variable data.
///
/// [PatternExtractor] identifies and extracts variable parts (numbers, UUIDs,
/// timestamps, IPs) from log messages, replacing them with placeholders. This
/// allows storing the pattern once and only the variable values per log entry.
///
/// ## Supported Patterns
///
/// - **UUIDs**: `{uuid}` - 550e8400-e29b-41d4-a716-446655440000
/// - **Timestamps**: `{ts}` - 2026-01-29T10:30:45.123Z
/// - **IP Addresses**: `{ip}` - 192.168.1.1
/// - **Numbers**: `{n}` - Any numeric value
///
/// ## Example
///
/// ```dart
/// // Extract pattern from message
/// final (pattern, values) = PatternExtractor.extract(
///   'User 12345 logged in from 192.168.1.100'
/// );
/// // pattern: 'User {n} logged in from {ip}'
/// // values: ['12345', '192.168.1.100']
///
/// // Reconstruct original message
/// final message = PatternExtractor.reconstruct(pattern, values);
/// // message: 'User 12345 logged in from 192.168.1.100'
/// ```
///
/// Used internally by CTLS for message column compression.
class PatternExtractor {
  /// Extracts a reusable pattern and variable values from a log message.
  ///
  /// Identifies UUIDs, timestamps, IP addresses, and numbers in the message,
  /// replacing them with placeholders. Returns the pattern and extracted values.
  ///
  /// Extraction order (most specific first):
  /// 1. UUIDs → `{uuid}`
  /// 2. ISO timestamps → `{ts}`
  /// 3. IP addresses → `{ip}`
  /// 4. Numbers → `{n}`
  ///
  /// Returns a tuple `(pattern, values)`.
  static (String, List<String>) extract(String message) {
    // Pattern detection strategies (in order of priority - specific to general):
    // 1. UUID placeholders (most specific)
    // 2. ISO timestamp placeholders
    // 3. IP address placeholders
    // 4. Numeric placeholders (most general)

    final values = <String>[];
    var pattern = message;

    // Extract in order from most specific to most general
    // to avoid numbers being extracted from timestamps/IPs

    // Extract UUIDs first (most specific)
    pattern = _extractUUIDs(pattern, values);

    // Extract ISO timestamps (contains numbers)
    pattern = _extractTimestamps(pattern, values);

    // Extract IP addresses (contains numbers)
    pattern = _extractIPs(pattern, values);

    // Extract numbers last (most general)
    pattern = _extractNumbers(pattern, values);

    return (pattern, values);
  }

  /// Reconstructs the original message from a pattern and extracted values.
  ///
  /// Replaces placeholders in the pattern with the corresponding values
  /// in order.
  ///
  /// Example:
  /// ```dart
  /// final message = PatternExtractor.reconstruct(
  ///   'User {n} from {ip}',
  ///   ['12345', '192.168.1.1']
  /// );
  /// // message: 'User 12345 from 192.168.1.1'
  /// ```
  static String reconstruct(String pattern, List<String> values) {
    var message = pattern;
    var valueIndex = 0;

    // Replace placeholders in same order as extraction (UUID, TS, IP, N)
    final placeholders = ['{uuid}', '{ts}', '{ip}', '{n}'];

    for (final placeholder in placeholders) {
      while (message.contains(placeholder) && valueIndex < values.length) {
        message = message.replaceFirst(placeholder, values[valueIndex++]);
      }
    }

    return message;
  }

  /// Calculates compression ratio for a set of messages
  ///
  /// Returns value between 0.0 (no compression) and 1.0 (100% compression)
  static double compressionRatio(List<String> messages) {
    if (messages.isEmpty) return 0.0;

    var originalSize = 0;
    var compressedSize = 0;

    // Build pattern dictionary
    final patternDict = <String, int>{};

    for (final message in messages) {
      originalSize += utf8.encode(message).length;

      final (pattern, values) = extract(message);

      // Add pattern to dictionary (count frequency)
      patternDict[pattern] = (patternDict[pattern] ?? 0) + 1;

      // Compressed size = pattern reference + values
      compressedSize += 4; // Pattern ID (4 bytes)
      for (final value in values) {
        compressedSize += utf8.encode(value).length;
      }
    }

    // Add dictionary overhead (pattern strings)
    for (final pattern in patternDict.keys) {
      compressedSize += utf8.encode(pattern).length;
    }

    if (originalSize == 0) return 0.0;
    return 1.0 - (compressedSize / originalSize);
  }

  // Pattern extraction implementations

  static String _extractNumbers(String text, List<String> values) {
    final regex = RegExp(r'\b\d+\b');
    return text.replaceAllMapped(regex, (match) {
      values.add(match.group(0)!);
      return '{n}';
    });
  }

  static String _extractUUIDs(String text, List<String> values) {
    // UUID format: 8-4-4-4-12 hex characters
    final regex = RegExp(
      r'\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\b',
    );
    return text.replaceAllMapped(regex, (match) {
      values.add(match.group(0)!);
      return '{uuid}';
    });
  }

  static String _extractTimestamps(String text, List<String> values) {
    // ISO 8601 format: YYYY-MM-DD or YYYY-MM-DDTHH:MM:SS
    final regex = RegExp(
      r'\b\d{4}-\d{2}-\d{2}(?:T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})?)?\b',
    );
    return text.replaceAllMapped(regex, (match) {
      values.add(match.group(0)!);
      return '{ts}';
    });
  }

  static String _extractIPs(String text, List<String> values) {
    // IPv4 format: xxx.xxx.xxx.xxx
    final regex = RegExp(r'\b(?:\d{1,3}\.){3}\d{1,3}\b');
    return text.replaceAllMapped(regex, (match) {
      values.add(match.group(0)!);
      return '{ip}';
    });
  }
}
