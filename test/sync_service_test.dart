import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:idc_rebuild/core/config/app_config.dart';
import 'package:idc_rebuild/core/models/idc_record.dart';
import 'package:idc_rebuild/core/sync/sync_service.dart';

void main() {
  test('la configuración apunta a la implementación y hoja actuales', () {
    expect(const AppConfig().endpointUrl, defaultIdcEndpointUrl);
    expect(
      AppConfig.fromJson({
        'endpoint_url':
            'https://script.google.com/macros/s/AKfycbyS17yVZEPpZ66pE4TfvCQKjmTwpfnEyeKijhywHeUiLMKw83A_mooyyIQ0k-uF-9Ii/exec',
        'jornada_id': 'J-1',
      }).endpointUrl,
      defaultIdcEndpointUrl,
    );
    expect(
      AppConfig.fromJson({
        'endpoint_url': 'https://script.google.com/macros/s/custom/exec',
      }).endpointUrl,
      'https://script.google.com/macros/s/custom/exec',
    );
  });

  test('envía un lote con request_id determinista', () async {
    String? body;
    final client = MockClient((request) async {
      body = request.body;
      final payload = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({
          'ok': true,
          'request_id': payload['request_id'],
          'inserted': 1,
        }),
        200,
      );
    });
    final service = SyncService(client: client);
    const config = AppConfig(
      endpointUrl:
          'https://script.google.com/macros/s/AKfycbExample1234567890abcdef/exec',
      jornadaId: 'J-1',
    );
    final record = IdcRecord(
      id: 'id-1',
      jornadaId: 'J-1',
      nombre: 'JUAN',
      paterno: 'PEREZ',
      materno: 'LOPEZ',
      fechaNacimiento: DateTime(1996, 9, 8),
      municipioInegi: '039',
      filenameStem: 'JUAN_PEREZ_LOPEZ_08091996-039',
      filename: 'JUAN_PEREZ_LOPEZ_08091996-039.json',
      dedupeKey: 'dedupe-1',
      createdAt: DateTime(2026, 1, 1),
    );

    final first = await service.send(config: config, records: [record]);
    final second = await service.send(config: config, records: [record]);
    final decoded = jsonDecode(body!) as Map<String, dynamic>;

    expect(first.requestId, second.requestId);
    expect(decoded['action'], 'upsert_records');
    expect((decoded['records'] as List).length, 1);
    service.close();
  });

  test('sigue la respuesta temporal de Apps Script después de POST 302',
      () async {
    final methods = <String>[];
    String? requestId;
    final client = MockClient((request) async {
      methods.add(request.method);
      if (request.method == 'POST') {
        final payload = jsonDecode(request.body) as Map<String, dynamic>;
        requestId = payload['request_id'] as String;
        return http.Response('', 302, headers: {
          'location':
              'https://script.googleusercontent.com/macros/echo?key=one-time',
        });
      }

      return http.Response(
        jsonEncode({
          'ok': true,
          'request_id': requestId,
          'inserted': 1,
        }),
        200,
      );
    });
    final service = SyncService(client: client);
    const config = AppConfig(
      endpointUrl:
          'https://script.google.com/macros/s/AKfycbExample1234567890abcdef/exec',
      jornadaId: 'J-1',
    );
    final record = IdcRecord(
      id: 'id-1',
      jornadaId: 'J-1',
      nombre: 'JUAN',
      paterno: 'PEREZ',
      materno: 'LOPEZ',
      fechaNacimiento: DateTime(1996, 9, 8),
      municipioInegi: '039',
      filenameStem: 'JUAN_PEREZ_LOPEZ_08091996-039',
      filename: 'JUAN_PEREZ_LOPEZ_08091996-039.json',
      dedupeKey: 'dedupe-1',
      createdAt: DateTime(2026, 1, 1),
    );

    final result = await service.send(config: config, records: [record]);

    expect(result.inserted, 1);
    expect(methods, ['POST', 'GET']);
    service.close();
  });

  test('request_id no depende del orden de los registros', () async {
    final requestIds = <String>[];
    final client = MockClient((request) async {
      final payload = jsonDecode(request.body) as Map<String, dynamic>;
      requestIds.add(payload['request_id'] as String);
      return http.Response(
        jsonEncode({
          'ok': true,
          'request_id': payload['request_id'],
          'inserted': 2,
        }),
        200,
      );
    });
    final service = SyncService(client: client);
    const config = AppConfig(jornadaId: 'J-1');
    final first = _record('id-1');
    final second = _record('id-2');

    await service.send(config: config, records: [first, second]);
    await service.send(config: config, records: [second, first]);

    expect(requestIds, hasLength(2));
    expect(requestIds[0], requestIds[1]);
    service.close();
  });

  test('rechaza IDs repetidos sin abrir una conexión', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      return http.Response('{}', 200);
    });
    final service = SyncService(client: client);
    final record = _record('id-1');

    await expectLater(
      service.send(
        config: const AppConfig(jornadaId: 'J-1'),
        records: [record, record],
      ),
      throwsStateError,
    );
    expect(calls, 0);
    service.close();
  });

  test('rechaza registros de otra jornada sin abrir una conexión', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      return http.Response('{}', 200);
    });
    final service = SyncService(client: client);

    await expectLater(
      service.send(
        config: const AppConfig(jornadaId: 'J-1'),
        records: [_record('id-1', jornadaId: 'J-2')],
      ),
      throwsStateError,
    );
    expect(calls, 0);
    service.close();
  });
}

IdcRecord _record(String id, {String jornadaId = 'J-1'}) => IdcRecord(
      id: id,
      jornadaId: jornadaId,
      nombre: 'JUAN',
      paterno: 'PEREZ',
      materno: 'LOPEZ',
      fechaNacimiento: DateTime(1996, 9, 8),
      municipioInegi: '039',
      filenameStem: id,
      filename: '$id.json',
      dedupeKey: 'dedupe-$id',
      createdAt: DateTime(2026, 1, 1),
    );
