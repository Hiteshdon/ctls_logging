/// High-performance columnar log storage system with adaptive tiering.
///
/// CTLS (Columnar Time-Series Log Storage) is a pure Dart package providing:
/// - **Ultra-fast writes** - Columnar buffering with <1μs per log entry
/// - **Zero-copy reads** - Direct memory access without deserialization
/// - **Adaptive tiering** - Automatic hot/warm/cold data movement
/// - **Smart compression** - RLE, bitmap, dictionary, and ZSTD compression
/// - **Advanced indexing** - Bloom filters and inverted index for fast searches
/// - **Query optimization** - Selectivity-based execution planning
/// - **Parallel search** - Multi-core concurrent query processing
/// - **Progressive streaming** - Real-time result delivery
///
/// ## Quick Start
///
/// ```dart
/// import 'package:ctls_logging/ctls_logging.dart';
///
/// // Write logs
/// final config = CTLSConfig(logDirectory: '/path/to/logs');
/// final writer = CTLSWriter(config: config);
/// writer.write(LogEntry(
///   timestamp: DateTime.now(),
///   level: LogLevel.info,
///   tag: 'MyApp',
///   message: 'User logged in',
/// ));
/// await writer.flush();
///
/// // Search logs
/// final reader = CTLSReader();
/// final criteria = SearchCriteria(
///   levels: {LogLevel.error},
///   startTime: DateTime.now().subtract(Duration(hours: 1)),
/// );
/// final results = await reader.search(blockFiles, criteria);
/// ```
///
/// See README.md for complete documentation.
library ctls_logging;

// Core storage
export 'src/ctls_writer.dart';
export 'src/ctls_reader.dart';
export 'src/ctls_config.dart';
export 'src/ctls_block_header.dart';

// Models
export 'src/models/log_entry.dart';

// Encoding
export 'src/encoding/varint.dart';
export 'src/encoding/delta.dart';

// Compression
export 'src/compression/rle_encoder.dart';
export 'src/compression/pattern_extractor.dart';
export 'src/compression/zstd_compressor.dart';

// Indexing
export 'src/indexing/bloom_filter.dart';
export 'src/indexing/inverted_index.dart';

// Integrity
export 'src/integrity/checksum.dart';

// Search
export 'src/search/search_criteria.dart';
export 'src/search/parallel_search.dart';
export 'src/search/streaming_search.dart';
export 'src/search/query_planner.dart';

// Caching
export 'src/cache/lru_cache.dart';

// Tiering
export 'src/tiering/tier_definition.dart';
export 'src/tiering/access_tracker.dart';
export 'src/tiering/tier_manager.dart';
export 'src/tiering/tier_statistics.dart';
export 'src/tiering/statistics_collector.dart';

// Export
export 'src/export/log_exporter.dart';
