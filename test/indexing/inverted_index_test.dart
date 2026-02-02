import 'package:test/test.dart';
import 'package:ctls_logging/src/indexing/inverted_index.dart';

void main() {
  group('InvertedIndex', () {
    late InvertedIndex index;

    setUp(() {
      index = InvertedIndex();
    });

    group('basic operations', () {
      test('should add term', () {
        index.addTerm('error', 1);
        expect(index.getBlockIds('error'), {1});
      });

      test('should add multiple blocks for same term', () {
        index.addTerm('error', 1);
        index.addTerm('error', 2);
        index.addTerm('error', 3);
        expect(index.getBlockIds('error'), {1, 2, 3});
      });

      test('should add multiple terms for same block', () {
        index.addTerms(['error', 'warning', 'critical'], 1);
        expect(index.getBlockIds('error'), {1});
        expect(index.getBlockIds('warning'), {1});
        expect(index.getBlockIds('critical'), {1});
      });

      test('should return empty set for unknown term', () {
        expect(index.getBlockIds('unknown'), isEmpty);
      });

      test('should remove term', () {
        index.addTerm('error', 1);
        index.removeTerm('error');
        expect(index.getBlockIds('error'), isEmpty);
      });

      test('should remove block from all terms', () {
        index.addTerm('error', 1);
        index.addTerm('warning', 1);
        index.addTerm('error', 2);

        index.removeBlock(1);

        expect(index.getBlockIds('error'), {2});
        expect(index.getBlockIds('warning'), isEmpty);
      });

      test('should clear index', () {
        index.addTerm('error', 1);
        index.addTerm('warning', 2);

        index.clear();

        expect(index.termCount, 0);
        expect(index.getBlockIds('error'), isEmpty);
      });
    });

    group('search operations', () {
      setUp(() {
        // Block 1: error, database
        index.addTerms(['error', 'database'], 1);

        // Block 2: error, network
        index.addTerms(['error', 'network'], 2);

        // Block 3: warning, database
        index.addTerms(['warning', 'database'], 3);
      });

      test('should search with AND', () {
        // Blocks with both 'error' AND 'database'
        final result = index.searchAnd(['error', 'database']);
        expect(result, {1});
      });

      test('should search with OR', () {
        // Blocks with 'error' OR 'warning'
        final result = index.searchOr(['error', 'warning']);
        expect(result, {1, 2, 3});
      });

      test('should return empty for AND with no matches', () {
        final result = index.searchAnd(['error', 'nonexistent']);
        expect(result, isEmpty);
      });

      test('should return empty for OR with no matches', () {
        final result = index.searchOr(['nonexistent1', 'nonexistent2']);
        expect(result, isEmpty);
      });

      test('should handle single term search', () {
        final result = index.searchAnd(['error']);
        expect(result, {1, 2});
      });

      test('should handle three-term AND', () {
        index.addTerm('critical', 1);
        final result = index.searchAnd(['error', 'database', 'critical']);
        expect(result, {1});
      });
    });

    group('statistics', () {
      test('should count terms', () {
        index.addTerm('error', 1);
        index.addTerm('warning', 2);
        expect(index.termCount, 2);
      });

      test('should count entries', () {
        index.addTerm('error', 1);
        index.addTerm('error', 2);
        index.addTerm('warning', 3);
        expect(index.entryCount, 3);
      });

      test('should get all terms', () {
        index.addTerm('error', 1);
        index.addTerm('warning', 2);
        expect(index.allTerms, {'error', 'warning'});
      });
    });

    group('serialization', () {
      test('should serialize and deserialize', () {
        index.addTerm('error', 1);
        index.addTerm('error', 2);
        index.addTerm('warning', 3);

        final bytes = index.toBytes();
        final deserialized = InvertedIndex.fromBytes(bytes);

        expect(deserialized.getBlockIds('error'), {1, 2});
        expect(deserialized.getBlockIds('warning'), {3});
      });

      test('should roundtrip empty index', () {
        final bytes = index.toBytes();
        final deserialized = InvertedIndex.fromBytes(bytes);

        expect(deserialized.termCount, 0);
      });

      test('should roundtrip large index', () {
        for (var i = 0; i < 100; i++) {
          index.addTerm('term_$i', i);
          index.addTerm('term_$i', i + 100);
        }

        final bytes = index.toBytes();
        final deserialized = InvertedIndex.fromBytes(bytes);

        expect(deserialized.termCount, 100);
        expect(deserialized.getBlockIds('term_50'), {50, 150});
      });
    });

    group('log search scenarios', () {
      test('should index log tags', () {
        index.addTerm('Auth', 1);
        index.addTerm('Database', 2);
        index.addTerm('Auth', 3);

        expect(index.searchOr(['Auth']), {1, 3});
        expect(index.searchOr(['Database']), {2});
      });

      test('should find logs by error level', () {
        index.addTerm('ERROR', 1);
        index.addTerm('ERROR', 2);
        index.addTerm('WARNING', 3);

        final errorBlocks = index.getBlockIds('ERROR');
        expect(errorBlocks, {1, 2});
      });

      test('should combine tag and level search', () {
        // Block 1: Auth + ERROR
        index.addTerms(['Auth', 'ERROR'], 1);

        // Block 2: Database + ERROR
        index.addTerms(['Database', 'ERROR'], 2);

        // Block 3: Auth + WARNING
        index.addTerms(['Auth', 'WARNING'], 3);

        // Find Auth errors
        final authErrors = index.searchAnd(['Auth', 'ERROR']);
        expect(authErrors, {1});
      });
    });

    group('edge cases', () {
      test('should handle duplicate adds', () {
        index.addTerm('error', 1);
        index.addTerm('error', 1); // Duplicate

        expect(index.getBlockIds('error'), {1});
      });

      test('should handle special characters in terms', () {
        index.addTerm('error@test.com', 1);
        expect(index.getBlockIds('error@test.com'), {1});
      });

      test('should handle unicode terms', () {
        index.addTerm('错误', 1);
        expect(index.getBlockIds('错误'), {1});
      });

      test('should handle very long terms', () {
        final longTerm = 'a' * 1000;
        index.addTerm(longTerm, 1);
        expect(index.getBlockIds(longTerm), {1});
      });
    });
  });

  group('Tokenizer', () {
    late Tokenizer tokenizer;

    setUp(() {
      tokenizer = const Tokenizer();
    });

    group('basic tokenization', () {
      test('should tokenize simple text', () {
        final tokens = tokenizer.tokenize('User logged in successfully');
        expect(tokens, ['user', 'logged', 'in', 'successfully']);
      });

      test('should handle punctuation', () {
        final tokens = tokenizer.tokenize('Error: connection failed!');
        expect(tokens, ['error', 'connection', 'failed']);
      });

      test('should filter short tokens', () {
        final tokens = tokenizer.tokenize('A user logged in');
        expect(tokens, ['user', 'logged', 'in']);
      });

      test('should convert to lowercase', () {
        final tokens = tokenizer.tokenize('ERROR Warning Info');
        expect(tokens, ['error', 'warning', 'info']);
      });

      test('should handle empty string', () {
        final tokens = tokenizer.tokenize('');
        expect(tokens, isEmpty);
      });
    });

    group('stop words', () {
      test('should filter stop words', () {
        final tokenizer = Tokenizer(stopWords: Tokenizer.defaultStopWords);
        final tokens = tokenizer.tokenize('The user is logged in');
        expect(tokens, ['user', 'logged']);
      });

      test('should work without stop words', () {
        final tokens = tokenizer.tokenize('The user is logged in');
        expect(tokens, ['the', 'user', 'is', 'logged', 'in']);
      });
    });

    group('unique tokens', () {
      test('should return unique tokens', () {
        final tokens = tokenizer.tokenizeUnique('error error warning error');
        expect(tokens, {'error', 'warning'});
      });
    });

    group('custom settings', () {
      test('should respect min length', () {
        final customTokenizer = const Tokenizer(minLength: 5);
        final tokens = customTokenizer.tokenize('ab abc abcde abcdef');
        expect(tokens, ['abcde', 'abcdef']);
      });

      test('should preserve case when configured', () {
        final customTokenizer = const Tokenizer(lowercase: false);
        final tokens = customTokenizer.tokenize('ERROR Warning');
        expect(tokens, ['ERROR', 'Warning']);
      });
    });

    group('log message scenarios', () {
      test('should tokenize API log', () {
        final tokens = tokenizer.tokenize('GET /api/users/123 returned 404');
        expect(tokens, contains('get'));
        expect(tokens, contains('api'));
        expect(tokens, contains('users'));
        expect(tokens, contains('123'));
        expect(tokens, contains('returned'));
        expect(tokens, contains('404'));
      });

      test('should tokenize error message', () {
        final tokens = tokenizer.tokenize(
          'Connection timeout after 30 seconds',
        );
        expect(tokens, contains('connection'));
        expect(tokens, contains('timeout'));
        expect(tokens, contains('after'));
        expect(tokens, contains('30'));
        expect(tokens, contains('seconds'));
      });

      test('should handle special characters', () {
        final tokens = tokenizer.tokenize('user@example.com logged in');
        expect(tokens, contains('user'));
        expect(tokens, contains('example'));
        expect(tokens, contains('com'));
        expect(tokens, contains('logged'));
      });
    });
  });
}
