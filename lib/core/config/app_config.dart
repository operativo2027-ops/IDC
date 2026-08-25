import 'dart:convert';
import 'dart:io';

import '../storage/storage_layout.dart';

const defaultIdcEndpointUrl =
    'https://script.google.com/macros/s/AKfycbyS17yVZEPpZ66pE4TfvCQKjmTwpfnEyeKijhywHeUiLMKw83A_mooyyIQ0k-uF-9Ii/exec';

class AppConfig {
  const AppConfig({
    this.endpointUrl = defaultIdcEndpointUrl,
    this.jornadaId = 'JORNADA_LOCAL',
    this.operador = '',
  });

  final String endpointUrl;
  final String jornadaId;
  final String operador;

  bool get isReady {
    final uri = Uri.tryParse(endpointUrl.trim());
    return jornadaId.trim().isNotEmpty &&
        uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  Map<String, String> toJson() => {
        'endpoint_url': endpointUrl,
        'jornada_id': jornadaId,
        'operador': operador,
      };

  factory AppConfig.fromJson(Map<String, dynamic> json) => AppConfig(
        endpointUrl: (json['endpoint_url'] as String?)?.trim().isNotEmpty == true
            ? (json['endpoint_url'] as String).trim()
            : defaultIdcEndpointUrl,
        jornadaId: json['jornada_id'] as String? ?? 'JORNADA_LOCAL',
        operador: json['operador'] as String? ?? '',
      );
}

class ConfigStore {
  ConfigStore(this.layout);

  final StorageLayout layout;

  Future<AppConfig> load() async {
    if (!await layout.configFile.exists()) return const AppConfig();
    final decoded = jsonDecode(await layout.configFile.readAsString());
    if (decoded is! Map<String, dynamic>) return const AppConfig();
    return AppConfig.fromJson(decoded);
  }

  Future<void> save(AppConfig config) async {
    final temporary = File('${layout.configFile.path}.tmp');
    await temporary.writeAsString(
      const JsonEncoder.withIndent('  ').convert(config.toJson()),
      flush: true,
    );
    await temporary.rename(layout.configFile.path);
  }
}
