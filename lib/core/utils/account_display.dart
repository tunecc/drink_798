/// Masks a stored token for display.
///
/// Values of eight characters or fewer are fully masked: showing the first
/// and last four of an eight-character value would reveal the whole token.
String maskToken(String token) {
  if (token.length <= 8) return '****';
  return '${token.substring(0, 4)}****${token.substring(token.length - 4)}';
}
