class OcrFieldParserResult {
  const OcrFieldParserResult({this.curp, this.birthDate});

  final String? curp;
  final DateTime? birthDate;
}

class OcrFieldParser {
  static OcrFieldParserResult parse(String text) {
    final normalized = text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9/\\-]'), ' ');
    final compact = normalized.replaceAll(' ', '');
    final curpMatch = RegExp(r'[A-Z]{4}[0-9]{6}[A-Z]{6}[A-Z0-9][0-9]').firstMatch(compact);
    final dateMatch = RegExp(r'(?<![0-9])([0-3]?[0-9])[/-]([0-1]?[0-9])[/-]((?:19|20)[0-9]{2})(?![0-9])')
        .firstMatch(normalized);

    DateTime? birthDate;
    if (dateMatch != null) {
      final day = int.tryParse(dateMatch.group(1)!);
      final month = int.tryParse(dateMatch.group(2)!);
      final year = int.tryParse(dateMatch.group(3)!);
      if (day != null && month != null && year != null) {
        final candidate = DateTime(year, month, day);
        if (candidate.year == year && candidate.month == month && candidate.day == day) {
          birthDate = candidate;
        }
      }
    }

    return OcrFieldParserResult(
      curp: curpMatch?.group(0),
      birthDate: birthDate,
    );
  }
}
