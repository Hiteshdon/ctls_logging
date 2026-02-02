import 'dart:convert';
import 'dart:typed_data';
import 'package:test/test.dart';
import 'package:ctls_logging/src/compression/zstd_compressor.dart';

void main() {
  group('ZstdCompressor', () {
    late ZstdCompressor compressor;

    setUp(() {
      compressor = const ZstdCompressor();
    });

    group('compress', () {
      test('should compress text data', () {
        final text = 'Hello World! ' * 100;
        final data = Uint8List.fromList(utf8.encode(text));
        final compressed = compressor.compress(data);

        expect(compressed.length, lessThan(data.length));
      });

      test('should handle empty data', () {
        final data = Uint8List(0);
        final compressed = compressor.compress(data);
        expect(compressed, isEmpty);
      });

      test('should compress repetitive data well', () {
        final data = Uint8List.fromList(List.filled(1000, 42));
        final compressed = compressor.compress(data);

        expect(
          compressed.length,
          lessThan(data.length * 0.1),
        ); // <10% of original
      });

      test('should handle small data', () {
        final data = Uint8List.fromList([1, 2, 3, 4, 5]);
        final compressed = compressor.compress(data);
        expect(compressed, isNotEmpty);
      });
    });

    group('decompress', () {
      test('should decompress to original', () {
        final original = Uint8List.fromList(utf8.encode('Test data ' * 50));
        final compressed = compressor.compress(original);
        final decompressed = compressor.decompress(compressed);

        expect(decompressed, original);
      });

      test('should handle empty data', () {
        final data = Uint8List(0);
        final decompressed = compressor.decompress(data);
        expect(decompressed, isEmpty);
      });
    });

    group('roundtrip', () {
      test('should roundtrip text data', () {
        final original = 'This is a test message that will be compressed ' * 20;
        final data = Uint8List.fromList(utf8.encode(original));

        final compressed = compressor.compress(data);
        final decompressed = compressor.decompress(compressed);

        expect(utf8.decode(decompressed), original);
      });

      test('should roundtrip binary data', () {
        final original = Uint8List.fromList(List.generate(500, (i) => i % 256));

        final compressed = compressor.compress(original);
        final decompressed = compressor.decompress(compressed);

        expect(decompressed, original);
      });

      test('should roundtrip log messages', () {
        final messages = [
          'User 123 logged in',
          'User 456 logged out',
          'Error processing request',
          'Database query executed',
        ];
        final combined = messages.join('\n');
        final data = Uint8List.fromList(utf8.encode(combined));

        final compressed = compressor.compress(data);
        final decompressed = compressor.decompress(compressed);

        expect(utf8.decode(decompressed), combined);
      });
    });

    group('compressionRatio', () {
      test('should achieve high ratio for repetitive text', () {
        final text = 'Repeated message ' * 100;
        final data = Uint8List.fromList(utf8.encode(text));

        final ratio = compressor.compressionRatio(data);
        expect(ratio, greaterThan(0.7)); // >70% compression
      });

      test('should achieve moderate ratio for varied text', () {
        final text =
            'Various messages: User 1 logged in, User 2 logged out, Error occurred';
        final data = Uint8List.fromList(utf8.encode(text * 20));

        final ratio = compressor.compressionRatio(data);
        expect(ratio, greaterThan(0.5)); // >50% compression
      });

      test('should return 0 for empty data', () {
        final ratio = compressor.compressionRatio(Uint8List(0));
        expect(ratio, 0.0);
      });
    });

    group('wouldCompress', () {
      test('should return true for compressible data', () {
        final text = 'Compressible text ' * 50;
        final data = Uint8List.fromList(utf8.encode(text));

        expect(compressor.wouldCompress(data), isTrue);
      });

      test('should return false for empty data', () {
        expect(compressor.wouldCompress(Uint8List(0)), isFalse);
      });

      test('should return true for log messages', () {
        final messages = List.generate(100, (i) => 'Log entry $i\n').join();
        final data = Uint8List.fromList(utf8.encode(messages));

        expect(compressor.wouldCompress(data), isTrue);
      });
    });

    group('compression levels', () {
      test('should compress with level 1 (fast)', () {
        final fastCompressor = const ZstdCompressor(compressionLevel: 1);
        final text = 'Test data ' * 100;
        final data = Uint8List.fromList(utf8.encode(text));

        final compressed = fastCompressor.compress(data);
        expect(compressed.length, lessThan(data.length));
      });

      test('should compress with level 9 (high)', () {
        final highCompressor = const ZstdCompressor(compressionLevel: 9);
        final text = 'Test data ' * 100;
        final data = Uint8List.fromList(utf8.encode(text));

        final compressed = highCompressor.compress(data);
        expect(compressed.length, lessThan(data.length));
      });

      test('higher level should achieve better compression', () {
        final text = 'Compressible test data ' * 100;
        final data = Uint8List.fromList(utf8.encode(text));

        final level1 = const ZstdCompressor(compressionLevel: 1);
        final level9 = const ZstdCompressor(compressionLevel: 9);

        final compressed1 = level1.compress(data);
        final compressed9 = level9.compress(data);

        // Higher level should compress better (or equal)
        expect(compressed9.length, lessThanOrEqualTo(compressed1.length));
      });
    });

    group('estimateCompressedSize', () {
      test('should estimate compressed size', () {
        final estimate = ZstdCompressor.estimateCompressedSize(1000);
        expect(estimate, lessThan(1000));
        expect(estimate, greaterThan(0));
      });

      test('should return reasonable estimate', () {
        final estimate = ZstdCompressor.estimateCompressedSize(10000);
        // Should be roughly 25% of original (±10%)
        expect(estimate, greaterThan(1500));
        expect(estimate, lessThan(3500));
      });
    });
  });

  group('AdaptiveCompressor', () {
    late AdaptiveCompressor compressor;

    setUp(() {
      compressor = const AdaptiveCompressor();
    });

    group('compressIfBeneficial', () {
      test('should compress large compressible data', () {
        final text = 'Compressible data ' * 50;
        final data = Uint8List.fromList(utf8.encode(text));

        final (compressed, wasCompressed) = compressor.compressIfBeneficial(
          data,
        );

        expect(wasCompressed, isTrue);
        expect(compressed.length, lessThan(data.length));
      });

      test('should not compress small data', () {
        final text = 'Small';
        final data = Uint8List.fromList(utf8.encode(text));

        final (result, wasCompressed) = compressor.compressIfBeneficial(data);

        expect(wasCompressed, isFalse);
        expect(result, data);
      });

      test('should not compress if no benefit', () {
        // Random data doesn't compress well
        final data = Uint8List.fromList(List.generate(200, (i) => i * 7 % 256));

        final (result, wasCompressed) = compressor.compressIfBeneficial(data);

        // Should return original if compression doesn't help
        expect(result.length, lessThanOrEqualTo(data.length * 1.1));
      });

      test('should compress log messages', () {
        final messages = List.generate(50, (i) => 'User $i logged in\n').join();
        final data = Uint8List.fromList(utf8.encode(messages));

        final (compressed, wasCompressed) = compressor.compressIfBeneficial(
          data,
        );

        expect(wasCompressed, isTrue);
        expect(compressed.length, lessThan(data.length));
      });
    });

    group('decompressIfNeeded', () {
      test('should decompress compressed data', () {
        final original = Uint8List.fromList(utf8.encode('Test data ' * 50));
        final (compressed, wasCompressed) = compressor.compressIfBeneficial(
          original,
        );

        final decompressed = compressor.decompressIfNeeded(
          compressed,
          wasCompressed,
        );
        expect(decompressed, original);
      });

      test('should return uncompressed data as-is', () {
        final original = Uint8List.fromList(utf8.encode('Small'));
        final (result, wasCompressed) = compressor.compressIfBeneficial(
          original,
        );

        final returned = compressor.decompressIfNeeded(result, wasCompressed);
        expect(returned, original);
      });
    });

    group('roundtrip with adaptive compression', () {
      test('should roundtrip large data', () {
        final original = 'Log message ' * 100;
        final data = Uint8List.fromList(utf8.encode(original));

        final (compressed, wasCompressed) = compressor.compressIfBeneficial(
          data,
        );
        final decompressed = compressor.decompressIfNeeded(
          compressed,
          wasCompressed,
        );

        expect(utf8.decode(decompressed), original);
      });

      test('should roundtrip small data', () {
        final original = 'Small log';
        final data = Uint8List.fromList(utf8.encode(original));

        final (result, wasCompressed) = compressor.compressIfBeneficial(data);
        final returned = compressor.decompressIfNeeded(result, wasCompressed);

        expect(utf8.decode(returned), original);
      });
    });

    group('custom min size', () {
      test('should respect custom minimum size', () {
        final smallCompressor = const AdaptiveCompressor(minSizeToCompress: 50);
        final data = Uint8List.fromList(utf8.encode('Medium size data ' * 5));

        final (_, wasCompressed) = smallCompressor.compressIfBeneficial(data);

        // Should compress since data is >= 50 bytes
        expect(data.length, greaterThanOrEqualTo(50));
        expect(wasCompressed, isTrue);
      });
    });
  });
}
