/// SemVer 2.0: `major.minor.patch[-prerelease][+build]`. O build não conta na
/// precedência; uma pré-release vem antes da versão final (1.0.0-rc.1 < 1.0.0).
final class SemanticVersion {
  const SemanticVersion(this.major, this.minor, this.patch, this.preRelease);

  final int major;
  final int minor;
  final int patch;
  final List<String> preRelease;

  static final RegExp _pattern = RegExp(
    r'^v?(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$',
  );

  static SemanticVersion? tryParse(String raw) {
    final match = _pattern.firstMatch(raw.trim());
    if (match == null) return null;
    final preRelease = match.group(4)?.split('.') ?? const <String>[];
    if (preRelease.any((part) => part.isEmpty)) return null;
    return SemanticVersion(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
      preRelease,
    );
  }

  int compareTo(SemanticVersion other) {
    for (final (a, b) in [
      (major, other.major),
      (minor, other.minor),
      (patch, other.patch),
    ]) {
      if (a != b) return a < b ? -1 : 1;
    }
    return _comparePreRelease(preRelease, other.preRelease);
  }
}

int _comparePreRelease(List<String> a, List<String> b) {
  if (a.isEmpty && b.isEmpty) return 0;
  if (a.isEmpty) return 1;
  if (b.isEmpty) return -1;
  for (var i = 0; i < a.length && i < b.length; i++) {
    final result = _compareIdentifier(a[i], b[i]);
    if (result != 0) return result;
  }
  return a.length.compareTo(b.length);
}

int _compareIdentifier(String a, String b) {
  final numberA = int.tryParse(a);
  final numberB = int.tryParse(b);
  if (numberA != null && numberB != null) return numberA.compareTo(numberB);
  if (numberA != null) return -1;
  if (numberB != null) return 1;
  return a.compareTo(b);
}

/// Versão inválida em qualquer lado nunca é "mais nova".
bool isNewerSemanticVersion(String current, String candidate) {
  final currentVersion = SemanticVersion.tryParse(current);
  final candidateVersion = SemanticVersion.tryParse(candidate);
  if (currentVersion == null || candidateVersion == null) return false;
  return candidateVersion.compareTo(currentVersion) > 0;
}
