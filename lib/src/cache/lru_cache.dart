import 'dart:collection';

/// Generic LRU (Least Recently Used) cache with automatic eviction.
///
/// [LRUCache] is a fixed-capacity cache that automatically removes the least
/// recently accessed items when full. Tracks hit/miss statistics for performance
/// monitoring.
///
/// ## Features
///
/// - **Automatic eviction**: Removes oldest items when capacity reached
/// - **Access tracking**: Records hits, misses, and hit rates
/// - **Efficient updates**: O(1) get/put operations
/// - **Generic types**: Works with any key/value types
///
/// ## Usage Example
///
/// ```dart
/// import 'package:ctls_logging/ctls_logging.dart';
///
/// // Create cache for 100 items
/// final cache = LRUCache<String, LogEntry>(capacity: 100);
///
/// // Add items
/// cache.put('log1', entry1);
/// cache.put('log2', entry2);
///
/// // Retrieve items (updates access order)
/// final entry = cache.get('log1');
///
/// // Check statistics
/// print('Hit rate: ${(cache.hitRate * 100).toStringAsFixed(1)}%');
/// print('Cache size: ${cache.size}/${cache.capacity}');
/// ```
///
/// Used internally by CTLS for caching frequently accessed blocks and indexes.
class LRUCache<K, V> {
  final int _capacity;
  final LinkedHashMap<K, V> _cache = LinkedHashMap();

  int _hits = 0;
  int _misses = 0;

  /// Creates an LRU cache with the specified capacity.
  ///
  /// The [capacity] must be positive. When the cache reaches capacity,
  /// the least recently used item is automatically evicted.
  ///
  /// Example:
  /// ```dart
  /// final cache = LRUCache<int, String>(capacity: 50);
  /// ```
  ///
  /// Throws [ArgumentError] if capacity is not positive.
  LRUCache({required int capacity}) : _capacity = capacity {
    if (capacity <= 0) {
      throw ArgumentError('Capacity must be positive');
    }
  }

  /// Retrieves a value from the cache.
  ///
  /// Returns the value associated with [key], or `null` if not found.
  /// Accessing an item marks it as recently used, preventing eviction.
  /// Increments hit count if found, miss count if not.
  ///
  /// Example:
  /// ```dart
  /// final value = cache.get('myKey');
  /// if (value != null) {
  ///   print('Cache hit!');
  /// }
  /// ```
  V? get(K key) {
    final value = _cache.remove(key);
    if (value != null) {
      _cache[key] = value; // Re-insert to mark as recently used
      _hits++;
      return value;
    }
    _misses++;
    return null;
  }

  /// Stores a value in the cache.
  ///
  /// Adds or updates the value for [key], marking it as most recently used.
  /// If the cache is at capacity, automatically evicts the least recently
  /// used item first.
  ///
  /// Example:
  /// ```dart
  /// cache.put('key1', value1);
  /// cache.put('key2', value2);
  /// // If cache is full, oldest item is removed
  /// ```
  void put(K key, V value) {
    // Remove if already exists (will re-add as most recent)
    _cache.remove(key);

    // Add to cache
    _cache[key] = value;

    // Evict oldest if over capacity
    if (_cache.length > _capacity) {
      _cache.remove(_cache.keys.first);
    }
  }

  /// Checks if a key exists in the cache.
  ///
  /// Returns `true` if the key is present, `false` otherwise.
  /// Does not affect access order or statistics.
  bool containsKey(K key) {
    return _cache.containsKey(key);
  }

  /// Removes and returns a value from the cache.
  ///
  /// Returns the removed value, or `null` if the key was not found.
  V? remove(K key) {
    return _cache.remove(key);
  }

  /// Removes all items from the cache and resets statistics.
  void clear() {
    _cache.clear();
    _hits = 0;
    _misses = 0;
  }

  /// The current number of items stored in the cache.
  int get size => _cache.length;

  /// The maximum number of items this cache can hold.
  int get capacity => _capacity;

  /// Returns `true` if the cache contains no items.
  bool get isEmpty => _cache.isEmpty;

  /// Returns `true` if the cache is at maximum capacity.
  bool get isFull => _cache.length >= _capacity;

  /// Total number of successful cache lookups.
  int get hits => _hits;

  /// Total number of failed cache lookups.
  int get misses => _misses;

  /// Total number of cache accesses (hits + misses).
  int get accesses => _hits + _misses;

  /// Cache hit rate as a value between 0.0 (no hits) and 1.0 (all hits).
  double get hitRate {
    if (accesses == 0) return 0.0;
    return _hits / accesses;
  }

  /// Cache miss rate as a value between 0.0 (no misses) and 1.0 (all misses).
  double get missRate {
    if (accesses == 0) return 0.0;
    return _misses / accesses;
  }

  /// Resets hit and miss counters to zero.
  ///
  /// Does not clear cached items, only statistics.
  void resetStats() {
    _hits = 0;
    _misses = 0;
  }

  /// Returns all cache keys in access order (least recent first, most recent last).
  ///
  /// This can be used to iterate over the cache keys in the order they were last accessed.
  Iterable<K> get keys => _cache.keys;

  /// Returns all cache values in access order (least recent first, most recent last).
  ///
  /// This can be used to iterate over the cache values in the order they were last accessed.
  Iterable<V> get values => _cache.values;

  @override
  String toString() {
    return 'LRUCache(size: $size/$capacity, hits: $hits, misses: $misses, hitRate: ${(hitRate * 100).toStringAsFixed(1)}%)';
  }
}
