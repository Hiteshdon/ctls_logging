import 'dart:typed_data';

/// Variable-length integer encoding for efficient integer storage.
///
/// [VarInt] uses continuation bit encoding to store integers in 1-9 bytes
/// depending on their magnitude. Small values use fewer bytes, making it
/// ideal for storing counts, IDs, and other non-negative integers where
/// most values are small.
///
/// ## Encoding Format
///
/// Each byte uses 7 bits for data and 1 bit (high bit) as a continuation flag:
/// - High bit = 1: More bytes follow
/// - High bit = 0: Last byte
///
/// ## Size Examples
///
/// - 0-127: 1 byte
/// - 128-16,383: 2 bytes
/// - 16,384-2,097,151: 3 bytes
///
/// Used internally by CTLS for storing tag IDs and message lengths.
class VarInt {
  /// Encodes a non-negative integer to variable-length bytes.
  ///
  /// Returns a [Uint8List] containing 1-9 bytes depending on the value's
  /// magnitude. Smaller values produce shorter output.
  ///
  /// ## Examples
  ///
  /// ```dart
  /// VarInt.encode(0);     // [0x00] - 1 byte
  /// VarInt.encode(127);   // [0x7F] - 1 byte
  /// VarInt.encode(128);   // [0x80, 0x01] - 2 bytes
  /// VarInt.encode(16383); // [0xFF, 0x7F] - 2 bytes
  /// ```
  ///
  /// Throws [ArgumentError] if [value] is negative.
  static Uint8List encode(int value) {
    if (value < 0) {
      throw ArgumentError(
        'VarInt encoding does not support negative values: $value',
      );
    }

    final bytes = <int>[];
    var remaining = value;

    while (remaining >= 0x80) {
      bytes.add((remaining & 0x7F) | 0x80);
      remaining >>= 7;
    }
    bytes.add(remaining & 0x7F);

    return Uint8List.fromList(bytes);
  }

  /// Decodes variable-length bytes back to an integer.
  ///
  /// Reads bytes starting at [offset] until finding a byte without the
  /// continuation bit set. Returns the decoded integer value.
  ///
  /// Example:
  /// ```dart
  /// final encoded = VarInt.encode(16383);
  /// final decoded = VarInt.decode(encoded);  // 16383
  /// ```
  static int decode(Uint8List bytes, {int offset = 0}) {
    var result = 0;
    var shift = 0;
    var index = offset;

    while (index < bytes.length) {
      final byte = bytes[index++];
      result |= (byte & 0x7F) << shift;

      if ((byte & 0x80) == 0) break;
      shift += 7;
    }

    return result;
  }

  /// Calculates how many bytes are needed to encode a value.
  ///
  /// Returns the size without actually encoding. Useful for pre-allocating
  /// buffers or calculating total sizes.
  ///
  /// Example:
  /// ```dart
  /// VarInt.encodedSize(0);      // 1
  /// VarInt.encodedSize(127);    // 1
  /// VarInt.encodedSize(128);    // 2
  /// VarInt.encodedSize(16383);  // 2
  /// ```
  ///
  /// Throws [ArgumentError] if [value] is negative.
  static int encodedSize(int value) {
    if (value < 0) {
      throw ArgumentError(
        'VarInt encoding does not support negative values: $value',
      );
    }

    if (value == 0) return 1;

    var size = 0;
    var remaining = value;
    while (remaining > 0) {
      size++;
      remaining >>= 7;
    }
    return size;
  }

  /// Decodes a value and returns both the value and bytes consumed.
  ///
  /// Returns a record `(value, bytesConsumed)` indicating the decoded integer
  /// and how many bytes were read. Useful when decoding multiple varints
  /// from a byte stream.
  ///
  /// Example:
  /// ```dart
  /// final (value, length) = VarInt.decodeWithLength(bytes, offset: 10);
  /// print('Value: $value, consumed $length bytes');
  /// // Continue reading at offset + length
  /// ```
  static (int, int) decodeWithLength(Uint8List bytes, {int offset = 0}) {
    var result = 0;
    var shift = 0;
    var index = offset;
    final startIndex = offset;

    while (index < bytes.length) {
      final byte = bytes[index++];
      result |= (byte & 0x7F) << shift;

      if ((byte & 0x80) == 0) break;
      shift += 7;
    }

    return (result, index - startIndex);
  }
}
