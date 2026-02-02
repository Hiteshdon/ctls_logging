import 'package:test/test.dart';
import 'package:ctls_logging/src/compression/rle_encoder.dart';

void main() {
  group('RLEEncoder', () {
    group('encode', () {
      test('should encode simple run', () {
        final values = [1, 1, 1, 1];
        final encoded = RLEEncoder.encode(values);
        expect(encoded, isNotEmpty);
      });

      test('should encode multiple runs', () {
        final values = [1, 1, 2, 2, 2, 3];
        final encoded = RLEEncoder.encode(values);
        expect(encoded, isNotEmpty);
      });

      test('should encode single value', () {
        final values = [1];
        final encoded = RLEEncoder.encode(values);
        expect(encoded, isNotEmpty);
      });

      test('should encode empty list', () {
        final values = <int>[];
        final encoded = RLEEncoder.encode(values);
        expect(encoded, isEmpty);
      });

      test('should handle no repeated values', () {
        final values = [1, 2, 3, 4, 5];
        final encoded = RLEEncoder.encode(values);
        expect(encoded, isNotEmpty);
      });
    });

    group('decode', () {
      test('should decode simple run', () {
        final original = [1, 1, 1, 1];
        final encoded = RLEEncoder.encode(original);
        final decoded = RLEEncoder.decode(encoded);
        expect(decoded, original);
      });

      test('should decode multiple runs', () {
        final original = [1, 1, 2, 2, 2, 3];
        final encoded = RLEEncoder.encode(original);
        final decoded = RLEEncoder.decode(encoded);
        expect(decoded, original);
      });

      test('should decode single value', () {
        final original = [1];
        final encoded = RLEEncoder.encode(original);
        final decoded = RLEEncoder.decode(encoded);
        expect(decoded, original);
      });

      test('should decode empty list', () {
        final original = <int>[];
        final encoded = RLEEncoder.encode(original);
        final decoded = RLEEncoder.decode(encoded);
        expect(decoded, isEmpty);
      });

      test('should decode no repeated values', () {
        final original = [1, 2, 3, 4, 5];
        final encoded = RLEEncoder.encode(original);
        final decoded = RLEEncoder.decode(encoded);
        expect(decoded, original);
      });
    });

    group('roundtrip', () {
      test('should roundtrip log level sequence', () {
        // Typical log levels: many INFO (1), occasional ERROR (3)
        final original = [1, 1, 1, 1, 1, 3, 1, 1, 1, 2, 2, 1, 1];
        final encoded = RLEEncoder.encode(original);
        final decoded = RLEEncoder.decode(encoded);
        expect(decoded, original);
      });

      test('should roundtrip large sequence', () {
        final original = List.generate(1000, (i) => i % 5);
        final encoded = RLEEncoder.encode(original);
        final decoded = RLEEncoder.decode(encoded);
        expect(decoded, original);
      });

      test('should roundtrip highly repetitive sequence', () {
        final original = List.filled(100, 1);
        final encoded = RLEEncoder.encode(original);
        final decoded = RLEEncoder.decode(encoded);
        expect(decoded, original);
      });
    });

    group('compressionRatio', () {
      test('should achieve high compression for repeated values', () {
        final values = List.filled(100, 1);
        final ratio = RLEEncoder.compressionRatio(values);
        expect(ratio, greaterThan(0.9)); // >90% compression
      });

      test('should achieve low compression for unique values', () {
        final values = List.generate(100, (i) => i);
        final ratio = RLEEncoder.compressionRatio(values);
        expect(ratio, lessThan(0.1)); // Poor compression
      });

      test('should return 0 for empty list', () {
        final ratio = RLEEncoder.compressionRatio([]);
        expect(ratio, 0.0);
      });

      test('should calculate ratio for typical log levels', () {
        // Typical: mostly INFO, some WARNING/ERROR
        final values = [
          ...List.filled(80, 1), // INFO
          ...List.filled(15, 2), // WARNING
          ...List.filled(5, 3), // ERROR
        ];
        final ratio = RLEEncoder.compressionRatio(values);
        expect(ratio, greaterThan(0.7)); // Good compression
      });
    });

    group('wouldCompress', () {
      test('should return true for repetitive data', () {
        final values = List.filled(100, 1);
        expect(RLEEncoder.wouldCompress(values), isTrue);
      });

      test('should return false for unique data', () {
        final values = List.generate(100, (i) => i);
        expect(RLEEncoder.wouldCompress(values), isFalse);
      });

      test('should return false for empty list', () {
        expect(RLEEncoder.wouldCompress([]), isFalse);
      });

      test('should return true for typical log levels', () {
        final values = [...List.filled(50, 1), ...List.filled(30, 2)];
        expect(RLEEncoder.wouldCompress(values), isTrue);
      });
    });

    group('edge cases', () {
      test('should handle very long runs', () {
        final values = List.filled(10000, 1);
        final encoded = RLEEncoder.encode(values);
        final decoded = RLEEncoder.decode(encoded);
        expect(decoded, values);
        expect(encoded.length, lessThan(100)); // Very compressed
      });

      test('should handle alternating values', () {
        final values = List.generate(100, (i) => i % 2);
        final encoded = RLEEncoder.encode(values);
        final decoded = RLEEncoder.decode(encoded);
        expect(decoded, values);
      });

      test('should handle max byte value', () {
        final values = List.filled(50, 255);
        final encoded = RLEEncoder.encode(values);
        final decoded = RLEEncoder.decode(encoded);
        expect(decoded, values);
      });
    });
  });

  group('BitmapRLEEncoder', () {
    group('encode', () {
      test('should encode all true', () {
        final values = List.filled(16, true);
        final encoded = BitmapRLEEncoder.encode(values);
        expect(encoded, isNotEmpty);
      });

      test('should encode all false', () {
        final values = List.filled(16, false);
        final encoded = BitmapRLEEncoder.encode(values);
        expect(encoded, isNotEmpty);
      });

      test('should encode mixed values', () {
        final values = [true, false, true, true, false];
        final encoded = BitmapRLEEncoder.encode(values);
        expect(encoded, isNotEmpty);
      });

      test('should encode empty list', () {
        final values = <bool>[];
        final encoded = BitmapRLEEncoder.encode(values);
        expect(encoded, isEmpty);
      });
    });

    group('decode', () {
      test('should decode all true', () {
        final original = List.filled(16, true);
        final encoded = BitmapRLEEncoder.encode(original);
        final decoded = BitmapRLEEncoder.decode(encoded, original.length);
        expect(decoded, original);
      });

      test('should decode all false', () {
        final original = List.filled(16, false);
        final encoded = BitmapRLEEncoder.encode(original);
        final decoded = BitmapRLEEncoder.decode(encoded, original.length);
        expect(decoded, original);
      });

      test('should decode mixed values', () {
        final original = [true, false, true, true, false];
        final encoded = BitmapRLEEncoder.encode(original);
        final decoded = BitmapRLEEncoder.decode(encoded, original.length);
        expect(decoded, original);
      });

      test('should decode empty list', () {
        final original = <bool>[];
        final encoded = BitmapRLEEncoder.encode(original);
        final decoded = BitmapRLEEncoder.decode(encoded, 0);
        expect(decoded, isEmpty);
      });
    });

    group('roundtrip', () {
      test('should roundtrip small boolean list', () {
        final original = [true, false, true, true, false, false, true];
        final encoded = BitmapRLEEncoder.encode(original);
        final decoded = BitmapRLEEncoder.decode(encoded, original.length);
        expect(decoded, original);
      });

      test('should roundtrip large boolean list', () {
        final original = List.generate(1000, (i) => i % 3 == 0);
        final encoded = BitmapRLEEncoder.encode(original);
        final decoded = BitmapRLEEncoder.decode(encoded, original.length);
        expect(decoded, original);
      });

      test('should roundtrip all true', () {
        final original = List.filled(100, true);
        final encoded = BitmapRLEEncoder.encode(original);
        final decoded = BitmapRLEEncoder.decode(encoded, original.length);
        expect(decoded, original);
      });

      test('should roundtrip all false', () {
        final original = List.filled(100, false);
        final encoded = BitmapRLEEncoder.encode(original);
        final decoded = BitmapRLEEncoder.decode(encoded, original.length);
        expect(decoded, original);
      });
    });

    group('compressionRatio', () {
      test('should achieve high compression for uniform values', () {
        final values = List.filled(100, true);
        final ratio = BitmapRLEEncoder.compressionRatio(values);
        expect(ratio, greaterThan(0.9)); // >90% compression
      });

      test('should achieve good compression for repetitive pattern', () {
        final values = [...List.filled(50, true), ...List.filled(50, false)];
        final ratio = BitmapRLEEncoder.compressionRatio(values);
        expect(ratio, greaterThan(0.8)); // >80% compression
      });

      test('should return 0 for empty list', () {
        final ratio = BitmapRLEEncoder.compressionRatio([]);
        expect(ratio, 0.0);
      });
    });

    group('edge cases', () {
      test('should handle non-byte-aligned length', () {
        final original = [true, false, true]; // 3 values (not multiple of 8)
        final encoded = BitmapRLEEncoder.encode(original);
        final decoded = BitmapRLEEncoder.decode(encoded, original.length);
        expect(decoded, original);
      });

      test('should handle exactly 8 values', () {
        final original = [true, false, true, false, true, false, true, false];
        final encoded = BitmapRLEEncoder.encode(original);
        final decoded = BitmapRLEEncoder.decode(encoded, original.length);
        expect(decoded, original);
      });

      test('should handle alternating pattern', () {
        final original = List.generate(100, (i) => i % 2 == 0);
        final encoded = BitmapRLEEncoder.encode(original);
        final decoded = BitmapRLEEncoder.decode(encoded, original.length);
        expect(decoded, original);
      });
    });
  });
}
