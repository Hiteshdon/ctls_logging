import 'dart:io';
import 'package:ctls_logging/src/tiering/tier_definition.dart';
import 'package:ctls_logging/src/tiering/access_tracker.dart';

/// Manages automatic data movement between storage tiers.
///
/// [TierManager] evaluates blocks based on access patterns, age, and
/// configured policies, then orchestrates movement between hot/warm/cold
/// tiers to optimize storage cost and performance.
///
/// Example:
/// ```dart
/// final manager = TierManager(
///   policy: tieringPolicy,
///   accessTracker: tracker,
/// );
///
/// final movements = manager.evaluateTierMovements(blocks);
/// ```
class TierManager {
  final TieringPolicy policy;
  final AccessTracker accessTracker;

  /// Creates a tier manager
  TierManager({required this.policy, required this.accessTracker});

  /// Evaluates all blocks and returns tier movement decisions
  ///
  /// Returns map of blockId -> target tier
  Map<String, StorageTier> evaluateTierMovements(
    Map<String, BlockMetadata> blocks,
  ) {
    final movements = <String, StorageTier>{};

    if (!policy.enabled) {
      return movements;
    }

    for (final entry in blocks.entries) {
      final blockId = entry.key;
      final metadata = entry.value;

      final targetTier = _determineTargetTier(blockId, metadata);

      // Only record if tier change is needed
      if (targetTier != metadata.currentTier) {
        movements[blockId] = targetTier;
      }
    }

    return movements;
  }

  /// Determines target tier for a block
  StorageTier _determineTargetTier(String blockId, BlockMetadata metadata) {
    final currentTier = metadata.currentTier;
    final tierConfig = policy.getConfig(currentTier);

    // Check if should be promoted (frequently accessed)
    if (_shouldPromote(blockId, metadata, tierConfig)) {
      final promoteTier = policy.getPreviousTier(currentTier);
      if (promoteTier != null) {
        return promoteTier;
      }
    }

    // Check if should be demoted (age or infrequent access)
    if (_shouldDemote(blockId, metadata, tierConfig)) {
      final demoteTier = policy.getNextTier(currentTier);
      if (demoteTier != null) {
        return demoteTier;
      }
    }

    return currentTier;
  }

  /// Checks if block should be promoted to higher tier
  bool _shouldPromote(
    String blockId,
    BlockMetadata metadata,
    TierConfig config,
  ) {
    if (config.minAccessCount == null) {
      return false;
    }

    final accessCount = accessTracker.getAccessCount(
      blockId,
      config.accessTrackingPeriod,
    );

    return accessCount >= config.minAccessCount!;
  }

  /// Checks if block should be demoted to lower tier
  bool _shouldDemote(
    String blockId,
    BlockMetadata metadata,
    TierConfig config,
  ) {
    // Check age-based demotion
    if (config.maxAge != null) {
      final age = DateTime.now().difference(metadata.createdAt);
      if (age > config.maxAge!) {
        return true;
      }
    }

    // Check access-based demotion
    if (config.minAccessCount != null) {
      final accessCount = accessTracker.getAccessCount(
        blockId,
        config.accessTrackingPeriod,
      );

      if (accessCount < config.minAccessCount!) {
        return true;
      }
    }

    return false;
  }

  /// Moves a block to a new tier
  ///
  /// Returns true if successful
  Future<bool> moveBlockToTier(
    String blockId,
    File blockFile,
    StorageTier targetTier,
  ) async {
    try {
      if (!await blockFile.exists()) {
        return false;
      }

      // Get filename from path
      final fileName = blockFile.path.split(Platform.pathSeparator).last;

      // Get target directory for tier (sibling of current tier directory)
      final baseDir = blockFile.parent.parent.path;
      final targetDir = _getTierDirectory(baseDir, targetTier);
      await targetDir.create(recursive: true);

      // Move file (copy + delete for cross-directory compatibility)
      await blockFile
          .copy('${targetDir.path}${Platform.pathSeparator}$fileName');
      await blockFile.delete();

      // Update access tracker
      accessTracker.setBlockTier(blockId, targetTier.name);

      return true;
    } catch (e) {
      return false;
    }
  }

  /// Gets directory for a tier
  Directory _getTierDirectory(String baseDir, StorageTier tier) {
    return Directory('$baseDir${Platform.pathSeparator}${tier.name}');
  }

  /// Processes tier movements for multiple blocks
  ///
  /// Returns count of successful moves
  Future<int> processTierMovements(Map<String, TierMovement> movements) async {
    var successCount = 0;

    for (final entry in movements.entries) {
      final blockId = entry.key;
      final movement = entry.value;

      final success = await moveBlockToTier(
        blockId,
        movement.blockFile,
        movement.targetTier,
      );

      if (success) {
        successCount++;
      }
    }

    return successCount;
  }

  /// Finds blocks eligible for deletion based on retention
  List<String> findDeletionCandidates(Map<String, BlockMetadata> blocks) {
    final candidates = <String>[];

    for (final entry in blocks.entries) {
      final blockId = entry.key;
      final metadata = entry.value;

      if (_shouldDelete(metadata)) {
        candidates.add(blockId);
      }
    }

    return candidates;
  }

  /// Checks if block should be deleted
  bool _shouldDelete(BlockMetadata metadata) {
    final config = policy.getConfig(metadata.currentTier);

    if (config.retentionPeriod == null) {
      return false;
    }

    final age = DateTime.now().difference(metadata.createdAt);
    return age > config.retentionPeriod!;
  }
}

/// Metadata about a block file
class BlockMetadata {
  final String blockId;
  final StorageTier currentTier;
  final DateTime createdAt;
  final int sizeBytes;

  const BlockMetadata({
    required this.blockId,
    required this.currentTier,
    required this.createdAt,
    required this.sizeBytes,
  });
}

/// Represents a tier movement operation
class TierMovement {
  final File blockFile;
  final StorageTier sourceTier;
  final StorageTier targetTier;
  final String reason;

  const TierMovement({
    required this.blockFile,
    required this.sourceTier,
    required this.targetTier,
    required this.reason,
  });

  @override
  String toString() {
    return 'TierMovement(${sourceTier.name} -> ${targetTier.name}, reason: $reason)';
  }
}
