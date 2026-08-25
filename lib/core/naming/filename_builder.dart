class FilenameBuilder {
  static String buildStem({
    required String nombres,
    required String paterno,
    required String materno,
    required DateTime fechaNacimiento,
    required String municipioInegi,
  }) {
    final firstNames = _tokens(nombres);
    if (firstNames.isEmpty) {
      throw const FormatException('El nombre es obligatorio.');
    }

    final nombre = firstNames.first +
        (firstNames.length > 1 ? '-${firstNames[1][0]}' : '');
    final paternal = _tokens(paterno).join('_');
    final maternal = _tokens(materno).join('_');
    final date = _date(fechaNacimiento);
    final municipality = _municipality(municipioInegi);

    return '${nombre}_${paternal.isEmpty ? 'SIN_APELLIDO' : paternal}_'
        '${maternal.isEmpty ? 'SIN_APELLIDO' : maternal}_$date-$municipality';
  }

  static String linkSuffix(String link) {
    final compact = link.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    if (compact.isEmpty) return 'NONE';
    return compact.length <= 4 ? compact.padLeft(4, '0') : compact.substring(compact.length - 4);
  }

  static String cutFolderName(DateTime timestamp, String destinationLink) {
    final stamp = '${timestamp.year.toString().padLeft(4, '0')}'
        '${timestamp.month.toString().padLeft(2, '0')}'
        '${timestamp.day.toString().padLeft(2, '0')}-'
        '${timestamp.hour.toString().padLeft(2, '0')}'
        '${timestamp.minute.toString().padLeft(2, '0')}'
        '${timestamp.second.toString().padLeft(2, '0')}';
    return 'CORTE_${stamp}_LINK-${linkSuffix(destinationLink)}';
  }

  static String normalizeForIdentity(String value) =>
      _tokens(value).join(' ');

  static List<String> _tokens(String value) => value
      .trim()
      .toUpperCase()
      .replaceAll('Á', 'A')
      .replaceAll('É', 'E')
      .replaceAll('Í', 'I')
      .replaceAll('Ó', 'O')
      .replaceAll('Ú', 'U')
      .replaceAll('Ü', 'U')
      .replaceAll('Ñ', 'N')
      .replaceAll(RegExp(r'[^A-Z0-9 ]'), ' ')
      .split(RegExp(r'\s+'))
      .where((token) => token.isNotEmpty)
      .toList();

  static String _date(DateTime date) => '${date.day.toString().padLeft(2, '0')}'
      '${date.month.toString().padLeft(2, '0')}'
      '${date.year.toString().padLeft(4, '0')}';

  static String _municipality(String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty || digits.length > 3) {
      throw const FormatException('La clave INEGI municipal debe tener 1 a 3 dígitos.');
    }
    return digits.padLeft(3, '0');
  }
}
