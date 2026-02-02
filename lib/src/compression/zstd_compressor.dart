import 'dart:io';
import 'dart:typed_data';

/// GZip-based compression for high-ratio data compression.
///
/// [ZstdCompressor] provides general-purpose compression using GZip from `dart:io`.
/// Named "Zstd" for future compatibility when ZSTD becomes available in Dart,
/// but currently uses GZip which is readily available and provides 70-80%
/// compression on typical text data.
///
/// ## Compression Characteristics
///
/// - **Ratio**: 70-80% compression on text (varies by data)
/// - **Speed**: Fast decompression, moderate compression
/// - **Level**: 0-9, higher = better compression but slower
///
/// ## Usage Example
///
/// ```dart
/// import 'package:ctls_logging/ctls_logging.dart';
///
/// final compressor = ZstdCompressor(compressionLevel: 6);
///
/// // Compress data
/// final data = Uint8List.fromList(utf8.encode('Log message text...'));
/// final compressed = compressor.compress(data);
/// print('Compressed to ${compressed.length} bytes');
///
/// // Decompress
/// final decompressed = compressor.decompress(compressed);
/// ```
///
/// Used internally by CTLS for message column compression.
class ZstdCompressor {
  /// Compression level from 0 (fastest) to 9 (best compression).
  ///
  /// Default is 6, which provides balanced speed and compression ratio.
  final int compressionLevel;

  /// Creates a compressor with the specified compression level.
  ///
  /// Higher levels provide better compression but take longer.
  const ZstdCompressor({this.compressionLevel = 6});

  /// Compresses data using GZip.
  ///
  /// Returns empty bytes if input is empty.
  ///
  /// Example:
  /// ```dart
  /// final compressed = compressor.compress(data);
  /// ```
  Uint8List compress(Uint8List data) {
    if (data.isEmpty) return Uint8List(0);

    // Use GZipCodec from dart:io
    final codec = GZipCodec(level: compressionLevel);
    final compressed = codec.encode(data);

    return Uint8List.fromList(compressed);
  }

  /// Decompresses GZip-compressed data.
  ///
  /// Returns empty bytes if input is empty.
  ///
  /// Example:
  /// ```dart
  /// final decompressed = compressor.decompress(compressed);
  /// ```
  Uint8List decompress(Uint8List compressedData) {
    if (compressedData.isEmpty) return Uint8List(0);

    // Use GZipCodec from dart:io
    final codec = GZipCodec();
    final decompressed = codec.decode(compressedData);

    return Uint8List.fromList(decompressed);
  }

  /// Calculates the compression ratio for given data.
  ///
  /// Returns a value between 0.0 (no compression) and 1.0 (100% compression).
  ///
  /// Example:
  /// ```dart
  /// final ratio = compressor.compressionRatio(data);
  /// print('Compression: ${(ratio * 100).toStringAsFixed(1)}%');
  /// ```
  double compressionRatio(Uint8List originalData) {
    if (originalData.isEmpty) return 0.0;

    final compressed = compress(originalData);
    final originalSize = originalData.length;
    final compressedSize = compressed.length;

    if (originalSize == 0) return 0.0;
    return 1.0 - (compressedSize / originalSize);
  }

  /// Checks if compression would reduce the data size.
  ///
  /// Returns `true` if the compressed data is smaller than the original.
  /// Useful for deciding whether to store compressed or uncompressed.
  bool wouldCompress(Uint8List data) {
    if (data.isEmpty) return false;

    final compressed = compress(data);
    return compressed.length < data.length;
  }

  /// Estimates compressed size without actually compressing.
  ///
  /// Uses heuristic that text typically compresses to ~25% of original size.
  /// Useful for pre-allocating buffers.
  ///
  /// Example:
  /// ```dart
  /// final estimated = ZstdCompressor.estimateCompressedSize(1000);
  /// // estimated: ~250 bytes
  /// ```
  static int estimateCompressedSize(int originalSize) {
    return (originalSize * 0.25).ceil(); // Assume 75% compression
  }
}

/// Adaptive compression that only compresses when beneficial.
///
/// [AdaptiveCompressor] automatically decides whether to compress data based
/// on size and compression effectiveness. Avoids compressing small data or
/// data that doesn't compress well.
///
/// ## Usage Example
///
/// ```dart
/// final compressor = AdaptiveCompressor(minSizeToCompress: 100);
///
/// // Only compresses if beneficial
/// final (result, wasCompressed) = compressor.compressIfBeneficial(data);
///
/// // Decompress only if needed
/// final original = compressor.decompressIfNeeded(result, wasCompressed);
/// ```
class AdaptiveCompressor {
  final ZstdCompressor _compressor;

  /// Minimum data size (in bytes) to attempt compression.
  ///
  /// Data smaller than this won't be compressed due to overhead.
  /// Default: 100 bytes
  final int minSizeToCompress;

  const AdaptiveCompressor({
    ZstdCompressor? compressor,
    this.minSizeToCompress = 100,
  }) : _compressor = compressor ?? const ZstdCompressor();

  /// Compresses data only if it provides size benefit.
  ///
  /// Returns a tuple `(data, wasCompressed)` where:
  /// - `data`: Compressed or original data
  /// - `wasCompressed`: `true` if data was compressed
  ///
  /// Compression is skipped if:
  /// - Data is smaller than [minSizeToCompress]
  /// - Compressed size is not at least 5% smaller
  (Uint8List, bool) compressIfBeneficial(Uint8List data) {
    // Don't compress if too small
    if (data.length < minSizeToCompress) {
      return (data, false);
    }

    // Try compression
    final compressed = _compressor.compress(data);

    // Only use if it actually compressed (with 5% safety margin)
    if (compressed.length < data.length * 0.95) {
      return (compressed, true);
    }

    // No benefit, return original
    return (data, false);
  }

  /// Decompresses data only if it was previously compressed.
  ///
  /// If [wasCompressed] is `false`, returns data unchanged.
  /// Otherwise decompresses using the internal compressor.
  Uint8List decompressIfNeeded(Uint8List data, bool wasCompressed) {
    if (!wasCompressed) {
      return data;
    }

    return _compressor.decompress(data);
  }
}
