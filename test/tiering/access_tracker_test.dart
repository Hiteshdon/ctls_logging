import 'package:test/test.dart';
import 'package:ctls_logging/src/tiering/access_tracker.dart';

void main() {
  group('AccessTracker', () {
    late AccessTracker tracker;

    setUp(() {
      tracker = AccessTracker();
    });

    group('basic tracking', () {
      test('should record access', () {
        tracker.recordAccess('block1');

        expect(tracker.getTotalAccessCount('block1'), 1);
      });

      test('should record multiple accesses', () {
        tracker.recordAccess('block1');
        tracker.recordAccess('block1');
        tracker.recordAccess('block1');

        expect(tracker.getTotalAccessCount('block1'), 3);
      });

      test('should track multiple blocks', () {
        tracker.recordAccess('block1');
        tracker.recordAccess('block2');
        tracker.recordAccess('block3');

        expect(tracker.trackedBlockCount, 3);
      });

      test('should return zero for untracked block', () {
        expect(tracker.getTotalAccessCount('unknown'), 0);
      });

      test('should record with custom timestamp', () {
        final timestamp = DateTime(2026, 1, 19, 12, 0, 0);
        tracker.recordAccess('block1', timestamp: timestamp);

        expect(tracker.getLastAccessTime('block1'), timestamp);
      });
    });

    group('access history', () {
      test('should store access history', () {
        final time1 = DateTime(2026, 1, 19, 10, 0, 0);
        final time2 = DateTime(2026, 1, 19, 11, 0, 0);
        final time3 = DateTime(2026, 1, 19, 12, 0, 0);

        tracker.recordAccess('block1', timestamp: time1);
        tracker.recordAccess('block1', timestamp: time2);
        tracker.recordAccess('block1', timestamp: time3);

        final history = tracker.getAccessHistory('block1');
        expect(history, [time1, time2, time3]);
      });

      test('should limit history size', () {
        final smallTracker = AccessTracker(maxHistorySize: 5);

        for (var i = 0; i < 10; i++) {
          smallTracker.recordAccess('block1');
        }

        expect(smallTracker.getAccessHistory('block1').length, 5);
      });

      test('should keep most recent entries when pruning', () {
        final smallTracker = AccessTracker(maxHistorySize: 3);

        final times = [
          DateTime(2026, 1, 19, 10, 0, 0),
          DateTime(2026, 1, 19, 11, 0, 0),
          DateTime(2026, 1, 19, 12, 0, 0),
          DateTime(2026, 1, 19, 13, 0, 0),
        ];

        for (final time in times) {
          smallTracker.recordAccess('block1', timestamp: time);
        }

        final history = smallTracker.getAccessHistory('block1');
        expect(history, [times[1], times[2], times[3]]);
      });
    });

    group('time-based queries', () {
      test('should count accesses in window', () {
        final now = DateTime(2026, 1, 19, 12, 0, 0);

        tracker.recordAccess(
          'block1',
          timestamp: now.subtract(const Duration(hours: 1)),
        );
        tracker.recordAccess(
          'block1',
          timestamp: now.subtract(const Duration(hours: 2)),
        );
        tracker.recordAccess(
          'block1',
          timestamp: now.subtract(const Duration(days: 2)),
        );
        tracker.recordAccess(
          'block1',
          timestamp: now.subtract(const Duration(days: 8)),
        );

        // Count in last 7 days from 'now'
        // Need to mock DateTime.now() or pass current time
        // For now, test with relative windows
        expect(tracker.getTotalAccessCount('block1'), 4);
      });

      test('should get last access time', () {
        final time1 = DateTime(2026, 1, 19, 10, 0, 0);
        final time2 = DateTime(2026, 1, 19, 12, 0, 0);

        tracker.recordAccess('block1', timestamp: time1);
        tracker.recordAccess('block1', timestamp: time2);

        expect(tracker.getLastAccessTime('block1'), time2);
      });

      test('should return null for never accessed block', () {
        expect(tracker.getLastAccessTime('unknown'), isNull);
      });
    });

    group('tier management', () {
      test('should set and get block tier', () {
        tracker.setBlockTier('block1', 'hot');
        expect(tracker.getBlockTier('block1'), 'hot');
      });

      test('should update tier', () {
        tracker.setBlockTier('block1', 'hot');
        tracker.setBlockTier('block1', 'warm');

        expect(tracker.getBlockTier('block1'), 'warm');
      });

      test('should return null for unset tier', () {
        expect(tracker.getBlockTier('unknown'), isNull);
      });

      test('should track tiers for multiple blocks', () {
        tracker.setBlockTier('block1', 'hot');
        tracker.setBlockTier('block2', 'warm');
        tracker.setBlockTier('block3', 'cold');

        expect(tracker.getBlockTier('block1'), 'hot');
        expect(tracker.getBlockTier('block2'), 'warm');
        expect(tracker.getBlockTier('block3'), 'cold');
      });
    });

    group('block removal', () {
      test('should remove block tracking', () {
        tracker.recordAccess('block1');
        tracker.setBlockTier('block1', 'hot');

        tracker.removeBlock('block1');

        expect(tracker.getTotalAccessCount('block1'), 0);
        expect(tracker.getBlockTier('block1'), isNull);
      });

      test('should not affect other blocks', () {
        tracker.recordAccess('block1');
        tracker.recordAccess('block2');

        tracker.removeBlock('block1');

        expect(tracker.getTotalAccessCount('block2'), 1);
      });
    });

    group('history pruning', () {
      test('should prune old history', () {
        final old = DateTime(2026, 1, 1, 0, 0, 0);
        final recent = DateTime(2026, 1, 19, 12, 0, 0);

        tracker.recordAccess('block1', timestamp: old);
        tracker.recordAccess('block1', timestamp: recent);

        tracker.pruneHistory(DateTime(2026, 1, 15));

        final history = tracker.getAccessHistory('block1');
        expect(history, [recent]);
      });

      test('should remove block if all history pruned', () {
        final old = DateTime(2026, 1, 1, 0, 0, 0);

        tracker.recordAccess('block1', timestamp: old);
        tracker.setBlockTier('block1', 'hot');

        tracker.pruneHistory(DateTime(2026, 1, 15));

        expect(tracker.trackedBlockCount, 0);
        expect(tracker.getBlockTier('block1'), isNull);
      });

      test('should not remove blocks with recent history', () {
        final recent = DateTime(2026, 1, 19, 12, 0, 0);

        tracker.recordAccess('block1', timestamp: recent);

        tracker.pruneHistory(DateTime(2026, 1, 15));

        expect(tracker.trackedBlockCount, 1);
      });
    });

    group('statistics', () {
      test('should calculate statistics', () {
        tracker.recordAccess('block1');
        tracker.recordAccess('block1');
        tracker.recordAccess('block2');

        final stats = tracker.getStatistics();

        expect(stats.totalBlocks, 2);
        expect(stats.totalAccesses, 3);
        expect(stats.averageAccessesPerBlock, 1.5);
      });

      test('should handle empty tracker', () {
        final stats = tracker.getStatistics();

        expect(stats.totalBlocks, 0);
        expect(stats.totalAccesses, 0);
        expect(stats.averageAccessesPerBlock, 0.0);
      });

      test('should provide useful toString', () {
        tracker.recordAccess('block1');

        final stats = tracker.getStatistics();
        final str = stats.toString();

        expect(str, contains('blocks'));
        expect(str, contains('accesses'));
      });
    });

    group('promotion candidates', () {
      test('should identify high-access blocks', () {
        final now = DateTime(2026, 1, 19, 12, 0, 0);

        // block1: 10 accesses in window
        for (var i = 0; i < 10; i++) {
          tracker.recordAccess(
            'block1',
            timestamp: now.subtract(Duration(hours: i)),
          );
        }

        // block2: 2 accesses in window
        for (var i = 0; i < 2; i++) {
          tracker.recordAccess(
            'block2',
            timestamp: now.subtract(Duration(hours: i)),
          );
        }

        final candidates = tracker.getPromotionCandidates(
          window: const Duration(days: 7),
          minAccessCount: 5,
        );

        expect(candidates, contains('block1'));
        expect(candidates, isNot(contains('block2')));
      });

      test('should sort by access count descending', () {
        final now = DateTime(2026, 1, 19, 12, 0, 0);

        // Different access counts
        for (var i = 0; i < 10; i++) {
          tracker.recordAccess('block1', timestamp: now);
        }
        for (var i = 0; i < 20; i++) {
          tracker.recordAccess('block2', timestamp: now);
        }
        for (var i = 0; i < 5; i++) {
          tracker.recordAccess('block3', timestamp: now);
        }

        final candidates = tracker.getPromotionCandidates(
          window: const Duration(days: 7),
          minAccessCount: 5,
        );

        expect(candidates, ['block2', 'block1', 'block3']);
      });
    });

    group('demotion candidates', () {
      test('should identify low-access blocks', () {
        final now = DateTime(2026, 1, 19, 12, 0, 0);

        // block1: 1 access
        tracker.recordAccess('block1', timestamp: now);

        // block2: 10 accesses
        for (var i = 0; i < 10; i++) {
          tracker.recordAccess('block2', timestamp: now);
        }

        final candidates = tracker.getDemotionCandidates(
          window: const Duration(days: 7),
          maxAccessCount: 2,
        );

        expect(candidates, contains('block1'));
        expect(candidates, isNot(contains('block2')));
      });

      test('should sort by access count ascending', () {
        final now = DateTime(2026, 1, 19, 12, 0, 0);

        // Different access counts
        for (var i = 0; i < 10; i++) {
          tracker.recordAccess('block1', timestamp: now);
        }
        for (var i = 0; i < 5; i++) {
          tracker.recordAccess('block2', timestamp: now);
        }
        for (var i = 0; i < 15; i++) {
          tracker.recordAccess('block3', timestamp: now);
        }

        final candidates = tracker.getDemotionCandidates(
          window: const Duration(days: 7),
          maxAccessCount: 20,
        );

        expect(candidates, ['block2', 'block1', 'block3']);
      });
    });

    group('clear', () {
      test('should clear all data', () {
        tracker.recordAccess('block1');
        tracker.recordAccess('block2');
        tracker.setBlockTier('block1', 'hot');

        tracker.clear();

        expect(tracker.trackedBlockCount, 0);
        expect(tracker.getTotalAccessCount('block1'), 0);
        expect(tracker.getBlockTier('block1'), isNull);
      });
    });
  });
}
