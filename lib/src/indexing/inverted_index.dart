import 'dart:typed_data';
import 'package:ctls_logging/src/encoding/varint.dart';

/// Inverted index mapping terms to block IDs for fast log search.
///
/// [InvertedIndex] creates a searchable index where each term (tag, keyword)
/// maps to the set of block IDs containing that term. This enables fast lookups
/// without scanning all blocks.
///
/// ## Features
///
/// - **Fast lookups**: O(1) term lookup, O(n) for n terms
/// - **AND/OR queries**: Combine multiple terms with set operations
/// - **Memory-efficient**: Stores only term-to-block mappings
///
/// ## Usage Example
///
/// ```dart
/// import 'package:ctls_logging/ctls_logging.dart';
///
/// final index = InvertedIndex();
///
/// // Build index from log blocks
/// index.addTerm('error-tag', 1);  // Block 1 has 'error-tag'
/// index.addTerm('error-tag', 3);  // Block 3 also has 'error-tag'
/// index.addTerm('db-tag', 2);     // Block 2 has 'db-tag'
///
/// // Search for blocks with specific terms
/// final errorBlocks = index.getBlockIds('error-tag');
/// // errorBlocks: {1, 3}
///
/// // Search for blocks with ALL terms (AND)
/// final dbErrorBlocks = index.searchAnd(['error-tag', 'db-tag']);
/// // Only blocks with both tags
///
/// // Search for blocks with ANY term (OR)
/// final anyBlocks = index.searchOr(['error-tag', 'db-tag']);
/// // Blocks with either tag
/// ```
///
/// Used internally by CTLS for accelerating tag-based searches.
class InvertedIndex {
  /// Maps each term to the set of block IDs containing it.
  final Map<String, Set<int>> _index = {};

  /// Creates an empty inverted index.
  InvertedIndex();

  /// Adds a term-to-block mapping to the index.
  ///
  /// Associates [term] with [blockId], indicating that the term appears
  /// in that block. Multiple calls with the same term add to its block set.
  ///
  /// Example:
  /// ```dart
  /// index.addTerm('auth', 5);
  /// ```
  void addTerm(String term, int blockId) {
    _index.putIfAbsent(term, () => <int>{}).add(blockId);
  }

  /// Adds multiple terms for a single block ID.
  ///
  /// Convenience method for indexing multiple terms at once.
  ///
  /// Example:
  /// ```dart
  /// index.addTerms(['auth', 'login', 'user'], 5);
  /// ```
  void addTerms(Iterable<String> terms, int blockId) {
    for (final term in terms) {
      addTerm(term, blockId);
    }
  }

  /// Returns all block IDs containing the specified term.
  ///
  /// Returns an empty set if the term is not in the index.
  ///
  /// Example:
  /// ```dart
  /// final blocks = index.getBlockIds('error');
  /// print('Error appears in blocks: $blocks');
  /// ```
  Set<int> getBlockIds(String term) {
    return _index[term] ?? <int>{};
  }

  /// Finds blocks containing ALL specified terms (AND operation).
  ///
  /// Returns the intersection of block sets for each term. Only blocks
  /// that contain every term in the list are returned.
  ///
  /// Example:
  /// ```dart
  /// // Find blocks with both 'database' AND 'timeout'
  /// final blocks = index.searchAnd(['database', 'timeout']);
  /// ```
  ///
  /// Returns empty set if any term is not found or if terms is empty.
  Set<int> searchAnd(List<String> terms) {
    if (terms.isEmpty) return <int>{};

    // Start with blocks containing first term
    var result = Set<int>.from(getBlockIds(terms[0]));

    // Intersect with blocks containing other terms
    for (var i = 1; i < terms.length; i++) {
      result = result.intersection(getBlockIds(terms[i]));
      if (result.isEmpty) break; // Early exit if no matches
    }

    return result;
  }

  /// Finds blocks containing ANY of the specified terms (OR operation).
  ///
  /// Returns the union of block sets for each term. Blocks containing
  /// at least one term are included.
  ///
  /// Example:
  /// ```dart
  /// // Find blocks with 'error' OR 'warning' OR 'critical'
  /// final blocks = index.searchOr(['error', 'warning', 'critical']);
  /// ```
  Set<int> searchOr(List<String> terms) {
    final result = <int>{};
    for (final term in terms) {
      result.addAll(getBlockIds(term));
    }
    return result;
  }

  /// Removes a term and all its block associations from the index.
  ///
  /// Example:
  /// ```dart
  /// index.removeTerm('obsolete-tag');
  /// ```
  void removeTerm(String term) {
    _index.remove(term);
  }

  /// Removes a block ID from all terms
  void removeBlock(int blockId) {
    _index.forEach((term, blocks) {
      blocks.remove(blockId);
    });
    // Clean up empty entries
    _index.removeWhere((term, blocks) => blocks.isEmpty);
  }

  /// Clears the entire index
  void clear() {
    _index.clear();
  }

  /// Gets all indexed terms
  Set<String> get allTerms => _index.keys.toSet();

  /// Gets total number of terms
  int get termCount => _index.length;

  /// Gets total number of term-block mappings
  int get entryCount {
    var count = 0;
    _index.forEach((term, blocks) {
      count += blocks.length;
    });
    return count;
  }

  /// Serializes index to bytes
  ///
  /// Format:
  /// - VarInt: term count
  /// - For each term:
  ///   - VarInt: term length
  ///   - UTF-8: term bytes
  ///   - VarInt: block count
  ///   - VarInt[]: block IDs
  Uint8List toBytes() {
    final buffer = BytesBuilder();

    // Write term count
    buffer.add(VarInt.encode(_index.length));

    // Write each term and its blocks
    for (final entry in _index.entries) {
      final term = entry.key;
      final blocks = entry.value.toList()..sort();

      // Write term
      final termBytes = term.codeUnits;
      buffer.add(VarInt.encode(termBytes.length));
      buffer.add(Uint8List.fromList(termBytes));

      // Write block count
      buffer.add(VarInt.encode(blocks.length));

      // Write block IDs
      for (final blockId in blocks) {
        buffer.add(VarInt.encode(blockId));
      }
    }

    return buffer.toBytes();
  }

  /// Deserializes index from bytes
  factory InvertedIndex.fromBytes(Uint8List bytes) {
    final index = InvertedIndex();
    var offset = 0;

    // Read term count
    final (int termCount, int termCountBytes) = VarInt.decodeWithLength(
      bytes,
      offset: offset,
    );
    offset += termCountBytes;

    // Read each term
    for (var i = 0; i < termCount; i++) {
      // Read term length
      final (int termLength, int termLengthBytes) = VarInt.decodeWithLength(
        bytes,
        offset: offset,
      );
      offset += termLengthBytes;

      // Read term bytes
      final termBytes = bytes.sublist(offset, offset + termLength);
      final term = String.fromCharCodes(termBytes);
      offset += termLength;

      // Read block count
      final (int blockCount, int blockCountBytes) = VarInt.decodeWithLength(
        bytes,
        offset: offset,
      );
      offset += blockCountBytes;

      // Read block IDs
      for (var j = 0; j < blockCount; j++) {
        final (int blockId, int blockIdBytes) = VarInt.decodeWithLength(
          bytes,
          offset: offset,
        );
        offset += blockIdBytes;
        index.addTerm(term, blockId);
      }
    }

    return index;
  }
}

/// Tokenizes text for indexing
class Tokenizer {
  /// Minimum token length to index
  final int minLength;

  /// Whether to convert to lowercase
  final bool lowercase;

  /// Stop words to exclude from indexing
  final Set<String> stopWords;

  const Tokenizer({
    this.minLength = 2,
    this.lowercase = true,
    this.stopWords = const {},
  });

  /// Default stop words (common English words)
  static const defaultStopWords = {
    'a',
    'an',
    'and',
    'are',
    'as',
    'at',
    'be',
    'by',
    'for',
    'from',
    'has',
    'he',
    'in',
    'is',
    'it',
    'its',
    'of',
    'on',
    'that',
    'the',
    'to',
    'was',
    'will',
    'with',
  };

  /// Tokenizes text into indexable terms
  List<String> tokenize(String text) {
    var normalized = text;
    if (lowercase) {
      normalized = normalized.toLowerCase();
    }

    // Split on non-alphanumeric characters
    final tokens = normalized.split(RegExp(r'[^\w]+'));

    // Filter tokens
    return tokens
        .where((token) => token.length >= minLength)
        .where((token) => !stopWords.contains(token))
        .toList();
  }

  /// Tokenizes and returns unique terms
  Set<String> tokenizeUnique(String text) {
    return tokenize(text).toSet();
  }
}
