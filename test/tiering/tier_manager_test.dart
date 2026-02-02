import 'dart:io';
import 'package:test/test.dart';
import 'package:ctls_logging/src/tiering/tier_manager.dart';
import 'package:ctls_logging/src/tiering/tier_definition.dart';
import 'package:ctls_logging/src/tiering/access_tracker.dart';

void main() {
  group('TierManager', () {
    late TierManager manager;
    late AccessTracker tracker;
    late TieringPolicy policy;
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('tier_manager_test');
      tracker = AccessTracker();
      policy = TieringPolicy.defaultPolicy();
      manager = TierManager(policy: policy, accessTracker: tracker);
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    group('tier evaluation', () {
      test('should keep block in current tier if no change needed', () {
        final now = DateTime.now();
        final blocks = {
          'block1': BlockMetadata(
            blockId: 'block1',
            currentTier: StorageTier.hot,
            createdAt: now.subtract(const Duration(days: 1)),
            sizeBytes: 1024,
          ),
        };

        // Record some accesses to keep it hot
        for (var i = 0; i < 15; i++) {
          tracker.recordAccess('block1');
        }

        final movements = manager.evaluateTierMovements(blocks);
        expect(movements, isEmpty);
      });

      test('should demote old blocks', () {
        final now = DateTime.now();
        final blocks = {
          'block1': BlockMetadata(
            blockId: 'block1',
            currentTier: StorageTier.hot,
            createdAt: now.subtract(
              const Duration(days: 10),
            ), // Older than maxAge
            sizeBytes: 1024,
          ),
        };

        final movements = manager.evaluateTierMovements(blocks);
        expect(movements['block1'], StorageTier.warm);
      });

      test('should demote blocks with low access', () {
        final now = DateTime.now();
        final blocks = {
          'block1': BlockMetadata(
            blockId: 'block1',
            currentTier: StorageTier.hot,
            createdAt: now.subtract(const Duration(days: 2)),
            sizeBytes: 1024,
          ),
        };

        // Only 2 accesses (below minAccessCount of 10 for hot tier)
        tracker.recordAccess('block1');
        tracker.recordAccess('block1');

        final movements = manager.evaluateTierMovements(blocks);
        expect(movements['block1'], StorageTier.warm);
      });

      test('should promote frequently accessed blocks', () {
        final now = DateTime.now();
        final blocks = {
          'block1': BlockMetadata(
            blockId: 'block1',
            currentTier: StorageTier.warm,
            createdAt: now.subtract(const Duration(days: 15)),
            sizeBytes: 1024,
          ),
        };

        // High access count (above minAccessCount of 2 for warm)
        for (var i = 0; i < 20; i++) {
          tracker.recordAccess('block1');
        }

        final movements = manager.evaluateTierMovements(blocks);
        expect(movements['block1'], StorageTier.hot);
      });

      test('should not promote blocks already in hot tier', () {
        final now = DateTime.now();
        final blocks = {
          'block1': BlockMetadata(
            blockId: 'block1',
            currentTier: StorageTier.hot,
            createdAt: now.subtract(const Duration(days: 1)),
            sizeBytes: 1024,
          ),
        };

        for (var i = 0; i < 100; i++) {
          tracker.recordAccess('block1');
        }

        final movements = manager.evaluateTierMovements(blocks);
        expect(movements, isEmpty);
      });

      test('should not demote blocks already in cold tier', () {
        final now = DateTime.now();
        final blocks = {
          'block1': BlockMetadata(
            blockId: 'block1',
            currentTier: StorageTier.cold,
            createdAt: now.subtract(const Duration(days: 100)),
            sizeBytes: 1024,
          ),
        };

        final movements = manager.evaluateTierMovements(blocks);
        expect(movements, isEmpty);
      });
    });

    group('multiple blocks', () {
      test('should evaluate multiple blocks independently', () {
        final now = DateTime.now();
        final blocks = {
          'block1': BlockMetadata(
            blockId: 'block1',
            currentTier: StorageTier.hot,
            createdAt: now.subtract(const Duration(days: 10)),
            sizeBytes: 1024,
          ),
          'block2': BlockMetadata(
            blockId: 'block2',
            currentTier: StorageTier.hot,
            createdAt: now.subtract(const Duration(days: 1)),
            sizeBytes: 1024,
          ),
        };

        // Keep block2 hot with accesses
        for (var i = 0; i < 15; i++) {
          tracker.recordAccess('block2');
        }

        final movements = manager.evaluateTierMovements(blocks);

        expect(movements['block1'], StorageTier.warm); // Old, should demote
        expect(
          movements.containsKey('block2'),
          isFalse,
        ); // Recent with access, stays hot
      });
    });

    group('disabled policy', () {
      test('should not move blocks when policy disabled', () {
        final disabledPolicy = TieringPolicy.disabled();
        final disabledManager = TierManager(
          policy: disabledPolicy,
          accessTracker: tracker,
        );

        final now = DateTime.now();
        final blocks = {
          'block1': BlockMetadata(
            blockId: 'block1',
            currentTier: StorageTier.hot,
            createdAt: now.subtract(const Duration(days: 100)),
            sizeBytes: 1024,
          ),
        };

        final movements = disabledManager.evaluateTierMovements(blocks);
        expect(movements, isEmpty);
      });
    });

    group('file movement', () {
      test('should move block file to target tier directory', () async {
        // Create test file
        final hotDir = Directory('${tempDir.path}/hot');
        await hotDir.create(recursive: true);
        final blockFile = File('${hotDir.path}/block1.ctls');
        await blockFile.writeAsString('test data');

        final success = await manager.moveBlockToTier(
          'block1',
          blockFile,
          StorageTier.warm,
        );

        expect(success, isTrue);
        expect(await blockFile.exists(), isFalse);

        final warmFile = File('${tempDir.path}/warm/block1.ctls');
        expect(await warmFile.exists(), isTrue);
      });

      test('should update access tracker after move', () async {
        final hotDir = Directory('${tempDir.path}/hot');
        await hotDir.create(recursive: true);
        final blockFile = File('${hotDir.path}/block1.ctls');
        await blockFile.writeAsString('test data');

        await manager.moveBlockToTier('block1', blockFile, StorageTier.warm);

        expect(tracker.getBlockTier('block1'), 'warm');
      });

      test('should return false for non-existent file', () async {
        final blockFile = File('${tempDir.path}/nonexistent.ctls');

        final success = await manager.moveBlockToTier(
          'block1',
          blockFile,
          StorageTier.warm,
        );

        expect(success, isFalse);
      });
    });

    group('batch processing', () {
      test('should process multiple movements', () async {
        // Create test files
        final hotDir = Directory('${tempDir.path}/hot');
        await hotDir.create(recursive: true);

        final file1 = File('${hotDir.path}/block1.ctls');
        await file1.writeAsString('data1');

        final file2 = File('${hotDir.path}/block2.ctls');
        await file2.writeAsString('data2');

        final movements = {
          'block1': TierMovement(
            blockFile: file1,
            sourceTier: StorageTier.hot,
            targetTier: StorageTier.warm,
            reason: 'age',
          ),
          'block2': TierMovement(
            blockFile: file2,
            sourceTier: StorageTier.hot,
            targetTier: StorageTier.cold,
            reason: 'infrequent access',
          ),
        };

        final count = await manager.processTierMovements(movements);

        expect(count, 2);
        expect(await File('${tempDir.path}/warm/block1.ctls').exists(), isTrue);
        expect(await File('${tempDir.path}/cold/block2.ctls').exists(), isTrue);
      });

      test('should count only successful moves', () async {
        final movements = {
          'block1': TierMovement(
            blockFile: File('${tempDir.path}/nonexistent.ctls'),
            sourceTier: StorageTier.hot,
            targetTier: StorageTier.warm,
            reason: 'test',
          ),
        };

        final count = await manager.processTierMovements(movements);
        expect(count, 0);
      });
    });

    group('deletion candidates', () {
      test('should identify blocks exceeding retention period', () {
        final now = DateTime.now();
        final blocks = {
          'block1': BlockMetadata(
            blockId: 'block1',
            currentTier: StorageTier.cold,
            createdAt: now.subtract(const Duration(days: 400)), // > 365 days
            sizeBytes: 1024,
          ),
          'block2': BlockMetadata(
            blockId: 'block2',
            currentTier: StorageTier.cold,
            createdAt: now.subtract(const Duration(days: 100)),
            sizeBytes: 1024,
          ),
        };

        final candidates = manager.findDeletionCandidates(blocks);

        expect(candidates, contains('block1'));
        expect(candidates, isNot(contains('block2')));
      });

      test('should not delete blocks in tiers without retention policy', () {
        final now = DateTime.now();
        final blocks = {
          'block1': BlockMetadata(
            blockId: 'block1',
            currentTier: StorageTier.hot,
            createdAt: now.subtract(const Duration(days: 1000)),
            sizeBytes: 1024,
          ),
        };

        final candidates = manager.findDeletionCandidates(blocks);
        expect(candidates, isEmpty);
      });
    });

    group('TierMovement', () {
      test('should provide useful toString', () {
        final movement = TierMovement(
          blockFile: File('/tmp/block.ctls'),
          sourceTier: StorageTier.hot,
          targetTier: StorageTier.warm,
          reason: 'age-based demotion',
        );

        final str = movement.toString();
        expect(str, contains('hot'));
        expect(str, contains('warm'));
        expect(str, contains('age-based demotion'));
      });
    });
  });
}
