import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/idc_record.dart';

class SyncResult {
  const SyncResult({required this.requestId, required this.message});

  final String requestId;
  final String message;
}

class SyncService {
  SyncService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<SyncResult> send({required AppConfig config, required List<IdcRecord> records}) async {
    if (!config.isReady) {
      throw StateError('Configura primero una URL válida de Apps Script y una jornada.');
    }
    if (records.isEmpty) throw StateError('No hay registros para enviar.');

    final requestId = _requestId(config.jornadaId, records);
    final response = await _client
        .post(
          Uri.parse(config.endpointUrl.trim()),
          headers: const {'content-type': 'application/json; charset=utf-8'},
          body: jsonEncode({
            'action': 'upsert_records',
            'request_id': requestId,
            'jornada_id': config.jornadaId,
            'operador': config.operador,
            'records': records.map((record) => record.toJson()).toList(),
          }),
        )
        .timeout(const Duration(seconds: 45));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('El servidor respondió HTTP ${response.statusCode}: ${response.body}');
    }
    return SyncResult(requestId: requestId, message: response.body.trim());
  }

  String _requestId(String jornadaId, List<IdcRecord> records) {
    final material = [jornadaId, ...records.map((record) => '${record.id}:${record.dedupeKey}')]
        .join('|');
    return sha256.convert(utf8.encode(material)).toString();
  }

  void close() => _client.close();
}
