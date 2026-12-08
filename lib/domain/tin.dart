/// Philippine Taxpayer Identification Number: nine digits identify the
/// taxpayer, the digits after them identify the branch (head office = zeros).
///
/// Only the shape is checked. The app does not verify that a TIN is issued or
/// belongs to the name beside it.
library;

class Tin {
  const Tin(this.base, this.branch);

  /// The nine taxpayer digits.
  final String base;

  /// Branch digits as written on the document ("" when none were given).
  final String branch;

  /// Branch code padded to [width] digits, or null when it does not fit.
  String? branchPadded(int width) {
    final trimmed = branch.replaceFirst(RegExp(r'^0+'), '');
    if (trimmed.length > width) return null;
    return trimmed.padLeft(width, '0');
  }

  /// "123-456-789-0000"
  String get display {
    final b =
        '${base.substring(0, 3)}-${base.substring(3, 6)}-'
        '${base.substring(6)}';
    return branch.isEmpty ? b : '$b-$branch';
  }

  String get digits => '$base$branch';
}

/// Accepts 9 digits (no branch) or 12–14 digits (3–5 branch digits), with any
/// dashes or spaces. Null for anything else.
Tin? parseTin(String input) {
  if (RegExp(r'[^\d\s-]').hasMatch(input)) return null;
  final d = input.replaceAll(RegExp(r'\D'), '');
  if (d.length == 9) return Tin(d, '');
  if (d.length >= 12 && d.length <= 14) {
    return Tin(d.substring(0, 9), d.substring(9));
  }
  return null;
}

/// The nine-digit part of whatever was typed, or "" when it is not a TIN.
String tinBase(String input) => parseTin(input)?.base ?? '';
