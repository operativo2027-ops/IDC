import 'package:flutter_test/flutter_test.dart';

import 'package:idc_rebuild/core/ocr/ocr_field_parser.dart';

void main() {
  test('extrae CURP y fecha válida del texto OCR', () {
    final result = OcrFieldParser.parse('CURP: GODE561231HDFRRL09\nNACIMIENTO 31/12/1956');

    expect(result.curp, 'GODE561231HDFRRL09');
    expect(result.birthDate, DateTime(1956, 12, 31));
  });

  test('ignora fechas imposibles', () {
    final result = OcrFieldParser.parse('NACIMIENTO 31/02/1956');

    expect(result.birthDate, isNull);
  });
}
