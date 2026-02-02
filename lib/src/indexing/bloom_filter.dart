import 'dart:math' as math;
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'dart:convert';

/// Probabilistic set membership testing with fast negative lookups.
///
/// [BloomFilter] is a space-efficient data structure that tests whether an
/// element is a member of a set. It guarantees no false negatives but allows
/// false positives with a configurable rate.
///
/// ## Characteristics
///
/// - **False positives**: Possible (may say "might be present" when it's not)
/// - **False negatives**: Impossible (if it says "not present", it's definitely not)
/// - **Space**: ~10 bits per element for 1% false positive rate
/// - **Speed**: O(k) where k is number of hash functions (typically 3-7)
///
/// ## Usage Example
///
/// ```dart
/// import 'package:ctls_logging/ctls_logging.dart';
///
/// // Create filter for 1000 elements with 1% false positive rate
/// final filter = BloomFilter.optimal(
///   expectedElements: 1000,
///   falsePositiveRate: 0.01,
/// );
///
/// // Add elements
/// filter.add('error-tag');
/// filter.add('warning-tag');
///
/// // Check membership
/// if (filter.mightContain('error-tag')) {
///   print('Tag might be present (could be false positive)');
/// }
///
/// if (!filter.mightContain('debug-tag')) {
///   print('Tag definitely not present - skip search');
/// }
/// ```
///
/// Used internally by CTLS for fast tag existence checks before searching.
class BloomFilter {
  final Uint8List _bits;
  final int _bitCount;
  final int _hashCount;

  /// Creates a bloom filter with specified parameters.
  ///
  /// Requires manual calculation of optimal [bitCount] and [hashCount].
  /// Consider using [BloomFilter.optimal] for automatic optimization.
  BloomFilter({required int bitCount, required int hashCount})
      : _bitCount = bitCount,
        _hashCount = hashCount,
        _bits = Uint8List((bitCount + 7) ~/ 8);

  /// Creates an optimally-sized bloom filter for expected usage.
  ///
  /// Automatically calculates optimal bit count and hash function count
  /// based on expected element count and desired false positive rate.
  ///
  /// - [expectedElements]: How many items you'll add to the filter
  /// - [falsePositiveRate]: Desired false positive rate (default: 0.01 = 1%)
  ///
  /// Example:
  /// ```dart
  /// // 10,000 tags with 0.5% false positive rate
  /// final filter = BloomFilter.optimal(
  ///   expectedElements: 10000,
  ///   falsePositiveRate: 0.005,
  /// );
  /// ```
  factory BloomFilter.optimal({
    required int expectedElements,
    double falsePositiveRate = 0.01,
  }) {
    // Calculate optimal bit count: m = -n * ln(p) / (ln(2)^2)
    final n = expectedElements.toDouble();
    final p = falsePositiveRate;
    final ln2 = math.log(2);
    final m = ((-n * math.log(p)) / (ln2 * ln2)).ceil();

    // Calculate optimal hash count: k = m/n * ln(2)
    final k = ((m / n) * ln2).ceil().clamp(1, 10);

    return BloomFilter(bitCount: m, hashCount: k);
  }

  /// Adds an element to the bloom filter.
  ///
  /// Once added, [mightContain] will return `true` for this element
  /// (though false positives are possible for other elements).
  ///
  /// Example:
  /// ```dart
  /// filter.add('my-tag');
  /// ```
  void add(String element) {
    final hashes = _computeHashes(element);
    for (final hash in hashes) {
      _setBit(hash);
    }
  }

  /// Tests whether an element might be in the set.
  ///
  /// Returns:
  /// - `true`: Element MIGHT be present (could be false positive)
  /// - `false`: Element is DEFINITELY NOT present (guaranteed)
  ///
  /// Use the negative case to skip expensive operations:
  /// ```dart
  /// if (!filter.mightContain('rare-tag')) {
  ///   // Skip searching - tag definitely not in this block
  ///   return [];
  /// }
  /// // Tag might be present, search the block
  /// ```
  bool mightContain(String element) {
    final hashes = _computeHashes(element);
    for (final hash in hashes) {
      if (!_getBit(hash)) {
        return false; // Definitely not in set
      }
    }
    return true; // Might be in set
  }

  /// Clears all bits (empties the filter)
  void clear() {
    _bits.fillRange(0, _bits.length, 0);
  }

  /// Returns the number of bits set (approximate count)
  int get setBitCount {
    var count = 0;
    for (var i = 0; i < _bitCount; i++) {
      if (_getBit(i)) count++;
    }
    return count;
  }

  /// Estimates the number of elements added
  ///
  /// Uses formula: n = -(m/k) * ln(1 - X/m)
  /// where X is the number of set bits
  double get estimatedElementCount {
    final m = _bitCount.toDouble();
    final k = _hashCount.toDouble();
    final x = setBitCount.toDouble();

    if (x == 0) return 0.0;
    if (x == m) return double.infinity;

    return -(m / k) * math.log(1 - x / m);
  }

  /// Gets current false positive probability
  double get falsePositiveProbability {
    final m = _bitCount.toDouble();
    final k = _hashCount.toDouble();
    final n = estimatedElementCount;

    if (n == 0) return 0.0;

    // p = (1 - e^(-kn/m))^k
    final exponent = (-k * n) / m;
    return math.pow(1 - math.exp(exponent), k).toDouble();
  }

  /// Serializes bloom filter to bytes
  Uint8List toBytes() {
    final buffer = BytesBuilder();

    // Write metadata (12 bytes)
    final metadata = Uint8List(12);
    final view = ByteData.view(metadata.buffer);
    view.setUint32(0, _bitCount, Endian.big);
    view.setUint32(4, _hashCount, Endian.big);
    view.setUint32(8, _bits.length, Endian.big);
    buffer.add(metadata);

    // Write bit array
    buffer.add(_bits);

    return buffer.toBytes();
  }

  /// Deserializes bloom filter from bytes
  factory BloomFilter.fromBytes(Uint8List bytes) {
    if (bytes.length < 12) {
      throw ArgumentError('Invalid bloom filter data: too small');
    }

    final view = ByteData.view(bytes.buffer, bytes.offsetInBytes);
    final bitCount = view.getUint32(0, Endian.big);
    final hashCount = view.getUint32(4, Endian.big);
    final bitsLength = view.getUint32(8, Endian.big);

    if (bytes.length != 12 + bitsLength) {
      throw ArgumentError('Invalid bloom filter data: size mismatch');
    }

    final filter = BloomFilter(bitCount: bitCount, hashCount: hashCount);

    // Copy bit array
    filter._bits.setRange(0, bitsLength, bytes, 12);

    return filter;
  }

  // Internal methods

  void _setBit(int index) {
    final byteIndex = index ~/ 8;
    final bitIndex = index % 8;
    _bits[byteIndex] |= (1 << bitIndex);
  }

  bool _getBit(int index) {
    final byteIndex = index ~/ 8;
    final bitIndex = index % 8;
    return (_bits[byteIndex] & (1 << bitIndex)) != 0;
  }

  List<int> _computeHashes(String element) {
    // Use double hashing: h1 + i*h2
    final bytes = utf8.encode(element);

    // Hash 1: MD5
    final hash1 = md5.convert(bytes);
    final h1 = _bytesToInt(hash1.bytes);

    // Hash 2: SHA1 (first 8 bytes)
    final hash2 = sha1.convert(bytes);
    final h2 = _bytesToInt(hash2.bytes.sublist(0, 8));

    // Generate k hashes using double hashing
    final hashes = <int>[];
    for (var i = 0; i < _hashCount; i++) {
      final hash = (h1 + i * h2).abs() % _bitCount;
      hashes.add(hash);
    }

    return hashes;
  }

  int _bytesToInt(List<int> bytes) {
    var result = 0;
    for (var i = 0; i < bytes.length && i < 8; i++) {
      result = (result << 8) | bytes[i];
    }
    return result;
  }
}
