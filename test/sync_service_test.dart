import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:idc_rebuild/core/config/app_config.dart';
import 'package:idc_rebuild/core/models/idc_record.dart';
import 'package:idc_rebuild/core/sync/sync_service.dart';

void main() {
  test('envía un lote con request_id determinista', () async {
    String? body;
    final client = MockClient((request) async {
      body = request.body;
      return http.Response('{"ok":true}', 200);
    });
    final service = SyncService(client: client);
    const config = AppConfig(endpointUrl: 'https://example.test/exec', jornadaId: 'J-1');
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
}
