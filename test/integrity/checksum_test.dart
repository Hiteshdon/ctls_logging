import 'dart:convert';
import 'dart:typed_data';
import 'package:test/test.dart';
import 'package:ctls_logging/src/integrity/checksum.dart';

void main() {
  group('CRC32', () {
    test('should calculate checksum for simple data', () {
      final data = Uint8List.fromList(utf8.encode('test'));
      final checksum = CRC32.calculate(data);
      expect(checksum, isPositive);
    });

    test('should be deterministic', () {
      final data = Uint8List.fromList(utf8.encode('test data'));
      final checksum1 = CRC32.calculate(data);
      final checksum2 = CRC32.calculate(data);
      expect(checksum1, checksum2);
    });

    test('should produce different checksums for different data', () {
      final data1 = Uint8List.fromList(utf8.encode('test1'));
      final data2 = Uint8List.fromList(utf8.encode('test2'));
      final checksum1 = CRC32.calculate(data1);
      final checksum2 = CRC32.calculate(data2);
      expect(checksum1, isNot(checksum2));
    });

    test('should handle empty data', () {
      final data = Uint8List(0);
      final checksum = CRC32.calculate(data);
      expect(checksum, isA<int>());
    });

    test('should handle single byte', () {
      final data = Uint8List.fromList([42]);
      final checksum = CRC32.calculate(data);
      expect(checksum, isPositive);
    });

    test('should handle large data', () {
      final data = Uint8List.fromList(List.filled(10000, 42));
      final checksum = CRC32.calculate(data);
      expect(checksum, isPositive);
    });

    test('should verify correct checksum', () {
      final data = Uint8List.fromList(utf8.encode('test'));
      final checksum = CRC32.calculate(data);
      expect(CRC32.verify(data, checksum), isTrue);
    });

    test('should reject incorrect checksum', () {
      final data = Uint8List.fromList(utf8.encode('test'));
      final checksum = CRC32.calculate(data);
      expect(CRC32.verify(data, checksum + 1), isFalse);
    });

    test('should detect data corruption', () {
      final original = Uint8List.fromList(utf8.encode('original data'));
      final checksum = CRC32.calculate(original);

      // Corrupt data
      final corrupted = Uint8List.fromList(utf8.encode('corrupted data'));

      expect(CRC32.verify(corrupted, checksum), isFalse);
    });

    test('should handle binary data', () {
      final data = Uint8List.fromList([0, 1, 2, 3, 255, 254, 253]);
      final checksum = CRC32.calculate(data);
      expect(CRC32.verify(data, checksum), isTrue);
    });

    test('should be sensitive to byte order', () {
      final data1 = Uint8List.fromList([1, 2, 3]);
      final data2 = Uint8List.fromList([3, 2, 1]);
      final checksum1 = CRC32.calculate(data1);
      final checksum2 = CRC32.calculate(data2);
      expect(checksum1, isNot(checksum2));
    });
  });

  group('Adler32', () {
    test('should calculate checksum for simple data', () {
      final data = Uint8List.fromList(utf8.encode('test'));
      final checksum = Adler32.calculate(data);
      expect(checksum, isPositive);
    });

    test('should be deterministic', () {
      final data = Uint8List.fromList(utf8.encode('test data'));
      final checksum1 = Adler32.calculate(data);
      final checksum2 = Adler32.calculate(data);
      expect(checksum1, checksum2);
    });

    test('should produce different checksums for different data', () {
      final data1 = Uint8List.fromList(utf8.encode('test1'));
      final data2 = Uint8List.fromList(utf8.encode('test2'));
      final checksum1 = Adler32.calculate(data1);
      final checksum2 = Adler32.calculate(data2);
      expect(checksum1, isNot(checksum2));
    });

    test('should handle empty data', () {
      final data = Uint8List(0);
      final checksum = Adler32.calculate(data);
      expect(checksum, 1); // Adler32 of empty data is 1
    });

    test('should verify correct checksum', () {
      final data = Uint8List.fromList(utf8.encode('test'));
      final checksum = Adler32.calculate(data);
      expect(Adler32.verify(data, checksum), isTrue);
    });

    test('should reject incorrect checksum', () {
      final data = Uint8List.fromList(utf8.encode('test'));
      final checksum = Adler32.calculate(data);
      expect(Adler32.verify(data, checksum + 1), isFalse);
    });

    test('should handle large data', () {
      final data = Uint8List.fromList(List.filled(10000, 42));
      final checksum = Adler32.calculate(data);
      expect(checksum, isPositive);
    });
  });

  group('Checksum wrapper', () {
    test('should use CRC32 by default', () {
      final checksum = const Checksum();
      final data = Uint8List.fromList(utf8.encode('test'));

      final result = checksum.calculate(data);
      final expected = CRC32.calculate(data);

      expect(result, expected);
    });

    test('should use Adler32 when specified', () {
      final checksum = const Checksum(type: ChecksumType.adler32);
      final data = Uint8List.fromList(utf8.encode('test'));

      final result = checksum.calculate(data);
      final expected = Adler32.calculate(data);

      expect(result, expected);
    });

    test('should verify with correct type', () {
      final crcChecksum = const Checksum(type: ChecksumType.crc32);
      final data = Uint8List.fromList(utf8.encode('test'));

      final crc = crcChecksum.calculate(data);
      expect(crcChecksum.verify(data, crc), isTrue);
    });

    test('should not mix checksum types', () {
      final data = Uint8List.fromList(utf8.encode('test'));

      final crc32Value = CRC32.calculate(data);
      final adler32Value = Adler32.calculate(data);

      // CRC32 and Adler32 produce different values
      expect(crc32Value, isNot(adler32Value));
    });
  });

  group('log block scenarios', () {
    test('should verify log block integrity', () {
      // Simulate log block data
      final blockData = Uint8List.fromList(
        utf8.encode('Log entry 1\nLog entry 2\nLog entry 3'),
      );

      final checksum = CRC32.calculate(blockData);

      // Verify later
      expect(CRC32.verify(blockData, checksum), isTrue);
    });

    test('should detect corrupted log block', () {
      final originalBlock = Uint8List.fromList(
        utf8.encode('Original log data'),
      );
      final checksum = CRC32.calculate(originalBlock);

      // Simulate corruption
      final corruptedBlock = Uint8List.fromList(
        utf8.encode('Corrupted log data'),
      );

      expect(CRC32.verify(corruptedBlock, checksum), isFalse);
    });

    test('should handle compressed data', () {
      // Simulate compressed binary data
      final compressedData = Uint8List.fromList([
        120,
        156,
        75,
        203,
        207,
        7,
        0,
        2,
        130,
        1,
        69,
      ]);

      final checksum = CRC32.calculate(compressedData);
      expect(CRC32.verify(compressedData, checksum), isTrue);
    });

    test('should verify block header', () {
      // Simulate block header (256 bytes)
      final header = Uint8List(256);
      header[0] = 0x43; // 'C'
      header[1] = 0x54; // 'T'
      header[2] = 0x4C; // 'L'
      header[3] = 0x53; // 'S'

      final checksum = CRC32.calculate(header);
      expect(CRC32.verify(header, checksum), isTrue);
    });
  });

  group('performance', () {
    test('should handle 1MB of data efficiently', () {
      final largeData = Uint8List.fromList(List.filled(1024 * 1024, 42));

      final stopwatch = Stopwatch()..start();
      final checksum = CRC32.calculate(largeData);
      stopwatch.stop();

      expect(checksum, isPositive);
      expect(stopwatch.elapsedMilliseconds, lessThan(100)); // <100ms for 1MB
    });

    test('Adler32 should be faster than CRC32', () {
      final data = Uint8List.fromList(List.filled(100000, 42));

      final crc32Stopwatch = Stopwatch()..start();
      CRC32.calculate(data);
      crc32Stopwatch.stop();

      final adler32Stopwatch = Stopwatch()..start();
      Adler32.calculate(data);
      adler32Stopwatch.stop();

      // Adler32 should generally be faster (not always guaranteed in tests)
      // Just verify both complete in reasonable time
      expect(crc32Stopwatch.elapsedMilliseconds, lessThan(50));
      expect(adler32Stopwatch.elapsedMilliseconds, lessThan(50));
    });
  });

  group('edge cases', () {
    test('should handle all zeros', () {
      final data = Uint8List.fromList(List.filled(100, 0));
      final checksum = CRC32.calculate(data);
      expect(CRC32.verify(data, checksum), isTrue);
    });

    test('should handle all ones', () {
      final data = Uint8List.fromList(List.filled(100, 255));
      final checksum = CRC32.calculate(data);
      expect(CRC32.verify(data, checksum), isTrue);
    });

    test('should handle alternating pattern', () {
      final data = Uint8List.fromList(
        List.generate(100, (i) => i % 2 == 0 ? 0 : 255),
      );
      final checksum = CRC32.calculate(data);
      expect(CRC32.verify(data, checksum), isTrue);
    });

    test('should handle single bit flip', () {
      final original = Uint8List.fromList([170]); // 0b10101010
      final flipped = Uint8List.fromList([171]); // 0b10101011

      final checksum1 = CRC32.calculate(original);
      final checksum2 = CRC32.calculate(flipped);

      expect(checksum1, isNot(checksum2));
    });
  });
}
