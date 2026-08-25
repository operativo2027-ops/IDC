import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../../core/ocr/ocr_service.dart';

class CaptureDraft {
  const CaptureDraft({required this.imagePath, required this.ocrText});

  final String imagePath;
  final String ocrText;
}

class CameraCapturePage extends StatefulWidget {
  const CameraCapturePage({super.key});

  @override
  State<CameraCapturePage> createState() => _CameraCapturePageState();
}

class _CameraCapturePageState extends State<CameraCapturePage> {
  CameraController? _controller;
  OcrService? _ocr;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw StateError('Este dispositivo no tiene cámara disponible.');
      final camera = cameras.firstWhere(
        (item) => item.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        camera,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      _controller = controller;
      _ocr = OcrService();
      setState(() {});
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _capture() async {
    final controller = _controller;
    final ocr = _ocr;
    if (controller == null || ocr == null || !controller.value.isInitialized || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final picture = await controller.takePicture();
      var text = '';
      try {
        text = await ocr.recognizeFile(picture.path);
      } catch (error) {
        if (mounted) setState(() => _error = 'La foto se capturó, pero el OCR falló: $error');
      }
      if (mounted) {
        Navigator.of(context).pop(CaptureDraft(imagePath: picture.path, ocrText: text));
      }
    } catch (error) {
      if (mounted) setState(() => _error = 'No se pudo capturar la imagen: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _ocr?.close();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      appBar: AppBar(title: const Text('Capturar documento')),
      backgroundColor: Colors.black,
      body: controller == null || !controller.value.isInitialized
          ? _LoadingCamera(error: _error)
          : Stack(
              fit: StackFit.expand,
              children: [
                CameraPreview(controller),
                IgnorePointer(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 1.58,
                      child: Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.amber, width: 3),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Align(
                          alignment: Alignment.bottomCenter,
                          child: Padding(
                            padding: EdgeInsets.all(8),
                            child: Text(
                              'Alinea aquí la credencial',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (_error != null)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 110,
                    child: Material(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_error!, style: const TextStyle(color: Colors.white)),
                      ),
                    ),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 24,
                  child: Center(
                    child: FloatingActionButton.large(
                      onPressed: _busy ? null : _capture,
                      child: _busy
                          ? const CircularProgressIndicator()
                          : const Icon(Icons.camera_alt),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _LoadingCamera extends StatelessWidget {
  const _LoadingCamera({this.error});

  final String? error;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: error == null
              ? const CircularProgressIndicator(color: Colors.white)
              : Text(error!, style: const TextStyle(color: Colors.white)),
        ),
      );
}
