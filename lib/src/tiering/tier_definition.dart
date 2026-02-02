/// Storage tier classification for adaptive log data management.
///
/// [StorageTier] defines three levels of storage optimization based on
/// data age and access patterns. Logs automatically move between tiers
/// to balance performance and storage efficiency.
///
/// ## Tier Characteristics
///
/// - **Hot**: Recent logs, frequent access, uncompressed, fast retrieval
/// - **Warm**: Older logs, moderate access, light compression
/// - **Cold**: Archive logs, rare access, heavy compression, slower retrieval
///
/// ## Usage Example
///
/// ```dart
/// import 'package:ctls_logging/ctls_logging.dart';
///
/// // Define tier criteria
/// final tierDef = TierDefinition(
///   tier: StorageTier.warm,
///   maxAge: Duration(days: 7),
///   compressionLevel: 6,
/// );
///
/// // Check tier properties
/// print(tierDef.tier.displayName);  // "Warm"
/// print(tierDef.tier.shouldCompress);  // true
/// ```
///
/// Used internally by CTLS for automatic data tiering.
enum StorageTier {
  /// Hot tier for recent, frequently accessed logs.
  ///
  /// - No compression
  /// - Fastest access
  /// - Highest storage cost
  hot,

  /// Warm tier for moderately old logs with occasional access.
  ///
  /// - Light compression
  /// - Good access speed
  /// - Balanced cost
  warm,

  /// Cold tier for archived logs with rare access.
  ///
  /// - Heavy compression
  /// - Slower access
  /// - Lowest storage cost
  cold;

  /// Display name for the tier
  String get displayName {
    switch (this) {
      case StorageTier.hot:
        return 'Hot';
      case StorageTier.warm:
        return 'Warm';
      case StorageTier.cold:
        return 'Cold';
    }
  }

  /// Priority order (lower = higher priority)
  int get priority {
    switch (this) {
      case StorageTier.hot:
        return 0;
      case StorageTier.warm:
        return 1;
      case StorageTier.cold:
        return 2;
    }
  }

  /// Whether this tier should use compression
  bool get shouldCompress {
    switch (this) {
      case StorageTier.hot:
        return false; // Fast access, no compression
      case StorageTier.warm:
        return true; // Moderate compression
      case StorageTier.cold:
        return true; // Heavy compression
    }
  }

  /// Relative access speed multiplier
  double get accessSpeedMultiplier {
    switch (this) {
      case StorageTier.hot:
        return 1.0; // Fast
      case StorageTier.warm:
        return 2.0; // 2x slower
      case StorageTier.cold:
        return 5.0; // 5x slower
    }
  }
}

/// Configuration defining rules and limits for a storage tier.
///
/// [TierConfig] specifies when data should move between tiers based on
/// age, size, access patterns, and retention policies.
///
/// Example:
/// ```dart
/// final hotTier = TierConfig(
///   tier: StorageTier.hot,
///   maxAge: Duration(days: 1),
///   compress: false,
/// );
/// ```
class TierConfig {
  /// The storage tier this configuration applies to.
  final StorageTier tier;

  /// Maximum age before moving to next tier (`null` = no age limit).
  final Duration? maxAge;

  /// Maximum storage size in bytes (`null` = no size limit).
  final int? maxSizeBytes;

  /// Minimum access count to remain in this tier.
  final int? minAccessCount;

  /// Period over which access counts are tracked.
  final Duration accessTrackingPeriod;

  /// Whether to compress blocks in this tier.
  final bool compress;

  /// Retention period before deletion (`null` = keep forever).
  final Duration? retentionPeriod;

  /// Creates a tier configuration with the specified rules.
  const TierConfig({
    required this.tier,
    this.maxAge,
    this.maxSizeBytes,
    this.minAccessCount,
    this.accessTrackingPeriod = const Duration(days: 7),
    required this.compress,
    this.retentionPeriod,
  });

  /// Default hot tier configuration
  factory TierConfig.hot() {
    return const TierConfig(
      tier: StorageTier.hot,
      maxAge: Duration(days: 7), // Move to warm after 7 days
      maxSizeBytes: 100 * 1024 * 1024, // 100 MB
      minAccessCount: 10, // Need 10+ accesses in 7 days to stay
      compress: false,
      retentionPeriod: null, // Keep until moved
    );
  }

  /// Default warm tier configuration
  factory TierConfig.warm() {
    return const TierConfig(
      tier: StorageTier.warm,
      maxAge: Duration(days: 30), // Move to cold after 30 days
      maxSizeBytes: 500 * 1024 * 1024, // 500 MB
      minAccessCount: 2, // Need 2+ accesses in 7 days to stay
      compress: true,
      retentionPeriod: null, // Keep until moved
    );
  }

  /// Default cold tier configuration
  factory TierConfig.cold() {
    return const TierConfig(
      tier: StorageTier.cold,
      maxAge: null, // Archive tier, no further movement
      maxSizeBytes: null, // No size limit
      minAccessCount: null, // No access requirement
      compress: true,
      retentionPeriod: Duration(days: 365), // Keep for 1 year
    );
  }

  /// Creates tier config with custom values
  TierConfig copyWith({
    StorageTier? tier,
    Duration? maxAge,
    int? maxSizeBytes,
    int? minAccessCount,
    Duration? accessTrackingPeriod,
    bool? compress,
    Duration? retentionPeriod,
  }) {
    return TierConfig(
      tier: tier ?? this.tier,
      maxAge: maxAge ?? this.maxAge,
      maxSizeBytes: maxSizeBytes ?? this.maxSizeBytes,
      minAccessCount: minAccessCount ?? this.minAccessCount,
      accessTrackingPeriod: accessTrackingPeriod ?? this.accessTrackingPeriod,
      compress: compress ?? this.compress,
      retentionPeriod: retentionPeriod ?? this.retentionPeriod,
    );
  }

  @override
  String toString() {
    return 'TierConfig(${tier.displayName}, '
        'maxAge: $maxAge, '
        'maxSize: ${maxSizeBytes != null ? "${maxSizeBytes! ~/ (1024 * 1024)} MB" : "unlimited"}, '
        'retention: $retentionPeriod)';
  }
}

/// Complete tiering policy configuration
class TieringPolicy {
  final TierConfig hotTier;
  final TierConfig warmTier;
  final TierConfig coldTier;

  /// Whether tiering is enabled
  final bool enabled;

  /// How often to run tier evaluation
  final Duration evaluationInterval;

  const TieringPolicy({
    required this.hotTier,
    required this.warmTier,
    required this.coldTier,
    this.enabled = true,
    this.evaluationInterval = const Duration(hours: 1),
  });

  /// Default tiering policy
  factory TieringPolicy.defaultPolicy() {
    return TieringPolicy(
      hotTier: TierConfig.hot(),
      warmTier: TierConfig.warm(),
      coldTier: TierConfig.cold(),
    );
  }

  /// Disabled tiering (everything stays in hot)
  factory TieringPolicy.disabled() {
    return TieringPolicy(
      hotTier: TierConfig.hot(),
      warmTier: TierConfig.warm(),
      coldTier: TierConfig.cold(),
      enabled: false,
    );
  }

  /// Gets config for a specific tier
  TierConfig getConfig(StorageTier tier) {
    switch (tier) {
      case StorageTier.hot:
        return hotTier;
      case StorageTier.warm:
        return warmTier;
      case StorageTier.cold:
        return coldTier;
    }
  }

  /// Gets the next tier to move to (null if at final tier)
  StorageTier? getNextTier(StorageTier currentTier) {
    switch (currentTier) {
      case StorageTier.hot:
        return StorageTier.warm;
      case StorageTier.warm:
        return StorageTier.cold;
      case StorageTier.cold:
        return null; // Already at final tier
    }
  }

  /// Gets the previous tier to promote to (null if at first tier)
  StorageTier? getPreviousTier(StorageTier currentTier) {
    switch (currentTier) {
      case StorageTier.hot:
        return null; // Already at first tier
      case StorageTier.warm:
        return StorageTier.hot;
      case StorageTier.cold:
        return StorageTier.warm;
    }
  }

  @override
  String toString() {
    return 'TieringPolicy(enabled: $enabled, '
        'evaluation: $evaluationInterval, '
        'hot: $hotTier, '
        'warm: $warmTier, '
        'cold: $coldTier)';
  }
}
