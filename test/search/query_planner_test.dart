import 'dart:io';
import 'package:test/test.dart';
import 'package:ctls_logging/ctls_logging.dart';

void main() {
  group('QueryPlanner', () {
    late QueryPlanner planner;
    late List<File> testFiles;

    setUp(() {
      planner = QueryPlanner();
      testFiles = List.generate(10, (i) => File('/tmp/block_$i.ctls'));
    });

    group('selectivity estimation', () {
      test('should estimate 100% for match-all criteria', () {
        final plan = planner.plan(testFiles, const SearchCriteria.all());
        expect(plan.selectivity, 1.0);
      });

      test('should estimate lower for level filter', () {
        final plan = planner.plan(
          testFiles,
          SearchCriteria(levels: {LogLevel.error}),
        );
        expect(plan.selectivity, lessThan(1.0));
      });

      test('should estimate very low for tag filter', () {
        final plan = planner.plan(
          testFiles,
          const SearchCriteria(tags: {'Auth'}),
        );
        expect(plan.selectivity, lessThan(0.2));
      });

      test('should estimate very low for text search', () {
        final plan = planner.plan(
          testFiles,
          const SearchCriteria(messageContains: 'error'),
        );
        expect(plan.selectivity, lessThan(0.1));
      });

      test('should combine multiple filters', () {
        final plan = planner.plan(
          testFiles,
          SearchCriteria(
            levels: {LogLevel.error},
            tags: const {'Auth'},
            messageContains: 'failed',
          ),
        );
        expect(plan.selectivity, lessThan(0.05));
      });

      test('should reduce selectivity for time range', () {
        final plan = planner.plan(
          testFiles,
          SearchCriteria(
            startTime: DateTime(2026, 1, 19, 10, 0, 0),
            endTime: DateTime(2026, 1, 19, 12, 0, 0),
          ),
        );
        expect(plan.selectivity, lessThan(1.0));
      });
    });

    group('strategy selection', () {
      test('should choose parallel for selective queries on many files', () {
        final plan = planner.plan(
          testFiles,
          const SearchCriteria(tags: {'Auth'}, messageContains: 'error'),
        );
        expect(plan.strategy, SearchStrategy.parallel);
      });

      test('should choose streaming for large result sets', () {
        final manyFiles = List.generate(20, (i) => File('/tmp/block_$i.ctls'));
        final plan = planner.plan(manyFiles, const SearchCriteria.all());
        expect(plan.strategy, SearchStrategy.streaming);
      });

      test('should choose sequential for limited queries', () {
        final plan = planner.plan(testFiles, const SearchCriteria(limit: 50));
        expect(plan.strategy, SearchStrategy.sequential);
      });

      test('should choose batched as default', () {
        final plan = planner.plan(
          testFiles,
          SearchCriteria(levels: {LogLevel.info}),
        );
        expect(plan.strategy, SearchStrategy.batched);
      });

      test('should choose sequential for few files', () {
        final fewFiles = [File('/tmp/block_0.ctls')];
        final plan = planner.plan(fewFiles, const SearchCriteria(limit: 10));
        expect(plan.strategy, SearchStrategy.sequential);
      });
    });

    group('file ordering', () {
      test('should order by filename for time-based queries', () {
        final unorderedFiles = [
          File('/tmp/block_2.ctls'),
          File('/tmp/block_0.ctls'),
          File('/tmp/block_1.ctls'),
        ];

        final plan = planner.plan(
          unorderedFiles,
          SearchCriteria(startTime: DateTime(2026, 1, 19, 10, 0, 0)),
        );

        // Should be in reverse order (newest first)
        expect(plan.files[0].path, contains('block_2'));
        expect(plan.files[1].path, contains('block_1'));
        expect(plan.files[2].path, contains('block_0'));
      });

      test('should keep original order for non-time queries', () {
        final originalFiles = [
          File('/tmp/block_2.ctls'),
          File('/tmp/block_0.ctls'),
          File('/tmp/block_1.ctls'),
        ];

        final plan = planner.plan(
          originalFiles,
          SearchCriteria(levels: {LogLevel.error}),
        );

        expect(plan.files, originalFiles);
      });
    });

    group('result estimation', () {
      test('should estimate high count for match-all', () {
        final plan = planner.plan(testFiles, const SearchCriteria.all());
        expect(plan.estimatedResultCount, greaterThan(1000));
      });

      test('should estimate low count for selective criteria', () {
        final plan = planner.plan(
          testFiles,
          const SearchCriteria(tags: {'Auth'}, messageContains: 'error'),
        );
        expect(plan.estimatedResultCount, lessThan(100));
      });

      test('should scale with file count', () {
        final fewFiles = [File('/tmp/block_0.ctls')];
        final manyFiles = List.generate(100, (i) => File('/tmp/block_$i.ctls'));

        final planFew = planner.plan(fewFiles, const SearchCriteria.all());
        final planMany = planner.plan(manyFiles, const SearchCriteria.all());

        expect(
          planMany.estimatedResultCount,
          greaterThan(planFew.estimatedResultCount * 50),
        );
      });
    });

    group('index usage', () {
      test('should recommend index for tag searches', () {
        expect(
          planner.shouldUseIndex(const SearchCriteria(tags: {'Auth'})),
          isTrue,
        );
      });

      test('should recommend index for text searches', () {
        expect(
          planner.shouldUseIndex(
            const SearchCriteria(messageContains: 'error'),
          ),
          isTrue,
        );
      });

      test('should not recommend index for level-only searches', () {
        expect(
          planner.shouldUseIndex(SearchCriteria(levels: {LogLevel.error})),
          isFalse,
        );
      });

      test('should not recommend index for match-all', () {
        expect(planner.shouldUseIndex(const SearchCriteria.all()), isFalse);
      });
    });

    group('bloom filter usage', () {
      test('should recommend bloom filter for tag searches', () {
        expect(
          planner.shouldUseBloomFilter(const SearchCriteria(tags: {'Auth'})),
          isTrue,
        );
      });

      test('should not recommend bloom filter for text searches', () {
        expect(
          planner.shouldUseBloomFilter(
            const SearchCriteria(messageContains: 'error'),
          ),
          isFalse,
        );
      });

      test('should not recommend bloom filter for match-all', () {
        expect(
          planner.shouldUseBloomFilter(const SearchCriteria.all()),
          isFalse,
        );
      });
    });

    group('QueryPlan', () {
      test('should provide useful toString', () {
        final plan = planner.plan(testFiles, const SearchCriteria.all());
        final str = plan.toString();

        expect(str, contains('files:'));
        expect(str, contains('strategy:'));
        expect(str, contains('selectivity:'));
        expect(str, contains('estimated:'));
      });
    });

    group('edge cases', () {
      test('should handle empty file list', () {
        final plan = planner.plan([], const SearchCriteria.all());
        expect(plan.files, isEmpty);
        expect(plan.estimatedResultCount, 0);
      });

      test('should handle single file', () {
        final plan = planner.plan([
          File('/tmp/block_0.ctls'),
        ], const SearchCriteria.all());
        expect(plan.files, hasLength(1));
        expect(plan.strategy, isNot(SearchStrategy.parallel));
      });

      test('should clamp very low selectivity', () {
        final plan = planner.plan(
          testFiles,
          SearchCriteria(
            levels: {LogLevel.error},
            tags: const {'Auth', 'Database', 'Network'},
            messageContains: 'very specific error message',
            startTime: DateTime(2026, 1, 19, 10, 0, 0),
            endTime: DateTime(2026, 1, 19, 10, 1, 0),
          ),
        );
        expect(plan.selectivity, greaterThan(0.0));
      });
    });
  });
}
