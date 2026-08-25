import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../models/idc_record.dart';
import '../naming/dedupe_key.dart';
import '../naming/filename_builder.dart';
import 'local_database.dart';
import 'storage_layout.dart';

class FileStore {
  FileStore(this.layout, this.database);

  final StorageLayout layout;
  final LocalDatabase database;
  final Uuid _uuid = Uuid();

  Future<List<FileSystemEntity>> listPending() async =>
      (await layout.pending.list(followLinks: false).toList())
          .where((entity) => entity is File && entity.path.toLowerCase().endsWith('.json'))
          .toList();

  Future<IdcRecord> readPendingRecord(String path) async {
    final file = File(path);
    if (!await file.exists() || !file.path.toLowerCase().endsWith('.json')) {
      throw StateError('No existe un registro pendiente válido.');
    }
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map<String, dynamic>) throw const FormatException('Registro JSON inválido.');
    return IdcRecord.fromJson(decoded);
  }

  Future<List<IdcRecord>> readAllPendingRecords() async {
    final files = await listPending();
    final records = <IdcRecord>[];
    for (final file in files) {
      records.add(await readPendingRecord(file.path));
    }
    return records;
  }

  Future<List<Directory>> listSentCuts() async =>
      (await layout.sent
              .list(followLinks: false)
              .where((entity) => entity is Directory)
              .toList())
          .whereType<Directory>()
          .toList();

  Future<IdcRecord> createPending({
    required String jornadaId,
    required String nombre,
    required String paterno,
    required String materno,
    required DateTime fechaNacimiento,
    required String municipioInegi,
    String? curp,
    String? claveElector,
    String? sourceImagePath,
    String? numeroTelefonico,
    String? calle,
    String? numeroDomicilio,
    String? colonia,
    String? cp,
    String? seccion,
    String? municipio,
    String? referente,
  }) async {
    final stem = FilenameBuilder.buildStem(
      nombres: nombre,
      paterno: paterno,
      materno: materno,
      fechaNacimiento: fechaNacimiento,
      municipioInegi: municipioInegi,
    );
    final dedupe = DedupeKey.fromIdentity(
      jornadaId: jornadaId,
      nombres: nombre,
      paterno: paterno,
      materno: materno,
      fechaNacimiento: fechaNacimiento,
      municipioInegi: municipioInegi,
      curp: curp,
      claveElector: claveElector,
    );

    if (await database.isDuplicate(jornadaId, dedupe)) {
      throw StateError('Registro duplicado dentro de esta jornada.');
    }

    final file = await _uniquePendingFile(stem);
    final fileName = file.uri.pathSegments.last;
    String? sourceImageFilename;
    File? copiedImage;
    if (sourceImagePath != null) {
      final source = File(sourceImagePath);
      if (await source.exists()) {
        sourceImageFilename = '${file.uri.pathSegments.last.replaceFirst('.json', '')}.jpg';
        copiedImage = await source.copy('${layout.pending.path}/$sourceImageFilename');
      }
    }

    final record = IdcRecord(
      id: _uuid.v4(),
      jornadaId: jornadaId,
      nombre: nombre,
      paterno: paterno,
      materno: materno,
      fechaNacimiento: fechaNacimiento,
      municipioInegi: municipioInegi,
      filenameStem: stem,
      filename: fileName,
      dedupeKey: dedupe,
      createdAt: DateTime.now(),
      curp: curp,
      claveElector: claveElector,
      sourceImageFilename: sourceImageFilename,
      numeroTelefonico: numeroTelefonico,
      calle: calle,
      numeroDomicilio: numeroDomicilio,
      colonia: colonia,
      cp: cp,
      seccion: seccion,
      municipio: municipio,
      referente: referente,
    );
    await _writeJson(file, record.toJson());
    try {
      await database.registerPending(record, file.path);
    } catch (_) {
      await file.delete();
      if (copiedImage != null && await copiedImage.exists()) await copiedImage.delete();
      rethrow;
    }
    return record;
  }

  Future<Directory> moveConfirmedBatch({
    required List<IdcRecord> records,
    required String destinationLink,
    DateTime? sentAt,
  }) async {
    if (records.isEmpty) throw StateError('El lote está vacío.');
    final timestamp = sentAt ?? DateTime.now();
    final cut = layout.sentCut(
      FilenameBuilder.cutFolderName(timestamp, destinationLink),
    );
    await cut.create(recursive: true);

    final moved = <Map<String, Object?>>[];
    for (final record in records) {
      final source = File('${layout.pending.path}/${record.filename}');
      if (!await source.exists()) {
        throw StateError('No existe el registro pendiente: ${record.filename}');
      }
      final destination = File('${cut.path}/${record.filename}');
      await source.rename(destination.path);
      if (record.sourceImageFilename != null) {
        final image = File('${layout.pending.path}/${record.sourceImageFilename}');
        if (await image.exists()) await image.rename('${cut.path}/${record.sourceImageFilename}');
      }
      await database.markSent(record.id, destination.path);
      moved.add({
        'id': record.id,
        'filename': record.filename,
        'source_image_filename': record.sourceImageFilename,
      });
    }

    await _writeJson(File('${cut.path}/manifest.json'), {
      'cut_folder': cut.path,
      'sent_at': timestamp.toIso8601String(),
      'destination_link_suffix': FilenameBuilder.linkSuffix(destinationLink),
      'records': moved,
    });
    return cut;
  }

  Future<void> deleteLocalFile(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }

  /// Borra un archivo o subcarpeta operativa solicitada por el operador.
  /// Conserva la huella de deduplicación en SQLite.
  Future<void> deleteOperatorItem(String path) async {
    final entity = FileSystemEntity.typeSync(path);
    if (entity == FileSystemEntityType.notFound) {
      throw StateError('No existe el elemento: $path');
    }
    if (!_isOperationalChild(path)) {
      throw StateError('Sólo se pueden borrar elementos dentro de las carpetas operativas.');
    }

    if (entity == FileSystemEntityType.file) {
      await _markJsonDeleted(File(path));
      return;
    }

    final directory = Directory(path);
    await for (final item in directory.list(recursive: true, followLinks: false)) {
      if (item is File && item.path.toLowerCase().endsWith('.json') &&
          item.uri.pathSegments.last != 'manifest.json') {
        await _markJsonDeleted(item);
      }
    }
    await directory.delete(recursive: true);
  }

  Future<File> _uniquePendingFile(String stem) async {
    var candidate = File('${layout.pending.path}/$stem.json');
    var suffix = 2;
    while (await candidate.exists()) {
      candidate = File('${layout.pending.path}/${stem}__$suffix.json');
      suffix++;
    }
    return candidate;
  }

  bool _isOperationalChild(String path) {
    final candidate = File(path).absolute.path;
    final pending = layout.pending.absolute.path;
    final sent = layout.sent.absolute.path;
    return candidate.startsWith('$pending${Platform.pathSeparator}') ||
        candidate.startsWith('$sent${Platform.pathSeparator}');
  }

  Future<void> _markJsonDeleted(File file) async {
    if (file.uri.pathSegments.last == 'manifest.json') {
      await file.delete();
      return;
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map && decoded['id'] is String) {
        await database.markDeletedLocally(decoded['id'] as String);
        final imageName = decoded['source_image_filename'];
        if (imageName is String && imageName.isNotEmpty) {
          final image = File('${file.parent.path}/$imageName');
          if (await image.exists()) await image.delete();
        }
      }
    } finally {
      if (await file.exists()) await file.delete();
    }
  }

  Future<void> _writeJson(File file, Map<String, Object?> data) async {
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(
      const JsonEncoder.withIndent('  ').convert(data),
      flush: true,
    );
    await temp.rename(file.path);
  }
}
