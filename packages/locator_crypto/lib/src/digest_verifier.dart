import 'crypto_contracts.dart';

/// Result of hashing one byte stream with an approved [CryptoProvider].
///
/// This type does not compute a digest itself. It only compares the provider's
/// result with the digest carried by a signed protocol document.
final class DigestVerificationResult {
  const DigestVerificationResult({
    required this.expected,
    required this.actual,
    required this.matches,
  });

  final DigestValue expected;
  final DigestValue actual;
  final bool matches;
}

/// Narrow digest-verification port used by package ingestion.
abstract interface class StreamDigestVerifier {
  /// Computes a digest through the approved provider without buffering input.
  Future<DigestValue> digest(
    Stream<List<int>> input,
    DigestAlgorithm algorithm,
  );

  Future<DigestVerificationResult> verify(
    Stream<List<int>> input,
    DigestValue expected,
  );
}

/// Adapts the existing platform-neutral [CryptoProvider] to a verifier.
///
/// It deliberately contains no SHA-256, SM3, signature, key wrapping or
/// encryption implementation. Production security still depends on the
/// injected, organization-approved provider.
final class CryptoProviderDigestVerifier implements StreamDigestVerifier {
  const CryptoProviderDigestVerifier(this.provider);

  final CryptoProvider provider;

  @override
  Future<DigestValue> digest(
    Stream<List<int>> input,
    DigestAlgorithm algorithm,
  ) => provider.digest(input, algorithm);

  @override
  Future<DigestVerificationResult> verify(
    Stream<List<int>> input,
    DigestValue expected,
  ) async {
    final DigestValue actual = await digest(input, expected.algorithm);
    return DigestVerificationResult(
      expected: expected,
      actual: actual,
      matches: constantTimeDigestEquals(expected, actual),
    );
  }
}

/// Compares canonical digest representations without data-dependent early exit.
///
/// Digest values are normally public integrity metadata, but keeping comparison
/// behavior uniform avoids accidental reuse of ordinary string equality in a
/// future authentication decision.
bool constantTimeDigestEquals(DigestValue left, DigestValue right) {
  final String leftValue = '${left.algorithm.wireName}:${left.hexValue}';
  final String rightValue = '${right.algorithm.wireName}:${right.hexValue}';
  final int maxLength = leftValue.length > rightValue.length
      ? leftValue.length
      : rightValue.length;
  int difference = leftValue.length ^ rightValue.length;
  for (int index = 0; index < maxLength; index += 1) {
    final int leftUnit = index < leftValue.length
        ? leftValue.codeUnitAt(index)
        : 0;
    final int rightUnit = index < rightValue.length
        ? rightValue.codeUnitAt(index)
        : 0;
    difference |= leftUnit ^ rightUnit;
  }
  return difference == 0;
}
