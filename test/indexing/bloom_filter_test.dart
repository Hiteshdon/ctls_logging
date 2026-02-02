import 'dart:typed_data';
import 'package:test/test.dart';
import 'package:ctls_logging/src/indexing/bloom_filter.dart';

void main() {
  group('BloomFilter', () {
    group('basic operations', () {
      test('should create filter with specified parameters', () {
        final filter = BloomFilter(bitCount: 1000, hashCount: 3);
        expect(filter.setBitCount, 0);
      });

      test('should add element', () {
        final filter = BloomFilter(bitCount: 1000, hashCount: 3);
        filter.add('test');
        expect(filter.setBitCount, greaterThan(0));
      });

      test('should detect added element', () {
        final filter = BloomFilter(bitCount: 1000, hashCount: 3);
        filter.add('test');
        expect(filter.mightContain('test'), isTrue);
      });

      test('should not detect unadded element', () {
        final filter = BloomFilter(bitCount: 1000, hashCount: 3);
        filter.add('test');
        expect(filter.mightContain('different'), isFalse);
      });

      test('should clear filter', () {
        final filter = BloomFilter(bitCount: 1000, hashCount: 3);
        filter.add('test1');
        filter.add('test2');

        filter.clear();

        expect(filter.setBitCount, 0);
        expect(filter.mightContain('test1'), isFalse);
      });
    });

    group('optimal factory', () {
      test('should create optimal filter', () {
        final filter = BloomFilter.optimal(
          expectedElements: 100,
          falsePositiveRate: 0.01,
        );

        expect(filter.setBitCount, 0);
      });

      test('should respect false positive rate', () {
        final filter = BloomFilter.optimal(
          expectedElements: 1000,
          falsePositiveRate: 0.01, // 1% false positive rate
        );

        // Add 1000 elements
        for (var i = 0; i < 1000; i++) {
          filter.add('element_$i');
        }

        // Test false positive rate with elements not added
        var falsePositives = 0;
        const testCount = 1000;
        for (var i = 1000; i < 1000 + testCount; i++) {
          if (filter.mightContain('element_$i')) {
            falsePositives++;
          }
        }

        final actualRate = falsePositives / testCount;
        // Should be close to 1% (allow 5% margin)
        expect(actualRate, lessThan(0.06));
      });
    });

    group('multiple elements', () {
      test('should handle multiple adds', () {
        final filter = BloomFilter(bitCount: 10000, hashCount: 3);

        for (var i = 0; i < 100; i++) {
          filter.add('element_$i');
        }

        for (var i = 0; i < 100; i++) {
          expect(filter.mightContain('element_$i'), isTrue);
        }
      });

      test('should minimize false positives', () {
        final filter = BloomFilter.optimal(
          expectedElements: 100,
          falsePositiveRate: 0.01,
        );

        // Add elements
        for (var i = 0; i < 100; i++) {
          filter.add('test_$i');
        }

        // Verify added elements
        for (var i = 0; i < 100; i++) {
          expect(filter.mightContain('test_$i'), isTrue);
        }

        // Test elements not added
        var falsePositives = 0;
        for (var i = 100; i < 200; i++) {
          if (filter.mightContain('test_$i')) {
            falsePositives++;
          }
        }

        // Should have low false positive rate
        expect(falsePositives, lessThan(10)); // <10% for 100 elements
      });
    });

    group('statistics', () {
      test('should estimate element count', () {
        final filter = BloomFilter.optimal(
          expectedElements: 100,
          falsePositiveRate: 0.01,
        );

        for (var i = 0; i < 50; i++) {
          filter.add('element_$i');
        }

        final estimate = filter.estimatedElementCount;
        // Should be roughly 50 (±30%)
        expect(estimate, greaterThan(30));
        expect(estimate, lessThan(80));
      });

      test('should report zero for empty filter', () {
        final filter = BloomFilter(bitCount: 1000, hashCount: 3);
        expect(filter.estimatedElementCount, 0.0);
      });

      test('should count set bits', () {
        final filter = BloomFilter(bitCount: 1000, hashCount: 3);

        filter.add('test1');
        final count1 = filter.setBitCount;

        filter.add('test2');
        final count2 = filter.setBitCount;

        expect(count2, greaterThanOrEqualTo(count1));
      });
    });

    group('serialization', () {
      test('should serialize to bytes', () {
        final filter = BloomFilter(bitCount: 1000, hashCount: 3);
        filter.add('test1');
        filter.add('test2');

        final bytes = filter.toBytes();
        expect(bytes, isNotEmpty);
        expect(bytes.length, greaterThan(12)); // Header + bits
      });

      test('should deserialize from bytes', () {
        final original = BloomFilter(bitCount: 1000, hashCount: 3);
        original.add('test1');
        original.add('test2');

        final bytes = original.toBytes();
        final deserialized = BloomFilter.fromBytes(bytes);

        expect(deserialized.mightContain('test1'), isTrue);
        expect(deserialized.mightContain('test2'), isTrue);
        expect(deserialized.mightContain('test3'), isFalse);
      });

      test('should roundtrip correctly', () {
        final original = BloomFilter.optimal(
          expectedElements: 100,
          falsePositiveRate: 0.01,
        );

        for (var i = 0; i < 50; i++) {
          original.add('element_$i');
        }

        final bytes = original.toBytes();
        final deserialized = BloomFilter.fromBytes(bytes);

        // All added elements should be detected
        for (var i = 0; i < 50; i++) {
          expect(deserialized.mightContain('element_$i'), isTrue);
        }
      });

      test('should throw on invalid data', () {
        expect(() => BloomFilter.fromBytes(Uint8List(5)), throwsArgumentError);
      });
    });

    group('log search use cases', () {
      test('should filter log messages by tag', () {
        final filter = BloomFilter.optimal(
          expectedElements: 1000,
          falsePositiveRate: 0.01,
        );

        // Add log tags
        final tags = ['Auth', 'Database', 'Network', 'UI', 'API'];
        for (final tag in tags) {
          filter.add(tag);
        }

        // Check presence
        expect(filter.mightContain('Auth'), isTrue);
        expect(filter.mightContain('Database'), isTrue);
        expect(filter.mightContain('NonExistent'), isFalse);
      });

      test('should filter by error codes', () {
        final filter = BloomFilter.optimal(
          expectedElements: 500,
          falsePositiveRate: 0.01,
        );

        // Add error codes
        for (var i = 400; i < 600; i++) {
          filter.add('ERROR_$i');
        }

        expect(filter.mightContain('ERROR_404'), isTrue);
        expect(filter.mightContain('ERROR_500'), isTrue);
        expect(filter.mightContain('ERROR_200'), isFalse);
      });

      test('should filter by user IDs', () {
        final filter = BloomFilter.optimal(
          expectedElements: 10000,
          falsePositiveRate: 0.01,
        );

        // Add user IDs
        for (var i = 1; i <= 1000; i++) {
          filter.add('user_$i');
        }

        expect(filter.mightContain('user_123'), isTrue);
        expect(filter.mightContain('user_999'), isTrue);
        expect(filter.mightContain('user_2000'), isFalse);
      });
    });

    group('edge cases', () {
      test('should handle empty string', () {
        final filter = BloomFilter(bitCount: 1000, hashCount: 3);
        filter.add('');
        expect(filter.mightContain(''), isTrue);
      });

      test('should handle special characters', () {
        final filter = BloomFilter(bitCount: 1000, hashCount: 3);
        filter.add('test@#\$%^&*()');
        expect(filter.mightContain('test@#\$%^&*()'), isTrue);
      });

      test('should handle unicode', () {
        final filter = BloomFilter(bitCount: 1000, hashCount: 3);
        filter.add('测试🎉');
        expect(filter.mightContain('测试🎉'), isTrue);
        expect(filter.mightContain('different'), isFalse);
      });

      test('should handle very long strings', () {
        final filter = BloomFilter(bitCount: 1000, hashCount: 3);
        final longString = 'a' * 10000;
        filter.add(longString);
        expect(filter.mightContain(longString), isTrue);
      });

      test('should handle duplicate adds', () {
        final filter = BloomFilter(bitCount: 1000, hashCount: 3);
        filter.add('test');
        final count1 = filter.setBitCount;

        filter.add('test'); // Add same element again
        final count2 = filter.setBitCount;

        // Bit count should remain same (idempotent)
        expect(count2, count1);
      });
    });

    group('performance characteristics', () {
      test('should be space efficient', () {
        final filter = BloomFilter.optimal(
          expectedElements: 1000,
          falsePositiveRate: 0.01,
        );

        for (var i = 0; i < 1000; i++) {
          filter.add('element_$i');
        }

        final bytes = filter.toBytes();
        // Should be much smaller than storing 1000 strings
        // ~10 bits per element = ~1250 bytes for 1000 elements
        expect(bytes.length, lessThan(2000));
      });

      test('should handle large element counts', () {
        final filter = BloomFilter.optimal(
          expectedElements: 10000,
          falsePositiveRate: 0.01,
        );

        // Add 5000 elements
        for (var i = 0; i < 5000; i++) {
          filter.add('item_$i');
        }

        // Verify some elements
        expect(filter.mightContain('item_0'), isTrue);
        expect(filter.mightContain('item_2500'), isTrue);
        expect(filter.mightContain('item_4999'), isTrue);
      });
    });
  });
}
