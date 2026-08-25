import 'dart:io';

import 'package:flutter/material.dart';

import 'core/config/app_config.dart';
import 'core/models/idc_record.dart';
import 'core/ocr/ocr_field_parser.dart';
import 'core/storage/file_store.dart';
import 'core/storage/local_database.dart';
import 'core/storage/storage_layout.dart';
import 'core/sync/sync_service.dart';
import 'features/capture/camera_capture_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final layout = await StorageLayout.initialize();
  final database = await LocalDatabase.open();
  runApp(IdcApp(FileStore(layout, database), ConfigStore(layout)));
}

class IdcApp extends StatelessWidget {
  const IdcApp(this.store, this.configStore, {super.key});

  final FileStore store;
  final ConfigStore configStore;

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'IDC Rebuild',
        theme: ThemeData(colorSchemeSeed: Colors.deepOrange, useMaterial3: true),
        home: CaptureStub(store, configStore),
      );
}

class CaptureStub extends StatefulWidget {
  const CaptureStub(this.store, this.configStore, {super.key});

  final FileStore store;
  final ConfigStore configStore;

  @override
  State<CaptureStub> createState() => _CaptureStubState();
}

class _CaptureStubState extends State<CaptureStub> {
  final _name = TextEditingController();
  final _paterno = TextEditingController();
  final _materno = TextEditingController();
  final _municipioInegi = TextEditingController(text: '039');
  final _curp = TextEditingController();
  final _claveElector = TextEditingController();
  final _telefono = TextEditingController();
  final _calle = TextEditingController();
  final _numeroDomicilio = TextEditingController();
  final _colonia = TextEditingController();
  final _cp = TextEditingController();
  final _seccion = TextEditingController();
  final _municipio = TextEditingController();
  final _referente = TextEditingController();
  DateTime _birthDate = DateTime(1996, 9, 8);
  String? _sourceImagePath;
  final _ocrText = TextEditingController();
  final _sync = SyncService();
  AppConfig _config = const AppConfig();
  String _message = 'Núcleo de almacenamiento listo.';
  late Future<List<FileSystemEntity>> _pendingFuture;
  late Future<List<Directory>> _cutsFuture;

  @override
  void initState() {
    super.initState();
    _reloadStorage();
    _loadConfig();
  }

  Future<void> _loadConfig() async {
    final config = await widget.configStore.load();
    if (mounted) setState(() => _config = config);
  }

  void _reloadStorage() {
    _pendingFuture = widget.store.listPending();
    _cutsFuture = widget.store.listSentCuts();
  }

  @override
  void dispose() {
    _name.dispose();
    _paterno.dispose();
    _materno.dispose();
    _municipioInegi.dispose();
    _curp.dispose();
    _claveElector.dispose();
    _telefono.dispose();
    _calle.dispose();
    _numeroDomicilio.dispose();
    _colonia.dispose();
    _cp.dispose();
    _seccion.dispose();
    _municipio.dispose();
    _referente.dispose();
    _ocrText.dispose();
    _sync.close();
    super.dispose();
  }

  Future<void> _savePending() async {
    try {
      final record = await widget.store.createPending(
        jornadaId: _config.jornadaId,
        nombre: _name.text,
        paterno: _paterno.text,
        materno: _materno.text,
        fechaNacimiento: _birthDate,
        municipioInegi: _municipioInegi.text,
        curp: _curp.text.isEmpty ? null : _curp.text,
        claveElector: _claveElector.text.isEmpty ? null : _claveElector.text,
        sourceImagePath: _sourceImagePath,
        numeroTelefonico: _telefono.text,
        calle: _calle.text,
        numeroDomicilio: _numeroDomicilio.text,
        colonia: _colonia.text,
        cp: _cp.text,
        seccion: _seccion.text,
        municipio: _municipio.text,
        referente: _referente.text,
      );
      setState(() {
        _message = 'Pendiente creado: ${record.filename}';
        _sourceImagePath = null;
        _ocrText.clear();
        _curp.clear();
        _claveElector.clear();
        _telefono.clear();
        _calle.clear();
        _numeroDomicilio.clear();
        _colonia.clear();
        _cp.clear();
        _seccion.clear();
        _municipio.clear();
        _referente.clear();
        _reloadStorage();
      });
    } catch (error) {
      setState(() => _message = error.toString());
    }
  }

  Future<void> _openSettings() async {
    final endpoint = TextEditingController(text: _config.endpointUrl);
    final jornada = TextEditingController(text: _config.jornadaId);
    final operador = TextEditingController(text: _config.operador);
    final result = await showDialog<AppConfig>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Configuración de envío'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: endpoint,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'URL de Apps Script / endpoint',
                  hintText: 'https://script.google.com/macros/s/.../exec',
                ),
              ),
              TextField(
                controller: jornada,
                decoration: const InputDecoration(labelText: 'Identificador de jornada'),
              ),
              TextField(
                controller: operador,
                decoration: const InputDecoration(labelText: 'Operador (opcional)'),
              ),
              const SizedBox(height: 12),
              const Text(
                'Una URL directa de Google Sheets no recibe POST. Usa la URL /exec de un Web App de Apps Script.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              AppConfig(
                endpointUrl: endpoint.text.trim(),
                jornadaId: jornada.text.trim(),
                operador: operador.text.trim(),
              ),
            ),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    endpoint.dispose();
    jornada.dispose();
    operador.dispose();
    if (!mounted || result == null) return;
    await widget.configStore.save(result);
    if (!mounted) return;
    setState(() {
      _config = result;
      _message = result.isReady
          ? 'Configuración guardada.'
          : 'Configuración guardada, pero falta una URL válida de envío.';
    });
  }

  Future<void> _sendOne(String path) async {
    try {
      final record = await widget.store.readPendingRecord(path);
      await _sendRecords([record]);
    } catch (error) {
      if (mounted) setState(() => _message = error.toString());
    }
  }

  Future<void> _sendAll() async {
    try {
      final records = await widget.store.readAllPendingRecords();
      await _sendRecords(records);
    } catch (error) {
      if (mounted) setState(() => _message = error.toString());
    }
  }

  Future<void> _sendRecords(List<IdcRecord> records) async {
    if (records.isEmpty) throw StateError('No hay registros pendientes.');
    if (!_config.isReady) {
      throw StateError('Configura primero el endpoint de envío desde Configuración.');
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar envío'),
        content: Text(
          'Se enviarán ${records.length} registro(s). Solo se moverán al corte si el servidor responde correctamente.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Enviar')),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _message = 'Enviando ${records.length} registro(s)...');
    final result = await _sync.send(config: _config, records: records);
    final cut = await widget.store.moveConfirmedBatch(
      records: records,
      destinationLink: _config.endpointUrl,
    );
    if (!mounted) return;
    setState(() {
      _message = 'Envío confirmado. Corte local: ${cut.uri.pathSegments.last}';
      _reloadStorage();
    });
    if (result.message.isNotEmpty) debugPrint('Respuesta del endpoint: ${result.message}');
  }

  Future<void> _openCamera() async {
    final draft = await Navigator.of(context).push<CaptureDraft>(
      MaterialPageRoute(builder: (_) => const CameraCapturePage()),
    );
    if (!mounted || draft == null) return;
    final parsed = OcrFieldParser.parse(draft.ocrText);
    setState(() {
      _sourceImagePath = draft.imagePath;
      _ocrText.text = draft.ocrText;
      if (parsed.curp != null) _curp.text = parsed.curp!;
      if (parsed.birthDate != null) _birthDate = parsed.birthDate!;
      _message = draft.ocrText.isEmpty
          ? 'Captura lista. Completa los campos manualmente.'
          : 'OCR completado. Verifica y corrige los campos antes de guardar.';
    });
  }

  Future<void> _pickBirthDate() async {
    final selected = await showDatePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      initialDate: _birthDate,
    );
    if (selected != null) setState(() => _birthDate = selected);
  }

  Future<void> _deleteItem(String path) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar eliminación'),
        content: Text('Se eliminará del dispositivo:\n$path'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Eliminar')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.store.deleteOperatorItem(path);
      setState(() {
        _message = 'Elemento eliminado localmente.';
        _reloadStorage();
      });
    } catch (error) {
      setState(() => _message = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('IDC Rebuild'),
          actions: [IconButton(onPressed: _openSettings, icon: const Icon(Icons.settings))],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Base de almacenamiento', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text('Captura guiada, OCR local y almacenamiento offline.'),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _openCamera,
              icon: const Icon(Icons.document_scanner),
              label: const Text('Capturar credencial y ejecutar OCR'),
            ),
            if (_sourceImagePath != null) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(File(_sourceImagePath!), height: 160, fit: BoxFit.cover),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _ocrText,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Texto detectado por OCR (editable)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nombre(s)')),
            TextField(controller: _paterno, decoration: const InputDecoration(labelText: 'Apellido paterno')),
            TextField(controller: _materno, decoration: const InputDecoration(labelText: 'Apellido materno')),
            TextField(
              controller: _curp,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'CURP (verificar)'),
            ),
            TextField(
              controller: _claveElector,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Clave de elector (opcional)'),
            ),
            TextField(
              controller: _telefono,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Numero Telefónico'),
            ),
            TextField(controller: _calle, decoration: const InputDecoration(labelText: 'calle')),
            TextField(controller: _numeroDomicilio, decoration: const InputDecoration(labelText: 'numero de domicilio')),
            TextField(controller: _colonia, decoration: const InputDecoration(labelText: 'Colonia')),
            TextField(controller: _cp, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'CP')),
            TextField(controller: _seccion, decoration: const InputDecoration(labelText: 'Sección')),
            TextField(controller: _municipio, decoration: const InputDecoration(labelText: 'Municipio')),
            TextField(controller: _referente, decoration: const InputDecoration(labelText: 'Referente')),
            TextField(
              controller: _municipioInegi,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Clave INEGI municipal (para nombre de archivo)'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Fecha de nacimiento'),
              subtitle: Text('${_birthDate.day.toString().padLeft(2, '0')}/'
                  '${_birthDate.month.toString().padLeft(2, '0')}/${_birthDate.year}'),
              trailing: IconButton(icon: const Icon(Icons.calendar_month), onPressed: _pickBirthDate),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _savePending,
              icon: const Icon(Icons.save),
              label: const Text('Guardar en 01_PENDIENTES'),
            ),
            const SizedBox(height: 16),
            Text(_message),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: Icon(_config.isReady ? Icons.cloud_done : Icons.cloud_off),
                title: Text(_config.isReady ? 'Envío configurado' : 'Envío sin configurar'),
                subtitle: Text(_config.jornadaId),
                trailing: TextButton(onPressed: _openSettings, child: const Text('Configurar')),
              ),
            ),
            const SizedBox(height: 24),
            const Text('Almacenamiento local', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            FutureBuilder<List<FileSystemEntity>>(
              future: _pendingFuture,
              builder: (context, snapshot) {
                final items = snapshot.data ?? const <FileSystemEntity>[];
                return _StorageSection(
                  title: '01_PENDIENTES (${items.length})',
                  items: items,
                  onDelete: _deleteItem,
                  onSend: _sendOne,
                  headerAction: items.isEmpty
                      ? null
                      : FilledButton.icon(
                          onPressed: _sendAll,
                          icon: const Icon(Icons.cloud_upload),
                          label: Text('Enviar lote (${items.length})'),
                        ),
                );
              },
            ),
            FutureBuilder<List<Directory>>(
              future: _cutsFuture,
              builder: (context, snapshot) {
                final items = snapshot.data ?? const <Directory>[];
                return _StorageSection(
                  title: '02_CORTES_ENVIADOS (${items.length})',
                  items: items.cast<FileSystemEntity>(),
                  onDelete: _deleteItem,
                );
              },
            ),
          ],
        ),
      );
}

class _StorageSection extends StatelessWidget {
  const _StorageSection({
    required this.title,
    required this.items,
    required this.onDelete,
    this.onSend,
    this.headerAction,
  });

  final String title;
  final List<FileSystemEntity> items;
  final Future<void> Function(String path) onDelete;
  final Future<void> Function(String path)? onSend;
  final Widget? headerAction;

  @override
  Widget build(BuildContext context) => Card(
        child: ExpansionTile(
          title: Text(title),
          subtitle: headerAction,
          children: items.isEmpty
              ? [const ListTile(title: Text('Sin elementos'))]
              : items
                  .map(
                    (item) => ListTile(
                      dense: true,
                      title: Text(item.uri.pathSegments.last),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (onSend != null)
                            IconButton(
                              tooltip: 'Enviar individual',
                              icon: const Icon(Icons.cloud_upload_outlined),
                              onPressed: () => onSend!(item.path),
                            ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => onDelete(item.path),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
        ),
      );
}
