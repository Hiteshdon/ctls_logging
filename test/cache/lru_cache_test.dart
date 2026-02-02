import 'package:test/test.dart';
import 'package:ctls_logging/src/cache/lru_cache.dart';

void main() {
  group('LRUCache', () {
    group('initialization', () {
      test('should create cache with valid capacity', () {
        final cache = LRUCache<String, int>(capacity: 10);
        expect(cache.capacity, 10);
        expect(cache.size, 0);
        expect(cache.isEmpty, isTrue);
      });

      test('should throw on zero capacity', () {
        expect(() => LRUCache<String, int>(capacity: 0), throwsArgumentError);
      });

      test('should throw on negative capacity', () {
        expect(() => LRUCache<String, int>(capacity: -1), throwsArgumentError);
      });
    });

    group('basic operations', () {
      test('should put and get values', () {
        final cache = LRUCache<String, int>(capacity: 3);

        cache.put('a', 1);
        cache.put('b', 2);
        cache.put('c', 3);

        expect(cache.get('a'), 1);
        expect(cache.get('b'), 2);
        expect(cache.get('c'), 3);
        expect(cache.size, 3);
      });

      test('should return null for missing keys', () {
        final cache = LRUCache<String, int>(capacity: 3);
        expect(cache.get('missing'), isNull);
      });

      test('should overwrite existing values', () {
        final cache = LRUCache<String, int>(capacity: 3);

        cache.put('a', 1);
        cache.put('a', 10);

        expect(cache.get('a'), 10);
        expect(cache.size, 1);
      });

      test('should check key existence', () {
        final cache = LRUCache<String, int>(capacity: 3);

        cache.put('a', 1);

        expect(cache.containsKey('a'), isTrue);
        expect(cache.containsKey('b'), isFalse);
      });

      test('should remove values', () {
        final cache = LRUCache<String, int>(capacity: 3);

        cache.put('a', 1);
        cache.put('b', 2);

        final removed = cache.remove('a');

        expect(removed, 1);
        expect(cache.get('a'), isNull);
        expect(cache.size, 1);
      });

      test('should clear cache', () {
        final cache = LRUCache<String, int>(capacity: 3);

        cache.put('a', 1);
        cache.put('b', 2);
        cache.put('c', 3);

        cache.clear();

        expect(cache.isEmpty, isTrue);
        expect(cache.size, 0);
      });
    });

    group('LRU eviction', () {
      test('should evict oldest when capacity exceeded', () {
        final cache = LRUCache<String, int>(capacity: 3);

        cache.put('a', 1);
        cache.put('b', 2);
        cache.put('c', 3);
        cache.put('d', 4); // Exceeds capacity, should evict 'a'

        expect(cache.get('a'), isNull); // Evicted
        expect(cache.get('b'), 2);
        expect(cache.get('c'), 3);
        expect(cache.get('d'), 4);
        expect(cache.size, 3);
      });

      test('should update access order on get', () {
        final cache = LRUCache<String, int>(capacity: 3);

        cache.put('a', 1);
        cache.put('b', 2);
        cache.put('c', 3);

        // Access 'a' to mark it as recently used
        cache.get('a');

        // Add new item, should evict 'b' (oldest)
        cache.put('d', 4);

        expect(cache.get('a'), 1); // Still present
        expect(cache.get('b'), isNull); // Evicted
        expect(cache.get('c'), 3);
        expect(cache.get('d'), 4);
      });

      test('should update access order on put existing key', () {
        final cache = LRUCache<String, int>(capacity: 3);

        cache.put('a', 1);
        cache.put('b', 2);
        cache.put('c', 3);

        // Update 'a' to mark it as recently used
        cache.put('a', 10);

        // Add new item, should evict 'b' (oldest)
        cache.put('d', 4);

        expect(cache.get('a'), 10); // Still present, updated
        expect(cache.get('b'), isNull); // Evicted
        expect(cache.get('c'), 3);
        expect(cache.get('d'), 4);
      });

      test('should maintain LRU order with complex access pattern', () {
        final cache = LRUCache<String, int>(capacity: 3);

        cache.put('a', 1);
        cache.put('b', 2);
        cache.put('c', 3);

        cache.get('a'); // a is now most recent
        cache.get('b'); // b is now most recent

        cache.put('d', 4); // Should evict 'c'

        expect(cache.get('a'), 1);
        expect(cache.get('b'), 2);
        expect(cache.get('c'), isNull); // Evicted
        expect(cache.get('d'), 4);
      });
    });

    group('statistics', () {
      test('should track hits and misses', () {
        final cache = LRUCache<String, int>(capacity: 3);

        cache.put('a', 1);

        cache.get('a'); // Hit
        cache.get('b'); // Miss
        cache.get('a'); // Hit
        cache.get('c'); // Miss

        expect(cache.hits, 2);
        expect(cache.misses, 2);
        expect(cache.accesses, 4);
      });

      test('should calculate hit rate', () {
        final cache = LRUCache<String, int>(capacity: 3);

        cache.put('a', 1);
        cache.put('b', 2);

        cache.get('a'); // Hit
        cache.get('a'); // Hit
        cache.get('b'); // Hit
        cache.get('c'); // Miss

        expect(cache.hitRate, 0.75); // 3/4
        expect(cache.missRate, 0.25); // 1/4
      });

      test('should handle zero accesses', () {
        final cache = LRUCache<String, int>(capacity: 3);

        expect(cache.hitRate, 0.0);
        expect(cache.missRate, 0.0);
      });

      test('should reset statistics', () {
        final cache = LRUCache<String, int>(capacity: 3);

        cache.put('a', 1);
        cache.get('a');
        cache.get('b');

        cache.resetStats();

        expect(cache.hits, 0);
        expect(cache.misses, 0);
        expect(cache.accesses, 0);
      });

      test('should preserve data when resetting stats', () {
        final cache = LRUCache<String, int>(capacity: 3);

        cache.put('a', 1);
        cache.put('b', 2);

        cache.resetStats();

        expect(cache.get('a'), 1);
        expect(cache.get('b'), 2);
        expect(cache.size, 2);
      });

      test('should clear stats on clear', () {
        final cache = LRUCache<String, int>(capacity: 3);

        cache.put('a', 1);
        cache.get('a');
        cache.get('b');

        cache.clear();

        expect(cache.hits, 0);
        expect(cache.misses, 0);
      });
    });

    group('capacity management', () {
      test('should report full status', () {
        final cache = LRUCache<String, int>(capacity: 2);

        expect(cache.isFull, isFalse);

        cache.put('a', 1);
        expect(cache.isFull, isFalse);

        cache.put('b', 2);
        expect(cache.isFull, isTrue);
      });

      test('should work with capacity of 1', () {
        final cache = LRUCache<String, int>(capacity: 1);

        cache.put('a', 1);
        expect(cache.get('a'), 1);

        cache.put('b', 2); // Should evict 'a'
        expect(cache.get('a'), isNull);
        expect(cache.get('b'), 2);
      });

      test('should work with large capacity', () {
        final cache = LRUCache<int, int>(capacity: 1000);

        for (var i = 0; i < 1000; i++) {
          cache.put(i, i * 2);
        }

        expect(cache.size, 1000);
        expect(cache.isFull, isTrue);

        // Add one more, should evict first (0)
        cache.put(1000, 2000);

        expect(cache.get(0), isNull);
        expect(cache.get(1000), 2000);
        expect(cache.size, 1000);
      });
    });

    group('keys and values', () {
      test('should return keys in access order', () {
        final cache = LRUCache<String, int>(capacity: 3);

        cache.put('a', 1);
        cache.put('b', 2);
        cache.put('c', 3);

        final keys = cache.keys.toList();
        expect(keys, ['a', 'b', 'c']);
      });

      test('should return values in access order', () {
        final cache = LRUCache<String, int>(capacity: 3);

        cache.put('a', 1);
        cache.put('b', 2);
        cache.put('c', 3);

        final values = cache.values.toList();
        expect(values, [1, 2, 3]);
      });

      test('should update order when accessing', () {
        final cache = LRUCache<String, int>(capacity: 3);

        cache.put('a', 1);
        cache.put('b', 2);
        cache.put('c', 3);

        cache.get('a'); // Move 'a' to end

        final keys = cache.keys.toList();
        expect(keys, ['b', 'c', 'a']);
      });
    });

    group('toString', () {
      test('should provide useful string representation', () {
        final cache = LRUCache<String, int>(capacity: 10);

        cache.put('a', 1);
        cache.put('b', 2);
        cache.get('a');
        cache.get('c');

        final str = cache.toString();
        expect(str, contains('2/10')); // size/capacity
        expect(str, contains('hits'));
        expect(str, contains('misses'));
      });
    });

    group('edge cases', () {
      test('should handle null values', () {
        final cache = LRUCache<String, int?>(capacity: 3);

        cache.put('a', null);

        // Note: get returns null for both missing keys and null values
        // containsKey distinguishes between them
        expect(cache.containsKey('a'), isTrue);
        expect(cache.get('a'), isNull);
      });

      test('should handle complex types', () {
        final cache = LRUCache<String, List<int>>(capacity: 3);

        cache.put('a', [1, 2, 3]);
        cache.put('b', [4, 5, 6]);

        expect(cache.get('a'), [1, 2, 3]);
        expect(cache.get('b'), [4, 5, 6]);
      });
    });
  });
}
