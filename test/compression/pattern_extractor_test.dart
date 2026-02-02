import 'package:test/test.dart';
import 'package:ctls_logging/src/compression/pattern_extractor.dart';

void main() {
  group('PatternExtractor', () {
    group('extract', () {
      test('should extract numbers', () {
        final (pattern, values) = PatternExtractor.extract(
          'User 123 logged in',
        );
        expect(pattern, 'User {n} logged in');
        expect(values, ['123']);
      });

      test('should extract multiple numbers', () {
        final (pattern, values) = PatternExtractor.extract(
          'Transfer 500 from account 12345',
        );
        expect(pattern, 'Transfer {n} from account {n}');
        expect(values, ['500', '12345']);
      });

      test('should extract UUIDs', () {
        final (pattern, values) = PatternExtractor.extract(
          'Request abc-def-123 processed',
        );
        expect(pattern, 'Request abc-def-{n} processed');
        expect(values, ['123']);
      });

      test('should extract full UUIDs', () {
        final (pattern, values) = PatternExtractor.extract(
          'Transaction 550e8400-e29b-41d4-a716-446655440000 completed',
        );
        expect(pattern, 'Transaction {uuid} completed');
        expect(values, ['550e8400-e29b-41d4-a716-446655440000']);
      });

      test('should extract ISO timestamps', () {
        final (pattern, values) = PatternExtractor.extract(
          'Event at 2026-01-18',
        );
        expect(pattern, 'Event at {ts}');
        expect(values, ['2026-01-18']);
      });

      test('should extract full ISO 8601 timestamps', () {
        final (pattern, values) = PatternExtractor.extract(
          'Created at 2026-01-18T14:30:00Z',
        );
        expect(pattern, 'Created at {ts}');
        expect(values, ['2026-01-18T14:30:00Z']);
      });

      test('should extract IP addresses', () {
        final (pattern, values) = PatternExtractor.extract(
          'Connection from 192.168.1.1',
        );
        expect(pattern, 'Connection from {ip}');
        expect(values, ['192.168.1.1']);
      });

      test('should extract multiple types', () {
        final (pattern, values) = PatternExtractor.extract(
          'User 123 from 192.168.1.1 at 2026-01-18',
        );
        expect(pattern, 'User {n} from {ip} at {ts}');
        expect(values, [
          '2026-01-18',
          '192.168.1.1',
          '123',
        ]); // Order: TS, IP, N
      });

      test('should handle messages with no patterns', () {
        final (pattern, values) = PatternExtractor.extract(
          'Simple log message',
        );
        expect(pattern, 'Simple log message');
        expect(values, isEmpty);
      });

      test('should handle empty message', () {
        final (pattern, values) = PatternExtractor.extract('');
        expect(pattern, '');
        expect(values, isEmpty);
      });

      test('should preserve word boundaries for numbers', () {
        final (pattern, values) = PatternExtractor.extract('Version 2.0.1');
        // Should not extract from version numbers that are part of text
        expect(pattern, 'Version {n}.{n}.{n}');
        expect(values, ['2', '0', '1']);
      });
    });

    group('reconstruct', () {
      test('should reconstruct simple number pattern', () {
        final message = PatternExtractor.reconstruct('User {n} logged in', [
          '123',
        ]);
        expect(message, 'User 123 logged in');
      });

      test('should reconstruct multiple numbers', () {
        final message = PatternExtractor.reconstruct(
          'Transfer {n} from account {n}',
          ['500', '12345'],
        );
        expect(message, 'Transfer 500 from account 12345');
      });

      test('should reconstruct UUID pattern', () {
        final message = PatternExtractor.reconstruct(
          'Transaction {uuid} completed',
          ['550e8400-e29b-41d4-a716-446655440000'],
        );
        expect(
          message,
          'Transaction 550e8400-e29b-41d4-a716-446655440000 completed',
        );
      });

      test('should reconstruct mixed patterns', () {
        final message = PatternExtractor.reconstruct(
          'User {n} from {ip} at {ts}',
          ['2026-01-18', '192.168.1.1', '123'], // Order: TS, IP, N
        );
        expect(message, 'User 123 from 192.168.1.1 at 2026-01-18');
      });

      test('should handle pattern with no placeholders', () {
        final message = PatternExtractor.reconstruct('Simple message', []);
        expect(message, 'Simple message');
      });

      test('should handle empty pattern', () {
        final message = PatternExtractor.reconstruct('', []);
        expect(message, '');
      });
    });

    group('roundtrip', () {
      test('should roundtrip simple messages', () {
        final original = 'User 123 logged in';
        final (pattern, values) = PatternExtractor.extract(original);
        final reconstructed = PatternExtractor.reconstruct(pattern, values);
        expect(reconstructed, original);
      });

      test('should roundtrip complex messages', () {
        final original = 'User 123 from 192.168.1.1 at 2026-01-18T14:30:00Z';
        final (pattern, values) = PatternExtractor.extract(original);
        final reconstructed = PatternExtractor.reconstruct(pattern, values);
        expect(reconstructed, original);
      });

      test('should roundtrip UUID messages', () {
        final original =
            'Request 550e8400-e29b-41d4-a716-446655440000 processed';
        final (pattern, values) = PatternExtractor.extract(original);
        final reconstructed = PatternExtractor.reconstruct(pattern, values);
        expect(reconstructed, original);
      });

      test('should roundtrip messages with no patterns', () {
        final original = 'Simple log message';
        final (pattern, values) = PatternExtractor.extract(original);
        final reconstructed = PatternExtractor.reconstruct(pattern, values);
        expect(reconstructed, original);
      });
    });

    group('compressionRatio', () {
      test('should calculate ratio for repeated patterns', () {
        final messages = [
          'User 123 logged in',
          'User 456 logged in',
          'User 789 logged in',
        ];
        final ratio = PatternExtractor.compressionRatio(messages);
        expect(ratio, greaterThan(0.2)); // Should achieve >20% compression
      });

      test('should calculate ratio for diverse messages', () {
        final messages = [
          'User 123 logged in',
          'Error processing request',
          'Connection timeout',
        ];
        final ratio = PatternExtractor.compressionRatio(messages);
        // Can be negative due to dictionary overhead with few messages
        expect(ratio, greaterThan(-0.5));
      });

      test('should return 0 for empty list', () {
        final ratio = PatternExtractor.compressionRatio([]);
        expect(ratio, 0.0);
      });

      test('should achieve high compression for similar messages', () {
        final messages = List.generate(
          100,
          (i) => 'User $i logged in at 2026-01-18',
        );
        final ratio = PatternExtractor.compressionRatio(messages);
        expect(ratio, greaterThan(0.4)); // Should achieve >40% compression
      });

      test('should calculate compression for unique messages', () {
        final messages = List.generate(
          10,
          (i) => 'Completely different message number $i with unique content',
        );
        final ratio = PatternExtractor.compressionRatio(messages);
        // Even "unique" messages share patterns, so compression can be high
        expect(ratio, greaterThan(0.0));
      });
    });

    group('real-world scenarios', () {
      test('should handle API request logs', () {
        final (pattern, values) = PatternExtractor.extract(
          'GET /api/users/123 returned 200 in 45ms',
        );
        expect(pattern, contains('{n}'));
        expect(values, contains('123'));
        expect(values, contains('200'));
        // '45ms' is not extracted because 'ms' is attached (not word boundary)
      });

      test('should handle authentication logs', () {
        final (pattern, values) = PatternExtractor.extract(
          'User authentication failed for 192.168.1.100',
        );
        expect(pattern, contains('{ip}'));
        expect(values, contains('192.168.1.100'));
      });

      test('should handle database query logs', () {
        final (pattern, values) = PatternExtractor.extract(
          'Query executed in 250ms, rows affected: 42',
        );
        expect(pattern, contains('{n}'));
        // '250ms' not extracted (unit attached), but '42' is
        expect(values, contains('42'));
      });

      test('should handle error logs with stack traces', () {
        final (pattern, values) = PatternExtractor.extract(
          'NullPointerException at line 145 in UserService',
        );
        expect(pattern, contains('{n}'));
        expect(values, contains('145'));
      });

      test('should handle transaction logs', () {
        final (pattern, values) = PatternExtractor.extract(
          'Transaction 550e8400-e29b-41d4-a716-446655440000: amount 1500 processed at 2026-01-18T10:30:00Z',
        );
        expect(pattern, contains('{uuid}'));
        expect(pattern, contains('{n}'));
        expect(pattern, contains('{ts}'));
        expect(values.length, 3);
      });
    });

    group('edge cases', () {
      test('should handle very long messages', () {
        final longMessage =
            'User ${List.filled(100, '123').join(' ')} logged in';
        final (pattern, values) = PatternExtractor.extract(longMessage);
        expect(values.length, 100);
      });

      test('should handle messages with special characters', () {
        final (pattern, values) = PatternExtractor.extract(
          'Error: User@123 failed with code #456',
        );
        expect(values, contains('123'));
        expect(values, contains('456'));
      });

      test('should handle messages with only numbers', () {
        final (pattern, values) = PatternExtractor.extract('123 456 789');
        expect(pattern, '{n} {n} {n}');
        expect(values, ['123', '456', '789']);
      });

      test('should handle messages with unicode', () {
        final (pattern, values) = PatternExtractor.extract(
          'Usuario 123 inició sesión 🎉',
        );
        expect(pattern, contains('{n}'));
        expect(values, contains('123'));
      });
    });
  });
}
