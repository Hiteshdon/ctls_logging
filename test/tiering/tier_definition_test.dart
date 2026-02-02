import 'package:test/test.dart';
import 'package:ctls_logging/src/tiering/tier_definition.dart';

void main() {
  group('StorageTier', () {
    test('should have correct display names', () {
      expect(StorageTier.hot.displayName, 'Hot');
      expect(StorageTier.warm.displayName, 'Warm');
      expect(StorageTier.cold.displayName, 'Cold');
    });

    test('should have correct priority order', () {
      expect(StorageTier.hot.priority, lessThan(StorageTier.warm.priority));
      expect(StorageTier.warm.priority, lessThan(StorageTier.cold.priority));
    });

    test('should configure compression correctly', () {
      expect(StorageTier.hot.shouldCompress, isFalse);
      expect(StorageTier.warm.shouldCompress, isTrue);
      expect(StorageTier.cold.shouldCompress, isTrue);
    });

    test('should have correct access speed multipliers', () {
      expect(StorageTier.hot.accessSpeedMultiplier, 1.0);
      expect(StorageTier.warm.accessSpeedMultiplier, 2.0);
      expect(StorageTier.cold.accessSpeedMultiplier, 5.0);
    });
  });

  group('TierConfig', () {
    test('should create hot tier with defaults', () {
      final config = TierConfig.hot();

      expect(config.tier, StorageTier.hot);
      expect(config.maxAge, const Duration(days: 7));
      expect(config.maxSizeBytes, 100 * 1024 * 1024);
      expect(config.compress, isFalse);
    });

    test('should create warm tier with defaults', () {
      final config = TierConfig.warm();

      expect(config.tier, StorageTier.warm);
      expect(config.maxAge, const Duration(days: 30));
      expect(config.maxSizeBytes, 500 * 1024 * 1024);
      expect(config.compress, isTrue);
    });

    test('should create cold tier with defaults', () {
      final config = TierConfig.cold();

      expect(config.tier, StorageTier.cold);
      expect(config.maxAge, isNull);
      expect(config.maxSizeBytes, isNull);
      expect(config.compress, isTrue);
      expect(config.retentionPeriod, const Duration(days: 365));
    });

    test('should create custom tier config', () {
      final config = const TierConfig(
        tier: StorageTier.hot,
        maxAge: Duration(days: 3),
        maxSizeBytes: 50 * 1024 * 1024,
        minAccessCount: 5,
        compress: false,
        retentionPeriod: Duration(days: 90),
      );

      expect(config.tier, StorageTier.hot);
      expect(config.maxAge, const Duration(days: 3));
      expect(config.maxSizeBytes, 50 * 1024 * 1024);
      expect(config.minAccessCount, 5);
      expect(config.compress, isFalse);
      expect(config.retentionPeriod, const Duration(days: 90));
    });

    test('should support copyWith', () {
      final original = TierConfig.hot();
      final modified = original.copyWith(
        maxAge: const Duration(days: 10),
        compress: true,
      );

      expect(modified.tier, original.tier);
      expect(modified.maxAge, const Duration(days: 10));
      expect(modified.compress, isTrue);
      expect(modified.maxSizeBytes, original.maxSizeBytes);
    });

    test('should provide useful toString', () {
      final config = TierConfig.hot();
      final str = config.toString();

      expect(str, contains('Hot'));
      expect(str, contains('maxAge'));
      expect(str, contains('MB'));
    });
  });

  group('TieringPolicy', () {
    test('should create default policy', () {
      final policy = TieringPolicy.defaultPolicy();

      expect(policy.enabled, isTrue);
      expect(policy.hotTier.tier, StorageTier.hot);
      expect(policy.warmTier.tier, StorageTier.warm);
      expect(policy.coldTier.tier, StorageTier.cold);
      expect(policy.evaluationInterval, const Duration(hours: 1));
    });

    test('should create disabled policy', () {
      final policy = TieringPolicy.disabled();

      expect(policy.enabled, isFalse);
    });

    test('should get config by tier', () {
      final policy = TieringPolicy.defaultPolicy();

      expect(policy.getConfig(StorageTier.hot), policy.hotTier);
      expect(policy.getConfig(StorageTier.warm), policy.warmTier);
      expect(policy.getConfig(StorageTier.cold), policy.coldTier);
    });

    test('should get next tier correctly', () {
      final policy = TieringPolicy.defaultPolicy();

      expect(policy.getNextTier(StorageTier.hot), StorageTier.warm);
      expect(policy.getNextTier(StorageTier.warm), StorageTier.cold);
      expect(policy.getNextTier(StorageTier.cold), isNull);
    });

    test('should get previous tier correctly', () {
      final policy = TieringPolicy.defaultPolicy();

      expect(policy.getPreviousTier(StorageTier.hot), isNull);
      expect(policy.getPreviousTier(StorageTier.warm), StorageTier.hot);
      expect(policy.getPreviousTier(StorageTier.cold), StorageTier.warm);
    });

    test('should support custom configuration', () {
      final policy = TieringPolicy(
        hotTier: TierConfig.hot().copyWith(maxAge: const Duration(days: 3)),
        warmTier: TierConfig.warm().copyWith(maxAge: const Duration(days: 14)),
        coldTier: TierConfig.cold(),
        evaluationInterval: const Duration(minutes: 30),
      );

      expect(policy.hotTier.maxAge, const Duration(days: 3));
      expect(policy.warmTier.maxAge, const Duration(days: 14));
      expect(policy.evaluationInterval, const Duration(minutes: 30));
    });

    test('should provide useful toString', () {
      final policy = TieringPolicy.defaultPolicy();
      final str = policy.toString();

      expect(str, contains('enabled'));
      expect(str, contains('evaluation'));
      expect(str, contains('hot'));
      expect(str, contains('warm'));
      expect(str, contains('cold'));
    });
  });

  group('tier navigation', () {
    test('should navigate through all tiers', () {
      final policy = TieringPolicy.defaultPolicy();

      // Start at hot
      var tier = StorageTier.hot;
      expect(tier, StorageTier.hot);

      // Move to warm
      tier = policy.getNextTier(tier)!;
      expect(tier, StorageTier.warm);

      // Move to cold
      tier = policy.getNextTier(tier)!;
      expect(tier, StorageTier.cold);

      // No further tier
      expect(policy.getNextTier(tier), isNull);
    });

    test('should promote through tiers', () {
      final policy = TieringPolicy.defaultPolicy();

      // Start at cold
      var tier = StorageTier.cold;
      expect(tier, StorageTier.cold);

      // Promote to warm
      tier = policy.getPreviousTier(tier)!;
      expect(tier, StorageTier.warm);

      // Promote to hot
      tier = policy.getPreviousTier(tier)!;
      expect(tier, StorageTier.hot);

      // No previous tier
      expect(policy.getPreviousTier(tier), isNull);
    });
  });

  group('tier properties', () {
    test('should have consistent compression settings', () {
      final policy = TieringPolicy.defaultPolicy();

      expect(policy.hotTier.compress, equals(StorageTier.hot.shouldCompress));
      expect(policy.warmTier.compress, equals(StorageTier.warm.shouldCompress));
      expect(policy.coldTier.compress, equals(StorageTier.cold.shouldCompress));
    });

    test('should have increasing age limits', () {
      final policy = TieringPolicy.defaultPolicy();

      expect(policy.hotTier.maxAge, isNotNull);
      expect(policy.warmTier.maxAge, isNotNull);
      expect(
        policy.warmTier.maxAge!.inDays,
        greaterThan(policy.hotTier.maxAge!.inDays),
      );
    });

    test('should have increasing size limits', () {
      final policy = TieringPolicy.defaultPolicy();

      expect(policy.hotTier.maxSizeBytes, isNotNull);
      expect(policy.warmTier.maxSizeBytes, isNotNull);
      expect(
        policy.warmTier.maxSizeBytes!,
        greaterThan(policy.hotTier.maxSizeBytes!),
      );
    });
  });
}
