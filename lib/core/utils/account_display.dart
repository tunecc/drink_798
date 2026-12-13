/// Masks a stored token for display.
///
/// Values of eight characters or fewer are fully masked: showing the first
/// and last four of an eight-character value would reveal the whole token.
String maskToken(String token) {
  if (token.length <= 8) return '****';
  return '${token.substring(0, 4)}****${token.substring(token.length - 4)}';
}

/// Token fingerprint for diagnostics: length plus the masked value.
///
/// The length stays visible because it helps distinguish the qlife main/app
/// slots without revealing any additional characters.
String tokenFingerprint(String token) {
  if (token.isEmpty) return 'empty';
  return 'len=${token.length} ${maskToken(token)}';
}

/// Masks an account or device identifier, keeping only its last four
/// characters. Values of four characters or fewer are fully masked.
String maskIdentifier(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return '-';
  if (trimmed.length <= 4) return '****';
  return '****${trimmed.substring(trimmed.length - 4)}';
}
