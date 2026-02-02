import 'dart:io';
import 'package:ctls_logging/src/search/search_criteria.dart';

/// Analyzes search queries and determines optimal execution strategy.
///
/// [QueryPlanner] examines search criteria and file characteristics to decide
/// the best way to execute a search. It estimates result counts, selectivity,
/// and recommends whether to use sequential, parallel, streaming, or batched
/// processing.
///
/// ## Usage Example
///
/// ```dart
/// import 'package:ctls_logging/ctls_logging.dart';
///
/// final planner = QueryPlanner();
/// final plan = planner.plan(blockFiles, criteria);
///
/// print('Strategy: ${plan.strategy}');
/// print('Estimated results: ${plan.estimatedResultCount}');
/// print('Selectivity: ${(plan.selectivity * 100).toStringAsFixed(1)}%');
///
/// // Use the plan to choose search method
/// if (plan.strategy == SearchStrategy.parallel) {
///   // Use ParallelSearch for better performance
/// }
/// ```
///
/// See also:
/// - [QueryPlan] for the returned plan information
/// - [SearchStrategy] for available execution strategies
class QueryPlanner {
  /// Analyzes criteria and creates an optimized query execution plan.
  ///
  /// Returns a [QueryPlan] containing the optimal search strategy, ordered
  /// file list, and performance estimates. Use this to decide which search
  /// method to use or to understand query performance.
  ///
  /// Example:
  /// ```dart
  /// final plan = planner.plan(blockFiles, criteria);
  /// if (plan.estimatedResultCount > 1000) {
  ///   print('Warning: This query may return many results');
  /// }
  /// ```
  QueryPlan plan(List<File> blockFiles, SearchCriteria criteria) {
    // Estimate selectivity (how restrictive the criteria is)
    final selectivity = _estimateSelectivity(criteria);

    // Order files by relevance
    final orderedFiles = _orderFilesByRelevance(blockFiles, criteria);

    // Determine optimal strategy
    final strategy = _determineStrategy(
      blockFiles.length,
      selectivity,
      criteria,
    );

    return QueryPlan(
      files: orderedFiles,
      strategy: strategy,
      selectivity: selectivity,
      estimatedResultCount: _estimateResultCount(
        blockFiles.length,
        selectivity,
      ),
    );
  }

  /// Estimates how selective the criteria is (0.0 = no matches, 1.0 = all matches)
  double _estimateSelectivity(SearchCriteria criteria) {
    if (criteria.matchesAll) {
      return 1.0;
    }

    var selectivity = 1.0;

    // Level filter reduces by ~50% per excluded level (4 levels total)
    if (criteria.levels.isNotEmpty) {
      selectivity *= criteria.levels.length / 4.0;
    }

    // Tag filter is highly selective (~10% per tag)
    if (criteria.tags.isNotEmpty) {
      selectivity *= 0.1 * criteria.tags.length;
    }

    // Text search is very selective (~5%)
    if (criteria.messageContains != null &&
        criteria.messageContains!.isNotEmpty) {
      selectivity *= 0.05;
    }

    // Time range filter depends on range size (estimate 50%)
    if (criteria.startTime != null || criteria.endTime != null) {
      selectivity *= 0.5;
    }

    // Clamp to reasonable range
    return selectivity.clamp(0.001, 1.0);
  }

  /// Orders files by relevance to criteria
  List<File> _orderFilesByRelevance(List<File> files, SearchCriteria criteria) {
    // For time-based queries, order by filename (contains timestamp)
    if (criteria.startTime != null || criteria.endTime != null) {
      final sorted = List<File>.from(files);
      sorted.sort((a, b) {
        // Reverse order for newest first
        return b.path.compareTo(a.path);
      });
      return sorted;
    }

    // For other queries, keep original order
    return files;
  }

  /// Determines optimal execution strategy
  SearchStrategy _determineStrategy(
    int fileCount,
    double selectivity,
    SearchCriteria criteria,
  ) {
    // Very selective queries benefit from parallel processing
    if (selectivity < 0.1 && fileCount > 4) {
      return SearchStrategy.parallel;
    }

    // Streaming for large result sets
    if (selectivity > 0.5 && fileCount > 10) {
      return SearchStrategy.streaming;
    }

    // Limited queries use sequential with early exit
    if (criteria.limit != null && criteria.limit! < 100) {
      return SearchStrategy.sequential;
    }

    // Default to batched for balance
    return SearchStrategy.batched;
  }

  /// Estimates result count
  int _estimateResultCount(int fileCount, double selectivity) {
    // Assume ~1000 entries per block file (conservative)
    const avgEntriesPerBlock = 1000;
    return (fileCount * avgEntriesPerBlock * selectivity).round();
  }

  /// Determines if index can help
  bool shouldUseIndex(SearchCriteria criteria) {
    // Indexes help with tag and message searches
    return criteria.tags.isNotEmpty ||
        (criteria.messageContains != null &&
            criteria.messageContains!.isNotEmpty);
  }

  /// Determines if bloom filter can help
  bool shouldUseBloomFilter(SearchCriteria criteria) {
    // Bloom filters help with tag existence checks
    return criteria.tags.isNotEmpty;
  }
}

/// Contains the results of query planning and optimization.
///
/// Returned by [QueryPlanner.plan] with recommendations for how to
/// execute a search query efficiently.
class QueryPlan {
  /// Block files ordered by relevance to the search criteria.
  ///
  /// Files most likely to contain matching results appear first.
  final List<File> files;

  /// Recommended execution strategy for this query.
  ///
  /// One of: [SearchStrategy.sequential], [SearchStrategy.parallel],
  /// [SearchStrategy.streaming], or [SearchStrategy.batched].
  final SearchStrategy strategy;

  /// Estimated query selectivity from 0.0 (matches nothing) to 1.0 (matches everything).
  ///
  /// Lower values indicate more restrictive queries that filter out most logs.
  final double selectivity;

  /// Estimated number of results this query will return.
  ///
  /// Based on file count and selectivity. Actual results may vary.
  final int estimatedResultCount;

  const QueryPlan({
    required this.files,
    required this.strategy,
    required this.selectivity,
    required this.estimatedResultCount,
  });

  @override
  String toString() {
    return 'QueryPlan(files: ${files.length}, strategy: $strategy, '
        'selectivity: ${(selectivity * 100).toStringAsFixed(1)}%, '
        'estimated: $estimatedResultCount results)';
  }
}

/// Recommended execution strategy for search queries.
///
/// Returned by [QueryPlanner] to indicate the optimal way to
/// execute a search based on file count and query characteristics.
///
/// See also:
/// - [QueryPlan] for complete query analysis
/// - [QueryPlanner] for generating execution plans
enum SearchStrategy {
  /// Sequential file-by-file search with early exit optimization.
  ///
  /// Best for: Small file counts, queries with low limits, or single-core devices.
  sequential,

  /// Parallel search distributing work across multiple CPU cores.
  ///
  /// Best for: Large file counts (>10), multi-core devices, restrictive criteria.
  parallel,

  /// Streaming results as they're found without buffering.
  ///
  /// Best for: Large result sets, real-time UI updates, progressive display.
  streaming,

  /// Batched processing with periodic result streaming and sorting.
  ///
  /// Best for: Balanced performance with partial sorting, medium file counts.
  batched,
}
