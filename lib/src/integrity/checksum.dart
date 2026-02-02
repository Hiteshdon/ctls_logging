import 'dart:typed_data';

/// CRC-32 checksum calculator for data integrity verification.
///
/// [CRC32] implements the standard CRC-32 algorithm using the IEEE 802.3
/// polynomial. Provides reliable error detection for corrupted data.
///
/// ## Usage Example
///
/// ```dart
/// import 'package:ctls_logging/ctls_logging.dart';
///
/// final data = Uint8List.fromList([1, 2, 3, 4]);
///
/// // Calculate checksum
/// final checksum = CRC32.calculate(data);
/// print('CRC32: $checksum');
///
/// // Verify data integrity
/// if (CRC32.verify(data, checksum)) {
///   print('Data is valid');
/// }
/// ```
///
/// Used internally by CTLS for block integrity verification.
class CRC32 {
  // CRC-32 lookup table (precomputed for performance)
  static final List<int> _table = _generateTable();

  /// Calculates the CRC-32 checksum of data.
  ///
  /// Returns a 32-bit checksum value that uniquely identifies the data.
  static int calculate(Uint8List data) {
    var crc = 0xFFFFFFFF;

    for (final byte in data) {
      final index = (crc ^ byte) & 0xFF;
      crc = (_table[index] ^ (crc >> 8)) & 0xFFFFFFFF;
    }

    return crc ^ 0xFFFFFFFF;
  }

  /// Verifies data against expected checksum
  static bool verify(Uint8List data, int expectedChecksum) {
    return calculate(data) == expectedChecksum;
  }

  /// Generates CRC32 lookup table
  static List<int> _generateTable() {
    const polynomial = 0xEDB88320;
    final table = List<int>.filled(256, 0);

    for (var i = 0; i < 256; i++) {
      var crc = i;
      for (var j = 0; j < 8; j++) {
        if (crc & 1 != 0) {
          crc = (crc >> 1) ^ polynomial;
        } else {
          crc = crc >> 1;
        }
      }
      table[i] = crc;
    }

    return table;
  }
}

/// Adler-32 checksum calculator for faster but less reliable error detection.
///
/// [Adler32] is faster than CRC-32 but provides weaker error detection.
/// Good for performance-critical scenarios where data corruption is unlikely.
///
/// Example:
/// ```dart
/// final checksum = Adler32.calculate(data);
/// ```
class Adler32 {
  static const int _modAdler = 65521;

  /// Calculates the Adler-32 checksum of data.
  ///
  /// Faster than CRC-32 but less reliable for error detection.
  static int calculate(Uint8List data) {
    var a = 1;
    var b = 0;

    for (final byte in data) {
      a = (a + byte) % _modAdler;
      b = (b + a) % _modAdler;
    }

    return (b << 16) | a;
  }

  /// Verifies data integrity against an expected checksum.
  static bool verify(Uint8List data, int expectedChecksum) {
    return calculate(data) == expectedChecksum;
  }
}

/// Available checksum algorithm types.
enum ChecksumType {
  /// CRC-32: Reliable, standard error detection
  crc32,

  /// Adler-32: Faster but less reliable
  adler32
}

/// Generic checksum calculator supporting multiple algorithms.
///
/// Example:
/// ```dart
/// final checksumCrc = Checksum(type: ChecksumType.crc32);
/// final value = checksumCrc.calculate(data);
/// ```
class Checksum {
  final ChecksumType type;

  const Checksum({this.type = ChecksumType.crc32});

  /// Calculates checksum using the configured algorithm type.
  int calculate(Uint8List data) {
    switch (type) {
      case ChecksumType.crc32:
        return CRC32.calculate(data);
      case ChecksumType.adler32:
        return Adler32.calculate(data);
    }
  }

  /// Verifies data integrity against an expected checksum.
  bool verify(Uint8List data, int expectedChecksum) {
    return calculate(data) == expectedChecksum;
  }
}
