import 'dart:typed_data';
import 'package:ctls_logging/src/encoding/varint.dart';

/// Run-Length Encoding (RLE) for compressing repeated integer sequences.
///
/// [RLEEncoder] compresses sequences with repeated values by storing each unique
/// value once with its run length. Particularly effective for log levels where
/// the same level often repeats (e.g., many consecutive INFO logs).
///
/// ## Compression Format
///
/// - Run count (VarInt): Number of distinct runs
/// - For each run: (value, count) as VarInts
///
/// ## Example
///
/// ```dart
/// // Input: [1, 1, 1, 2, 2, 3]
/// // Encoded as: [3 runs] → [(1, 3), (2, 2), (3, 1)]
/// // Savings: 6 bytes → ~7 bytes (no savings here, but effective for long runs)
///
/// final encoded = RLEEncoder.encode([1, 1, 1, 1, 1, 2, 2, 2]);
/// final decoded = RLEEncoder.decode(encoded);
/// // decoded: [1, 1, 1, 1, 1, 2, 2, 2]
/// ```
///
/// Used internally by CTLS for compressing log level columns.
class RLEEncoder {
  /// Encodes a list of integers using run-length encoding.
  ///
  /// Identifies consecutive sequences of identical values and stores them
  /// as (value, count) pairs using VarInt encoding.
  ///
  /// Most effective when input has long runs of repeated values.
  ///
  /// Returns empty bytes if input is empty.
  static Uint8List encode(List<int> values) {
    if (values.isEmpty) return Uint8List(0);

    final buffer = BytesBuilder();
    final runs = <(int, int)>[];

    // Build runs
    var currentValue = values[0];
    var currentCount = 1;

    for (var i = 1; i < values.length; i++) {
      if (values[i] == currentValue) {
        currentCount++;
      } else {
        runs.add((currentValue, currentCount));
        currentValue = values[i];
        currentCount = 1;
      }
    }
    runs.add((currentValue, currentCount)); // Last run

    // Write run count
    buffer.add(VarInt.encode(runs.length));

    // Write runs
    for (final (value, count) in runs) {
      buffer.add(VarInt.encode(value));
      buffer.add(VarInt.encode(count));
    }

    return buffer.toBytes();
  }

  /// Decodes RLE-encoded data back to the original integer list.
  ///
  /// Reconstructs the original sequence from (value, count) pairs.
  ///
  /// Example:
  /// ```dart
  /// final encoded = RLEEncoder.encode([1, 1, 1, 2, 2]);
  /// final decoded = RLEEncoder.decode(encoded);  // [1, 1, 1, 2, 2]
  /// ```
  ///
  /// Returns empty list if input is empty.
  static List<int> decode(Uint8List bytes) {
    if (bytes.isEmpty) return [];

    final values = <int>[];
    var offset = 0;

    // Read run count
    final (int runCount, int runCountBytes) = VarInt.decodeWithLength(
      bytes,
      offset: offset,
    );
    offset += runCountBytes;

    // Read runs
    for (var i = 0; i < runCount; i++) {
      final (int value, int valueBytes) = VarInt.decodeWithLength(
        bytes,
        offset: offset,
      );
      offset += valueBytes;

      final (int count, int countBytes) = VarInt.decodeWithLength(
        bytes,
        offset: offset,
      );
      offset += countBytes;

      // Expand run
      values.addAll(List.filled(count, value));
    }

    return values;
  }

  /// Calculates compression ratio
  ///
  /// Returns value between 0.0 (no compression) and 1.0 (100% compression)
  static double compressionRatio(List<int> values) {
    if (values.isEmpty) return 0.0;

    final originalSize = values.length; // 1 byte per value
    final encoded = encode(values);
    final compressedSize = encoded.length;

    if (originalSize == 0) return 0.0;
    return 1.0 - (compressedSize / originalSize);
  }

  /// Checks if RLE would provide compression benefit
  ///
  /// Returns true if RLE encoding would reduce size
  static bool wouldCompress(List<int> values) {
    if (values.isEmpty) return false;

    final originalSize = values.length;
    final encoded = encode(values);
    return encoded.length < originalSize;
  }
}

/// Bitmap RLE encoder for boolean flags
///
/// Encodes sequences of true/false values efficiently.
/// Useful for enabled/disabled flags, presence indicators, etc.
class BitmapRLEEncoder {
  /// Encodes a list of booleans using bitmap + RLE
  ///
  /// First converts to bitmap (8 bools per byte), then applies RLE
  static Uint8List encode(List<bool> values) {
    if (values.isEmpty) return Uint8List(0);

    // Convert to bitmap bytes
    final bitmapBytes = <int>[];
    for (var i = 0; i < values.length; i += 8) {
      var byte = 0;
      for (var j = 0; j < 8 && i + j < values.length; j++) {
        if (values[i + j]) {
          byte |= (1 << j);
        }
      }
      bitmapBytes.add(byte);
    }

    // Apply RLE to bitmap
    return RLEEncoder.encode(bitmapBytes);
  }

  /// Decodes bitmap RLE back to boolean list
  static List<bool> decode(Uint8List bytes, int originalLength) {
    if (bytes.isEmpty) return [];

    // Decode RLE to get bitmap bytes
    final bitmapBytes = RLEEncoder.decode(bytes);

    // Convert bitmap to booleans
    final values = <bool>[];
    for (var i = 0; i < bitmapBytes.length; i++) {
      final byte = bitmapBytes[i];
      for (var j = 0; j < 8 && values.length < originalLength; j++) {
        values.add((byte & (1 << j)) != 0);
      }
    }

    return values;
  }

  /// Calculates compression ratio for boolean list
  static double compressionRatio(List<bool> values) {
    if (values.isEmpty) return 0.0;

    // Original size: 1 byte per bool (wasteful but baseline)
    final originalSize = values.length;
    final encoded = encode(values);

    if (originalSize == 0) return 0.0;
    return 1.0 - (encoded.length / originalSize);
  }
}
