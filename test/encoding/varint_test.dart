import 'dart:typed_data';
import 'package:test/test.dart';
import 'package:ctls_logging/src/encoding/varint.dart';

void main() {
  group('VarInt', () {
    group('encode', () {
      test('should encode 0', () {
        final encoded = VarInt.encode(0);
        expect(encoded, [0x00]);
      });

      test('should encode small values (0-127) in 1 byte', () {
        expect(VarInt.encode(1), [0x01]);
        expect(VarInt.encode(127), [0x7F]);
      });

      test('should encode 128 in 2 bytes', () {
        final encoded = VarInt.encode(128);
        expect(encoded, [0x80, 0x01]);
      });

      test('should encode 16383 in 2 bytes', () {
        final encoded = VarInt.encode(16383);
        expect(encoded, [0xFF, 0x7F]);
      });

      test('should encode large values', () {
        final encoded = VarInt.encode(1000000);
        expect(encoded.length, greaterThan(1));
      });

      test('should throw on negative values', () {
        expect(() => VarInt.encode(-1), throwsArgumentError);
        expect(() => VarInt.encode(-100), throwsArgumentError);
      });
    });

    group('decode', () {
      test('should decode 0', () {
        final bytes = Uint8List.fromList([0x00]);
        expect(VarInt.decode(bytes), 0);
      });

      test('should decode small values', () {
        expect(VarInt.decode(Uint8List.fromList([0x01])), 1);
        expect(VarInt.decode(Uint8List.fromList([0x7F])), 127);
      });

      test('should decode 128', () {
        final bytes = Uint8List.fromList([0x80, 0x01]);
        expect(VarInt.decode(bytes), 128);
      });

      test('should decode 16383', () {
        final bytes = Uint8List.fromList([0xFF, 0x7F]);
        expect(VarInt.decode(bytes), 16383);
      });

      test('should decode with offset', () {
        final bytes = Uint8List.fromList([0xFF, 0xFF, 0x80, 0x01]);
        expect(VarInt.decode(bytes, offset: 2), 128);
      });
    });

    group('roundtrip', () {
      test('should encode and decode correctly', () {
        final values = [0, 1, 127, 128, 255, 256, 1000, 10000, 1000000];

        for (final value in values) {
          final encoded = VarInt.encode(value);
          final decoded = VarInt.decode(encoded);
          expect(decoded, value, reason: 'Failed for value $value');
        }
      });

      test('should handle max int32 value', () {
        const maxInt32 = 2147483647;
        final encoded = VarInt.encode(maxInt32);
        final decoded = VarInt.decode(encoded);
        expect(decoded, maxInt32);
      });
    });

    group('encodedSize', () {
      test('should calculate size for 0', () {
        expect(VarInt.encodedSize(0), 1);
      });

      test('should calculate size for small values', () {
        expect(VarInt.encodedSize(1), 1);
        expect(VarInt.encodedSize(127), 1);
      });

      test('should calculate size for 128', () {
        expect(VarInt.encodedSize(128), 2);
      });

      test('should calculate size for 16383', () {
        expect(VarInt.encodedSize(16383), 2);
      });

      test('should match actual encoded size', () {
        final values = [0, 1, 127, 128, 255, 256, 1000, 10000, 1000000];

        for (final value in values) {
          final encoded = VarInt.encode(value);
          final calculatedSize = VarInt.encodedSize(value);
          expect(
            encoded.length,
            calculatedSize,
            reason: 'Size mismatch for value $value',
          );
        }
      });

      test('should throw on negative values', () {
        expect(() => VarInt.encodedSize(-1), throwsArgumentError);
      });
    });

    group('decodeWithLength', () {
      test('should decode and return bytes consumed', () {
        final bytes = Uint8List.fromList([0x80, 0x01, 0xFF]);
        final (value, length) = VarInt.decodeWithLength(bytes);

        expect(value, 128);
        expect(length, 2);
      });

      test('should decode single byte value', () {
        final bytes = Uint8List.fromList([0x7F, 0xFF]);
        final (value, length) = VarInt.decodeWithLength(bytes);

        expect(value, 127);
        expect(length, 1);
      });

      test('should decode with offset', () {
        final bytes = Uint8List.fromList([0xFF, 0xFF, 0x80, 0x01]);
        final (value, length) = VarInt.decodeWithLength(bytes, offset: 2);

        expect(value, 128);
        expect(length, 2);
      });
    });

    group('compression efficiency', () {
      test('should use 1 byte for values < 128', () {
        for (var i = 0; i < 128; i++) {
          expect(VarInt.encode(i).length, 1);
        }
      });

      test('should use 2 bytes for values 128-16383', () {
        expect(VarInt.encode(128).length, 2);
        expect(VarInt.encode(16383).length, 2);
      });

      test('should use fewer bytes than fixed 8-byte encoding', () {
        final testValues = [0, 1, 100, 1000, 10000];

        for (final value in testValues) {
          final varIntSize = VarInt.encode(value).length;
          expect(
            varIntSize,
            lessThan(8),
            reason: 'VarInt should be smaller than 8 bytes for $value',
          );
        }
      });
    });

    group('edge cases', () {
      test('should handle sequential encoding', () {
        final buffer = BytesBuilder();
        buffer.add(VarInt.encode(100));
        buffer.add(VarInt.encode(200));
        buffer.add(VarInt.encode(300));

        final bytes = buffer.toBytes();

        var offset = 0;
        final (val1, len1) = VarInt.decodeWithLength(bytes, offset: offset);
        expect(val1, 100);

        offset += len1;
        final (val2, len2) = VarInt.decodeWithLength(bytes, offset: offset);
        expect(val2, 200);

        offset += len2;
        final (val3, len3) = VarInt.decodeWithLength(bytes, offset: offset);
        expect(val3, 300);
      });
    });
  });
}
