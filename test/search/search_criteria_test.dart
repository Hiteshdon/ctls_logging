import 'package:test/test.dart';
import 'package:ctls_logging/ctls_logging.dart';

void main() {
  group('SearchCriteria', () {
    late LogEntry testEntry;

    setUp(() {
      testEntry = LogEntry(
        timestamp: DateTime(2026, 1, 19, 12, 0, 0),
        level: LogLevel.info,
        tag: 'Auth',
        message: 'User 123 logged in successfully',
      );
    });

    group('level filtering', () {
      test('should match when level is in filter', () {
        final criteria = SearchCriteria(levels: {LogLevel.info});
        expect(criteria.matches(testEntry), isTrue);
      });

      test('should not match when level is not in filter', () {
        final criteria = SearchCriteria(levels: {LogLevel.error});
        expect(criteria.matches(testEntry), isFalse);
      });

      test('should match all levels when filter is empty', () {
        final criteria = const SearchCriteria(levels: {});
        expect(criteria.matches(testEntry), isTrue);
      });

      test('should match multiple levels', () {
        final criteria = SearchCriteria(
          levels: {LogLevel.info, LogLevel.warning},
        );
        expect(criteria.matches(testEntry), isTrue);
      });
    });

    group('tag filtering', () {
      test('should match when tag is in filter', () {
        final criteria = const SearchCriteria(tags: {'Auth'});
        expect(criteria.matches(testEntry), isTrue);
      });

      test('should not match when tag is not in filter', () {
        final criteria = const SearchCriteria(tags: {'Database'});
        expect(criteria.matches(testEntry), isFalse);
      });

      test('should match all tags when filter is empty', () {
        final criteria = const SearchCriteria(tags: {});
        expect(criteria.matches(testEntry), isTrue);
      });
    });

    group('message text filtering', () {
      test('should match when text is found (case insensitive)', () {
        final criteria = const SearchCriteria(messageContains: 'logged in');
        expect(criteria.matches(testEntry), isTrue);
      });

      test('should match with different case', () {
        final criteria = const SearchCriteria(messageContains: 'LOGGED IN');
        expect(criteria.matches(testEntry), isTrue);
      });

      test('should not match when text is not found', () {
        final criteria = const SearchCriteria(messageContains: 'logged out');
        expect(criteria.matches(testEntry), isFalse);
      });

      test('should match all when text filter is null', () {
        final criteria = const SearchCriteria(messageContains: null);
        expect(criteria.matches(testEntry), isTrue);
      });

      test('should match all when text filter is empty', () {
        final criteria = const SearchCriteria(messageContains: '');
        expect(criteria.matches(testEntry), isTrue);
      });
    });

    group('time range filtering', () {
      test('should match when within time range', () {
        final criteria = SearchCriteria(
          startTime: DateTime(2026, 1, 19, 11, 0, 0),
          endTime: DateTime(2026, 1, 19, 13, 0, 0),
        );
        expect(criteria.matches(testEntry), isTrue);
      });

      test('should not match when before start time', () {
        final criteria = SearchCriteria(
          startTime: DateTime(2026, 1, 19, 13, 0, 0),
        );
        expect(criteria.matches(testEntry), isFalse);
      });

      test('should not match when after end time', () {
        final criteria = SearchCriteria(
          endTime: DateTime(2026, 1, 19, 11, 0, 0),
        );
        expect(criteria.matches(testEntry), isFalse);
      });

      test('should match at exact start time', () {
        final criteria = SearchCriteria(
          startTime: DateTime(2026, 1, 19, 12, 0, 0),
        );
        expect(criteria.matches(testEntry), isTrue);
      });

      test('should match at exact end time', () {
        final criteria = SearchCriteria(
          endTime: DateTime(2026, 1, 19, 12, 0, 0),
        );
        expect(criteria.matches(testEntry), isTrue);
      });
    });

    group('combined filters', () {
      test('should match when all criteria are met', () {
        final criteria = SearchCriteria(
          levels: {LogLevel.info},
          tags: {'Auth'},
          messageContains: 'logged',
          startTime: DateTime(2026, 1, 19, 11, 0, 0),
          endTime: DateTime(2026, 1, 19, 13, 0, 0),
        );
        expect(criteria.matches(testEntry), isTrue);
      });

      test('should not match when one criterion fails', () {
        final criteria = SearchCriteria(
          levels: {LogLevel.info},
          tags: {'Database'}, // Wrong tag
          messageContains: 'logged',
        );
        expect(criteria.matches(testEntry), isFalse);
      });
    });

    group('matchesAll', () {
      test('should return true for criteria with no filters', () {
        final criteria = const SearchCriteria();
        expect(criteria.matchesAll, isTrue);
      });

      test('should return false when level filter is set', () {
        final criteria = SearchCriteria(levels: {LogLevel.info});
        expect(criteria.matchesAll, isFalse);
      });

      test('should return false when tag filter is set', () {
        final criteria = const SearchCriteria(tags: {'Auth'});
        expect(criteria.matchesAll, isFalse);
      });

      test('should return false when message filter is set', () {
        final criteria = const SearchCriteria(messageContains: 'test');
        expect(criteria.matchesAll, isFalse);
      });

      test('should return false when time filter is set', () {
        final criteria = SearchCriteria(startTime: DateTime(2026, 1, 19));
        expect(criteria.matchesAll, isFalse);
      });
    });

    group('SearchCriteria.all', () {
      test('should match everything', () {
        final criteria = const SearchCriteria.all();
        expect(criteria.matchesAll, isTrue);
        expect(criteria.matches(testEntry), isTrue);
      });
    });

    group('toString', () {
      test('should show all filters', () {
        final criteria = SearchCriteria(
          levels: {LogLevel.error},
          tags: {'Auth'},
          messageContains: 'test',
          limit: 100,
        );
        final str = criteria.toString();
        expect(str, contains('levels'));
        expect(str, contains('tags'));
        expect(str, contains('message'));
        expect(str, contains('limit'));
      });

      test('should show SearchCriteria.all for empty criteria', () {
        final criteria = const SearchCriteria();
        expect(criteria.toString(), 'SearchCriteria.all');
      });
    });
  });
}
