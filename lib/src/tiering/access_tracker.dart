/// Tracks block access patterns for intelligent tiering decisions.
///
/// [AccessTracker] monitors when and how often each block is accessed,
/// maintaining a sliding window of access history. This data informs
/// tier movement decisions.
///
/// Example:
/// ```dart
/// final tracker = AccessTracker(maxHistorySize: 100);
///
/// tracker.recordAccess('block-123');
/// final count = tracker.getAccessCount('block-123', Duration(hours: 1));
/// ```
class AccessTracker {
  /// Block ID -> Access timestamps
  final Map<String, List<DateTime>> _accessHistory = {};

  /// Block ID -> Current tier
  final Map<String, String> _blockTiers = {};

  /// Maximum history entries per block
  final int _maxHistorySize;

  /// Creates an access tracker
  ///
  /// - maxHistorySize: Maximum access timestamps to keep per block (default: 100)
  AccessTracker({int maxHistorySize = 100}) : _maxHistorySize = maxHistorySize;

  /// Records an access to a block
  void recordAccess(String blockId, {DateTime? timestamp}) {
    final accessTime = timestamp ?? DateTime.now();

    _accessHistory.putIfAbsent(blockId, () => <DateTime>[]).add(accessTime);

    // Limit history size
    final history = _accessHistory[blockId]!;
    if (history.length > _maxHistorySize) {
      history.removeAt(0); // Remove oldest
    }
  }

  /// Gets access count within a time window
  int getAccessCount(String blockId, Duration window) {
    final history = _accessHistory[blockId];
    if (history == null || history.isEmpty) {
      return 0;
    }

    final cutoff = DateTime.now().subtract(window);
    return history.where((time) => time.isAfter(cutoff)).length;
  }

  /// Gets time since last access
  Duration? getTimeSinceLastAccess(String blockId) {
    final history = _accessHistory[blockId];
    if (history == null || history.isEmpty) {
      return null;
    }

    return DateTime.now().difference(history.last);
  }

  /// Gets the last access time
  DateTime? getLastAccessTime(String blockId) {
    final history = _accessHistory[blockId];
    if (history == null || history.isEmpty) {
      return null;
    }

    return history.last;
  }

  /// Gets all access times for a block
  List<DateTime> getAccessHistory(String blockId) {
    return List.unmodifiable(_accessHistory[blockId] ?? []);
  }

  /// Gets total access count (all time)
  int getTotalAccessCount(String blockId) {
    return _accessHistory[blockId]?.length ?? 0;
  }

  /// Checks if block was accessed recently
  bool wasAccessedRecently(String blockId, Duration recentWindow) {
    final lastAccess = getTimeSinceLastAccess(blockId);
    if (lastAccess == null) {
      return false;
    }

    return lastAccess < recentWindow;
  }

  /// Calculates access frequency (accesses per day)
  double getAccessFrequency(String blockId, Duration window) {
    final count = getAccessCount(blockId, window);
    final days = window.inDays.toDouble();

    if (days == 0) {
      return 0.0;
    }

    return count / days;
  }

  /// Sets current tier for a block
  void setBlockTier(String blockId, String tier) {
    _blockTiers[blockId] = tier;
  }

  /// Gets current tier for a block
  String? getBlockTier(String blockId) {
    return _blockTiers[blockId];
  }

  /// Removes tracking for a block
  void removeBlock(String blockId) {
    _accessHistory.remove(blockId);
    _blockTiers.remove(blockId);
  }

  /// Clears old access history before cutoff time
  void pruneHistory(DateTime cutoffTime) {
    for (final entry in _accessHistory.entries.toList()) {
      final history = entry.value;
      history.removeWhere((time) => time.isBefore(cutoffTime));

      // Remove block entirely if no history remains
      if (history.isEmpty) {
        _accessHistory.remove(entry.key);
        _blockTiers.remove(entry.key);
      }
    }
  }

  /// Gets statistics for all tracked blocks
  AccessStatistics getStatistics() {
    var totalBlocks = _accessHistory.length;
    var totalAccesses = 0;
    var recentlyAccessed = 0;
    final recentWindow = const Duration(days: 1);

    for (final entry in _accessHistory.entries) {
      totalAccesses += entry.value.length;
      if (wasAccessedRecently(entry.key, recentWindow)) {
        recentlyAccessed++;
      }
    }

    return AccessStatistics(
      totalBlocks: totalBlocks,
      totalAccesses: totalAccesses,
      recentlyAccessedBlocks: recentlyAccessed,
      averageAccessesPerBlock:
          totalBlocks > 0 ? totalAccesses / totalBlocks : 0.0,
    );
  }

  /// Gets blocks that should be promoted (high access)
  List<String> getPromotionCandidates({
    required Duration window,
    required int minAccessCount,
  }) {
    final candidates = <String>[];

    for (final blockId in _accessHistory.keys) {
      if (getAccessCount(blockId, window) >= minAccessCount) {
        candidates.add(blockId);
      }
    }

    // Sort by access count (descending)
    candidates.sort((a, b) {
      return getAccessCount(b, window).compareTo(getAccessCount(a, window));
    });

    return candidates;
  }

  /// Gets blocks that should be demoted (low access)
  List<String> getDemotionCandidates({
    required Duration window,
    required int maxAccessCount,
  }) {
    final candidates = <String>[];

    for (final blockId in _accessHistory.keys) {
      if (getAccessCount(blockId, window) <= maxAccessCount) {
        candidates.add(blockId);
      }
    }

    // Sort by access count (ascending)
    candidates.sort((a, b) {
      return getAccessCount(a, window).compareTo(getAccessCount(b, window));
    });

    return candidates;
  }

  /// Clears all tracking data
  void clear() {
    _accessHistory.clear();
    _blockTiers.clear();
  }

  /// Gets number of tracked blocks
  int get trackedBlockCount => _accessHistory.length;
}

/// Access statistics summary
class AccessStatistics {
  final int totalBlocks;
  final int totalAccesses;
  final int recentlyAccessedBlocks;
  final double averageAccessesPerBlock;

  const AccessStatistics({
    required this.totalBlocks,
    required this.totalAccesses,
    required this.recentlyAccessedBlocks,
    required this.averageAccessesPerBlock,
  });

  @override
  String toString() {
    return 'AccessStatistics('
        'blocks: $totalBlocks, '
        'accesses: $totalAccesses, '
        'recent: $recentlyAccessedBlocks, '
        'avg: ${averageAccessesPerBlock.toStringAsFixed(1)})';
  }
}
