import 'package:flutter_test/flutter_test.dart';

import 'package:idc_rebuild/core/naming/filename_builder.dart';

void main() {
  test('construye el nombre solicitado con segundo nombre abreviado', () {
    final result = FilenameBuilder.buildStem(
      nombres: 'Juan Alberto',
      paterno: 'Pérez',
      materno: 'López',
      fechaNacimiento: DateTime(1996, 9, 8),
      municipioInegi: '39',
    );

    expect(result, 'JUAN-A_PEREZ_LOPEZ_08091996-039');
  });

  test('obtiene los últimos cuatro caracteres alfanuméricos del enlace', () {
    expect(FilenameBuilder.linkSuffix('https://example.test/doc/ab-1a2b'), '1A2B');
  });

  test('genera el nombre de corte sin caracteres inválidos', () {
    final result = FilenameBuilder.cutFolderName(
      DateTime(2026, 8, 20, 15, 30, 45),
      'https://example.test/doc/ab-1a2b',
    );

    expect(result, 'CORTE_20260820-153045_LINK-1A2B');
  });
}
