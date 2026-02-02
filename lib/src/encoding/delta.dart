import 'dart:typed_data';
import 'package:ctls_logging/src/encoding/varint.dart';

/// Delta encoding for efficient timestamp compression.
///
/// [DeltaEncoder] stores timestamps as a base value plus deltas, taking advantage
/// of the fact that log timestamps are typically close together. This achieves
/// ~81% compression compared to storing raw timestamps (8 bytes → ~1.5 bytes average).
///
/// ## Encoding Format
///
/// 1. Base timestamp (8 bytes): First timestamp as int64
/// 2. Deltas (variable): Differences between consecutive timestamps as VarInt
///
/// ## Example
///
/// ```dart
/// // Timestamps in milliseconds
/// final timestamps = [1000, 1001, 1003, 1010];
///
/// // Encoded as:
/// // - Base: 1000 (8 bytes)
/// // - Deltas: [1, 2, 7] (3 bytes with VarInt)
/// // Total: 11 bytes vs 32 bytes raw (65% savings)
/// final encoded = DeltaEncoder.encodeTimestamps(timestamps);
/// final decoded = DeltaEncoder.decodeTimestamps(encoded, timestamps.length);
/// ```
///
/// Used internally by CTLS for timestamp column compression.
class DeltaEncoder {
  /// Encodes a list of timestamps using delta compression.
  ///
  /// Stores the first timestamp as a full 64-bit integer, then stores each
  /// subsequent timestamp as a VarInt-encoded delta from the previous value.
  ///
  /// Timestamps should be in ascending order for optimal compression.
  ///
  /// Example:
  /// ```dart
  /// final timestamps = [1674000000, 1674000001, 1674000003];
  /// final encoded = DeltaEncoder.encodeTimestamps(timestamps);
  /// // Base (8 bytes) + deltas (2 bytes) = 10 bytes vs 24 bytes raw
  /// ```
  ///
  /// Returns empty bytes if input is empty.
  static Uint8List encodeTimestamps(List<int> timestamps) {
    if (timestamps.isEmpty) return Uint8List(0);

    final buffer = BytesBuilder();

    // Write base timestamp (8 bytes, big-endian)
    final baseBytes = Uint8List(8);
    final baseView = ByteData.view(baseBytes.buffer);
    baseView.setInt64(0, timestamps.first, Endian.big);
    buffer.add(baseBytes);

    // Write deltas as VarInts
    for (var i = 1; i < timestamps.length; i++) {
      final delta = timestamps[i] - timestamps[i - 1];
      buffer.add(VarInt.encode(delta));
    }

    return buffer.toBytes();
  }

  /// Decodes delta-encoded timestamps back to their original values.
  ///
  /// Reads the base timestamp (8 bytes), then reconstructs all timestamps
  /// by sequentially adding VarInt-encoded deltas.
  ///
  /// The [count] parameter specifies how many timestamps to decode. This is
  /// required because the encoding doesn't include a length prefix.
  ///
  /// Example:
  /// ```dart
  /// final encoded = DeltaEncoder.encodeTimestamps([1000, 1001, 1003]);
  /// final decoded = DeltaEncoder.decodeTimestamps(encoded, 3);
  /// // decoded: [1000, 1001, 1003]
  /// ```
  ///
  /// Throws [ArgumentError] if bytes are too small for the base timestamp.
  static List<int> decodeTimestamps(Uint8List bytes, int count) {
    if (count == 0) return [];
    if (bytes.length < 8) {
      throw ArgumentError(
        'Invalid timestamp data: need at least 8 bytes for base timestamp',
      );
    }

    final timestamps = <int>[];

    // Read base timestamp
    final baseView = ByteData.view(bytes.buffer, bytes.offsetInBytes);
    final base = baseView.getInt64(0, Endian.big);
    timestamps.add(base);

    // Read deltas
    var offset = 8;
    for (var i = 1; i < count; i++) {
      final (int delta, int bytesRead) =
          VarInt.decodeWithLength(bytes, offset: offset);
      offset += bytesRead;
      timestamps.add(timestamps.last + delta);
    }

    return timestamps;
  }

  /// Calculates compression ratio for given timestamps
  ///
  /// Returns a value between 0 and 1, where lower is better compression.
  /// Example: 0.19 means 81% compression (8 bytes → 1.5 bytes average)
  static double calculateCompressionRatio(List<int> timestamps) {
    if (timestamps.isEmpty) return 0.0;

    final uncompressedSize = timestamps.length * 8; // 8 bytes per timestamp
    final compressedBytes = encodeTimestamps(timestamps);
    final compressedSize = compressedBytes.length;

    return compressedSize / uncompressedSize;
  }
}
