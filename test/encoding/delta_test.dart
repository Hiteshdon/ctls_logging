import 'dart:typed_data';
import 'package:test/test.dart';
import 'package:ctls_logging/src/encoding/delta.dart';

void main() {
  group('DeltaEncoder', () {
    group('encodeTimestamps', () {
      test('should encode empty list', () {
        final encoded = DeltaEncoder.encodeTimestamps([]);
        expect(encoded.length, 0);
      });

      test('should encode single timestamp', () {
        final timestamps = [1000];
        final encoded = DeltaEncoder.encodeTimestamps(timestamps);

        // Should be 8 bytes (base timestamp only)
        expect(encoded.length, 8);
      });

      test('should encode multiple timestamps with small deltas', () {
        final timestamps = [1000, 1001, 1002, 1003];
        final encoded = DeltaEncoder.encodeTimestamps(timestamps);

        // 8 bytes base + 3 deltas (1 byte each for small values)
        expect(encoded.length, lessThan(20));
      });

      test('should store base timestamp correctly', () {
        final timestamps = [1674000000000]; // Unix timestamp in ms
        final encoded = DeltaEncoder.encodeTimestamps(timestamps);

        // Decode base timestamp manually
        final view = ByteData.view(encoded.buffer);
        final base = view.getInt64(0, Endian.big);
        expect(base, timestamps.first);
      });
    });

    group('decodeTimestamps', () {
      test('should decode empty list', () {
        final bytes = Uint8List(0);
        final decoded = DeltaEncoder.decodeTimestamps(bytes, 0);
        expect(decoded, isEmpty);
      });

      test('should decode single timestamp', () {
        final original = [1000];
        final encoded = DeltaEncoder.encodeTimestamps(original);
        final decoded = DeltaEncoder.decodeTimestamps(encoded, 1);

        expect(decoded, original);
      });

      test('should decode multiple timestamps', () {
        final original = [1000, 1001, 1002, 1003, 1010];
        final encoded = DeltaEncoder.encodeTimestamps(original);
        final decoded = DeltaEncoder.decodeTimestamps(encoded, original.length);

        expect(decoded, original);
      });

      test('should throw on invalid data', () {
        final bytes = Uint8List(4); // Too short for base timestamp
        expect(
          () => DeltaEncoder.decodeTimestamps(bytes, 1),
          throwsArgumentError,
        );
      });
    });

    group('roundtrip', () {
      test('should encode and decode correctly', () {
        final timestamps = [1000, 1001, 1003, 1010, 1100];
        final encoded = DeltaEncoder.encodeTimestamps(timestamps);
        final decoded = DeltaEncoder.decodeTimestamps(
          encoded,
          timestamps.length,
        );

        expect(decoded, timestamps);
      });

      test('should handle monotonically increasing timestamps', () {
        final timestamps = List.generate(100, (i) => 1000 + i);
        final encoded = DeltaEncoder.encodeTimestamps(timestamps);
        final decoded = DeltaEncoder.decodeTimestamps(
          encoded,
          timestamps.length,
        );

        expect(decoded, timestamps);
      });

      test('should handle real-world timestamps', () {
        final now = DateTime.now().millisecondsSinceEpoch;
        final timestamps = List.generate(
          10,
          (i) => now + i * 1000,
        ); // 1 second intervals

        final encoded = DeltaEncoder.encodeTimestamps(timestamps);
        final decoded = DeltaEncoder.decodeTimestamps(
          encoded,
          timestamps.length,
        );

        expect(decoded, timestamps);
      });

      test('should handle large deltas', () {
        final timestamps = [1000, 1000000, 2000000, 10000000];
        final encoded = DeltaEncoder.encodeTimestamps(timestamps);
        final decoded = DeltaEncoder.decodeTimestamps(
          encoded,
          timestamps.length,
        );

        expect(decoded, timestamps);
      });
    });

    group('compression ratio', () {
      test(
        'should achieve significant compression for sequential timestamps',
        () {
          final timestamps = List.generate(100, (i) => 1000 + i);
          final ratio = DeltaEncoder.calculateCompressionRatio(timestamps);

          // Should achieve >80% compression (ratio < 0.2)
          expect(ratio, lessThan(0.2));
        },
      );

      test('should achieve ~81% compression for typical log timestamps', () {
        // Simulate log entries with 1-100ms intervals (typical app logging)
        final base = DateTime.now().millisecondsSinceEpoch;
        final timestamps = <int>[];
        var current = base;
        for (var i = 0; i < 1000; i++) {
          timestamps.add(current);
          current += 1 + (i % 100); // 1-100ms intervals
        }

        final ratio = DeltaEncoder.calculateCompressionRatio(timestamps);

        // Target: 8 bytes → ~1.5 bytes average (81% compression, ratio ~0.19)
        expect(ratio, lessThan(0.22)); // Allow some margin
      });

      test('should calculate compression correctly', () {
        final timestamps = [1000, 1001, 1002];

        // Uncompressed: 3 * 8 = 24 bytes
        // Compressed: 8 (base) + 2 (deltas) = 10 bytes
        // Ratio: 10/24 = 0.416...

        final ratio = DeltaEncoder.calculateCompressionRatio(timestamps);
        expect(ratio, closeTo(10 / 24, 0.05));
      });

      test('should return 0.0 for empty list', () {
        final ratio = DeltaEncoder.calculateCompressionRatio([]);
        expect(ratio, 0.0);
      });
    });

    group('edge cases', () {
      test('should handle single timestamp with zero base', () {
        final timestamps = [0];
        final encoded = DeltaEncoder.encodeTimestamps(timestamps);
        final decoded = DeltaEncoder.decodeTimestamps(encoded, 1);

        expect(decoded, timestamps);
      });

      test('should handle timestamps starting from zero', () {
        final timestamps = [0, 1, 2, 3];
        final encoded = DeltaEncoder.encodeTimestamps(timestamps);
        final decoded = DeltaEncoder.decodeTimestamps(
          encoded,
          timestamps.length,
        );

        expect(decoded, timestamps);
      });

      test('should handle very large timestamp values', () {
        final now = DateTime.now().millisecondsSinceEpoch;
        final timestamps = [now, now + 1, now + 2];

        final encoded = DeltaEncoder.encodeTimestamps(timestamps);
        final decoded = DeltaEncoder.decodeTimestamps(
          encoded,
          timestamps.length,
        );

        expect(decoded, timestamps);
      });
    });

    group('performance characteristics', () {
      test('should use minimal bytes for sequential timestamps', () {
        final timestamps = List.generate(10, (i) => 1000 + i);
        final encoded = DeltaEncoder.encodeTimestamps(timestamps);

        // 8 bytes base + 9 deltas of 1 byte each = 17 bytes
        // vs 10 * 8 = 80 bytes uncompressed
        expect(encoded.length, lessThan(20));
      });

      test('should scale well with increasing count', () {
        final counts = [10, 100, 1000];

        for (final count in counts) {
          final timestamps = List.generate(count, (i) => 1000 + i);
          final encoded = DeltaEncoder.encodeTimestamps(timestamps);

          // Each additional timestamp should add ~1 byte (for small deltas)
          final expectedSize = 8 + (count - 1); // base + deltas
          expect(encoded.length, lessThan(expectedSize + 10)); // Small margin
        }
      });
    });
  });
}
