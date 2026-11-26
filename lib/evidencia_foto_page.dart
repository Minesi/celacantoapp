// lib/evidencia_foto_page.dart
// Captura da foto de evidência (ex.: fita do contador de partículas) exigida antes de
// finalizar determinados ensaios em campo.
import 'dart:async';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Desktop (Windows/Linux/macOS) não tem câmera pelo plugin: a evidência é um arquivo de imagem escolhido.
bool get _capturaPorArquivo => !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

Future<String?> abrirCapturaFotoEvidencia(BuildContext context) async {
  if (_capturaPorArquivo) return escolherImagemEvidencia();
  return Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const EvidenciaFotoPage()));
}

/// Seleciona uma imagem do disco para usar como foto de evidência; `null` se cancelado.
Future<String?> escolherImagemEvidencia() async {
  final resultado = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'gif'],
  );
  return resultado?.files.single.path;
}

class EvidenciaFotoPage extends StatefulWidget {
  const EvidenciaFotoPage({super.key});

  @override
  State<EvidenciaFotoPage> createState() => _EvidenciaFotoPageState();
}

class _EvidenciaFotoPageState extends State<EvidenciaFotoPage> with WidgetsBindingObserver {
  CameraController? _cameraController;
  bool _erroNaCamera = false;
  bool _capturando = false;
  bool _cameraSuspensa = false;
  bool _inicializandoCamera = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _inicializarCamera();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _cameraSuspensa = true;
      final controller = _cameraController;
      _cameraController = null;
      unawaited(controller?.dispose() ?? Future<void>.value());
    } else if (state == AppLifecycleState.resumed && mounted) {
      _cameraSuspensa = false;
      unawaited(_inicializarCamera());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_cameraController?.dispose() ?? Future<void>.value());
    super.dispose();
  }

  Future<void> _inicializarCamera() async {
    if (_inicializandoCamera) return;
    _inicializandoCamera = true;
    try {
      final cameras = await availableCameras();
      if (!mounted || _cameraSuspensa) return;
      if (cameras.isEmpty) {
        setState(() => _erroNaCamera = true);
        return;
      }
      final controller = CameraController(cameras.first, ResolutionPreset.high, enableAudio: false);
      await controller.initialize();
      if (!mounted || _cameraSuspensa) {
        await controller.dispose();
        return;
      }
      _cameraController = controller;
      setState(() => _erroNaCamera = false);
    } catch (e) {
      debugPrint('Erro ao abrir a câmera para evidência: $e');
      if (mounted && !_cameraSuspensa) setState(() => _erroNaCamera = true);
    } finally {
      _inicializandoCamera = false;
    }
  }

  Future<void> _capturarFoto() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized || _capturando) return;
    setState(() => _capturando = true);
    try {
      final arquivo = await _cameraController!.takePicture();
      if (!mounted) return;
      Navigator.of(context).pop(arquivo.path);
    } catch (e) {
      debugPrint('Falha ao capturar foto de evidência: $e');
      setState(() => _capturando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: const Text('Foto da Evidência'), backgroundColor: Colors.black),
      body: _erroNaCamera
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Câmera indisponível neste dispositivo.', style: TextStyle(color: Colors.white)),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () async {
                      final caminho = await escolherImagemEvidencia();
                      if (caminho != null && context.mounted) Navigator.of(context).pop(caminho);
                    },
                    icon: const Icon(Icons.folder_open),
                    label: const Text('Escolher imagem do aparelho'),
                  ),
                ],
              ),
            )
          : (_cameraController == null || !_cameraController!.value.isInitialized)
              ? const Center(child: CircularProgressIndicator())
              : Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    CameraPreview(_cameraController!),
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: FloatingActionButton(
                        onPressed: _capturarFoto,
                        backgroundColor: Colors.white,
                        child: _capturando
                            ? const CircularProgressIndicator()
                            : const Icon(Icons.camera_alt, color: Colors.black),
                      ),
                    ),
                  ],
                ),
    );
  }
}
