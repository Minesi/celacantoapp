// lib/captura_ocr_page.dart
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart'; // Motor real do OCR

class ResultadoCapturaOcr {
  final List<String> valores;
  final List<bool> digitadosManualmente;

  /// Foto tirada em cada leitura (null quando o valor foi digitado sem foto). Fica como prova do valor.
  final List<String?> caminhosFotos;

  const ResultadoCapturaOcr({
    required this.valores,
    required this.digitadosManualmente,
    this.caminhosFotos = const [],
  });
}

class CapturaOcrPage extends StatefulWidget {
  final String nomeFerramenta;

  /// Leituras que ainda cabem no ensaio (pontos definidos na elaboração a partir do campo tocado).
  final int maxLeituras;

  const CapturaOcrPage({
    super.key,
    required this.nomeFerramenta,
    this.maxLeituras = 10,
  });

  @override
  State<CapturaOcrPage> createState() => _CapturaOcrPageState();
}

class _CapturaOcrPageState extends State<CapturaOcrPage> with WidgetsBindingObserver {
  // Teto de leituras aceitas nesta captura: os pontos restantes do ensaio.
  int get maxLeiturasPorFerramenta => widget.maxLeituras < 1 ? 1 : widget.maxLeituras;

  CameraController? _cameraController;
  bool _cameraSuspensa = false;
  bool _inicializandoCamera = false;
  bool _mostrarDigitacaoManual = false;
  bool _erroNaCamera = false;
  bool _processandoOcr = false; // Estado visual de carregamento analítico
  final TextEditingController _ocrManualController = TextEditingController();

  // Instancia o Reconhecedor de Texto do Google ML Kit
  final TextRecognizer _textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);

  // --- CONTROLE DE ESTADO DO FLUXO DE MEDIÇÕES (todas para widget.nomeFerramenta) ---
  int _tentativaLeituraAtual = 1;
  final List<String> _leiturasDaFerramenta = [];
  final List<bool> _leiturasDigitadas = [];
  final List<String?> _fotosDasLeituras = [];
  bool _valorAtualDigitado = false;
  String? _fotoAtual;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _inicializarCameraDoDispositivo();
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
      unawaited(_inicializarCameraDoDispositivo());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_cameraController?.dispose() ?? Future<void>.value());
    _ocrManualController.dispose();
    // Em plataformas sem suporte ao ML Kit (ex: Windows/Linux desktop), close()
    // retorna um Future que rejeita com MissingPluginException; sem tratar essa
    // rejeição, ela vaza como erro não capturado mesmo dentro de um try/catch
    // síncrono. Nunca deve derrubar o dispose da página.
    _textRecognizer.close().catchError((Object e) {
      debugPrint('Falha ao fechar o TextRecognizer (plataforma sem suporte ao ML Kit?): $e');
    });
    super.dispose();
  }

  Future<void> _inicializarCameraDoDispositivo() async {
    if (_inicializandoCamera) return;
    _inicializandoCamera = true;
    try {
      final listaDeCameras = await availableCameras();
      if (!mounted || _cameraSuspensa) return;
      if (listaDeCameras.isEmpty) {
        setState(() => _erroNaCamera = true);
        return;
      }

      // Usa a câmera traseira: a frontal espelha a imagem, e num display de 7 segmentos o 2
      // espelhado vira 5 (e vice-versa).
      final cameraTraseira = listaDeCameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => listaDeCameras.first,
      );
      final controller = CameraController(
        cameraTraseira,
        ResolutionPreset.high, // Alta definição para o OCR ler números pequenos perfeitamente
        enableAudio: false,
      );

      await controller.initialize();
      if (!mounted || _cameraSuspensa) {
        await controller.dispose();
        return;
      }
      _cameraController = controller;
      setState(() => _erroNaCamera = false);
    } catch (e) {
      debugPrint('Erro ao abrir hardware da câmera: $e');
      if (mounted && !_cameraSuspensa) setState(() => _erroNaCamera = true);
    } finally {
      _inicializandoCamera = false;
    }
  }

  // --- REGRA ESSENCIAL: PROCESSAMENTO DO TEXTO EXTRAÍDO PELO MOTOR REAL ---
  Future<void> _baterFotoEProcessarOcr() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized || _processandoOcr) {
      return;
    }

    setState(() {
      _processandoOcr = true;
    });

    try {
      // 1. Tira o snapshot físico usando a câmera do celular
      final XFile arquivoFotoBruta = await _cameraController!.takePicture();
      
      // 2. Transforma o arquivo gerado em uma estrutura que o ML Kit compreende
      final InputImage imagemParaProcessar = InputImage.fromFilePath(arquivoFotoBruta.path);
      
      // 3. Executa a extração matemática do texto na imagem
      final RecognizedText resultadoMapeamentoTexto = await _textRecognizer.processImage(imagemParaProcessar);
      
      String textoBrutoLimpo = resultadoMapeamentoTexto.text;
      debugPrint('TEXTO BRUTO DETECTADO PELO OCR: $textoBrutoLimpo');

      // 4. Filtro Inteligente: Isola números e decimais para facilitar para o técnico
      // Busca padrões numéricos como: "24.5", "1,20", "0.03"
      final RegExp expressaoFiltroNumerico = RegExp(r'\d+[\.,]\d+|\d+');
      final Iterable<Match> correspondencias = expressaoFiltroNumerico.allMatches(textoBrutoLimpo);

      String valorFinalFiltrado = '';
      if (correspondencias.isNotEmpty) {
        // Pega o primeiro número claro localizado no display da ferramenta
        valorFinalFiltrado = correspondencias.first.group(0)!.replaceAll(',', '.');
      } else {
        // Se o display contiver ruído, traz apenas as primeiras linhas limpas sem quebras
        valorFinalFiltrado = textoBrutoLimpo.split('\n').first.trim();
      }

      if (valorFinalFiltrado.isEmpty) {
        valorFinalFiltrado = "0.0";
      }

      setState(() {
        _processandoOcr = false;
      });

      // 5. Envia o resultado filtrado para a validação em caixa de diálogo do técnico
      _processarValorCapturado(valorFinalFiltrado, digitado: false, caminhoFoto: arquivoFotoBruta.path);

    } catch (e) {
      debugPrint('Falha no motor OCR: $e');
      if (!mounted) return;
      setState(() {
        _processandoOcr = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Falha ao processar imagem. Digite manualmente ou tente novamente.')),
      );
    }
  }

  void _processarValorCapturado(String valorLido, {required bool digitado, String? caminhoFoto}) {
    _valorAtualDigitado = digitado;
    _fotoAtual = caminhoFoto;
    _ocrManualController.clear();
    // O técnico confere o valor com a foto ao lado e pode corrigir (ex.: OCR trocando 2 por 5).
    final valorConferido = TextEditingController(text: valorLido);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          icon: const Icon(Icons.analytics_outlined, color: AppCores.azul, size: 40),
          title: Text('Confirmar Medição - $_tentativaLeituraAtualª Coleta'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Ferramenta Atual:\n${widget.nomeFerramenta}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 16),
              if (caminhoFoto != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(File(caminhoFoto), height: 140, fit: BoxFit.contain),
                ),
                const SizedBox(height: 12),
              ],
              Text(
                caminhoFoto != null
                    ? 'Confira com a foto. Corrija se algum número saiu trocado:'
                    : 'O sistema interpretou o seguinte valor no display:',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: valorConferido,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, letterSpacing: 1.2, fontFamily: 'Courier'),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.grey[200],
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: AppCores.azul),
                  ),
                ),
              ),
            ],
          ),
          actionsAlignment: MainAxisAlignment.spaceBetween,
          actions: [
            TextButton.icon(
              onPressed: () {
                Navigator.pop(context); // Fecha diálogo e permite tirar outra foto
              },
              icon: const Icon(Icons.refresh, color: Colors.red),
              label: const Text('Refazer', style: TextStyle(color: Colors.red)),
            ),
            ElevatedButton.icon(
              onPressed: () {
                final valorFinal = valorConferido.text.trim().replaceAll(',', '.');
                if (valorFinal.isEmpty) return;
                // Valor corrigido à mão deixa de ser "lido pelo OCR" no histórico.
                if (valorFinal != valorLido) _valorAtualDigitado = true;
                Navigator.pop(context);
                _registrarEAvancarFluxo(valorFinal);
              },
              icon: const Icon(Icons.check, color: Colors.white),
              label: const Text('Confirmar', style: TextStyle(color: Colors.white)),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green[700]),
            ),
          ],
        );
      },
    );
  }

  void _registrarEAvancarFluxo(String valorDefinitivo) {
    _leiturasDaFerramenta.add(valorDefinitivo);
    _leiturasDigitadas.add(_valorAtualDigitado);
    _fotosDasLeituras.add(_fotoAtual);

    if (_leiturasDaFerramenta.length >= maxLeiturasPorFerramenta) {
      // Teto atingido: encerra automaticamente, sem perguntar por mais uma captura
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Limite de $maxLeiturasPorFerramenta leituras atingido para ${widget.nomeFerramenta}.'),
          backgroundColor: Colors.orange,
        ),
      );
      Navigator.pop(context, _resultadoAtual());
      return;
    }

    // Pergunta se haverá mais uma captura para a mesma ferramenta ou se essa foi a última
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.add_chart_rounded, color: Colors.orange, size: 40),
        title: const Text('Nova Medição?'),
        content: Text(
          'Deseja realizar a leitura ${_leiturasDaFerramenta.length + 1} para a ferramenta ${widget.nomeFerramenta}, ou essa foi a última?',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context); // fecha o diálogo
              Navigator.pop(context, _resultadoAtual()); // retorna a lista final desta ferramenta
            },
            child: const Text('Foi a Última'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              setState(() {
                _tentativaLeituraAtual = _leiturasDaFerramenta.length + 1;
                _mostrarDigitacaoManual = false;
              });
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange[800]),
            child: const Text('Sim, Nova Captura', style: TextStyle(color: Colors.white)),
          )
        ],
      ),
    );
  }

  ResultadoCapturaOcr _resultadoAtual() => ResultadoCapturaOcr(
        valores: List<String>.of(_leiturasDaFerramenta),
        digitadosManualmente: List<bool>.of(_leiturasDigitadas),
        caminhosFotos: List<String?>.of(_fotosDasLeituras),
      );

  @override
  Widget build(BuildContext context) {
    // Sem câmera disponível (ex: desktop ou permissão negada): cai direto para a
    // mesma entrada manual usada como alternativa em campo, ao invés de um beco sem saída.
    if (_erroNaCamera) {
      return Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('OCR: ${widget.nomeFerramenta}'),
              Text(
                'Leitura $_tentativaLeituraAtual de $maxLeiturasPorFerramenta',
                style: const TextStyle(color: Colors.orange, fontSize: 11),
              ),
            ],
          ),
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.camera_alt_outlined, size: 48, color: Colors.grey),
                const SizedBox(height: 12),
                const Text(
                  'Câmera indisponível nesta plataforma/dispositivo. Utilize a digitação manual abaixo.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _ocrManualController,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Valor para Leitura $_tentativaLeituraAtual',
                    border: const OutlineInputBorder(),
                    hintText: 'Ex: 24.5 ou 1.15',
                    prefixIcon: const Icon(Icons.speed),
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () {
                    if (_ocrManualController.text.trim().isNotEmpty) {
                      final valorDigitado = _ocrManualController.text.trim();
                      _processarValorCapturado(valorDigitado, digitado: true);
                    }
                  },
                  icon: const Icon(Icons.check, color: Colors.white),
                  label: const Text('Confirmar Medição', style: TextStyle(color: Colors.white)),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.orange[800]),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.grey[900],
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('OCR: ${widget.nomeFerramenta}'),
            Text(
              'Leitura $_tentativaLeituraAtual de $maxLeiturasPorFerramenta',
              style: const TextStyle(color: Colors.amber, fontSize: 11),
            ),
          ],
        ),
      ),
      body: Stack(
        children: [
          // Tela cheia com o preview real da Câmera
          Positioned.fill(
            child: CameraPreview(_cameraController!),
          ),

          // Alvo guia visual centralizado para o técnico alinhar o display numérico
          Positioned.fill(
            child: Align(
              alignment: Alignment.center,
              child: Container(
                width: MediaQuery.of(context).size.width * 0.85,
                height: 140,
                decoration: BoxDecoration(
                  border: Border.all(color: _processandoOcr ? Colors.amber : Colors.green, width: 3),
                  borderRadius: BorderRadius.circular(12),
                  color: Colors.black.withValues(alpha: 0.15), // <-- Alterado de backgroundColor para color
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    color: _processandoOcr ? Colors.amber : Colors.green,
                    child: Text(
                      _processandoOcr ? 'PROCESSANDO REALTIME...' : 'ALINHE O DISPLAY AQUI',
                      style: const TextStyle(color: Colors.black, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Botões Flutuantes Inferiores
          Positioned(
            bottom: 20,
            left: 20,
            right: 20,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    // Alternador para Digitação Manual em caso de reflexo/falha de luz
                    FloatingActionButton(
                      heroTag: 'btn_manual',
                      backgroundColor: Colors.orange[800],
                      onPressed: () => setState(() => _mostrarDigitacaoManual = !_mostrarDigitacaoManual),
                      child: Icon(_mostrarDigitacaoManual ? Icons.camera : Icons.keyboard, color: Colors.white),
                    ),
                    
                    // Botão Central de Disparo de Foto + Processamento Analítico
                    GestureDetector(
                      onTap: _processandoOcr ? null : _baterFotoEProcessarOcr,
                      child: CircleAvatar(
                        radius: 38,
                        backgroundColor: _processandoOcr ? Colors.grey : Colors.white,
                        child: CircleAvatar(
                          radius: 32,
                          backgroundColor: _processandoOcr ? Colors.grey[700] : AppCores.azulEscuro,
                          child: _processandoOcr 
                              ? const CircularProgressIndicator(color: Colors.white)
                              : const Icon(Icons.document_scanner, color: Colors.white, size: 30),
                        ),
                      ),
                    ),
                    
                    // Cancelador de Circuito
                    FloatingActionButton(
                      heroTag: 'btn_cancelar',
                      backgroundColor: Colors.red[900],
                      onPressed: () => Navigator.pop(context),
                      child: const Icon(Icons.close, color: Colors.white),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Drawer de Inserção Teclada Manual (Caso precise burlar falhas em campo)
          if (_mostrarDigitacaoManual)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16)),
                ),
                child: SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Inserção Manual de Segurança',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.black),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _ocrManualController,
                        autofocus: true,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: 'Valor para Leitura $_tentativaLeituraAtual',
                          border: const OutlineInputBorder(),
                          hintText: 'Ex: 24.5 ou 1.15',
                          prefixIcon: const Icon(Icons.speed),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          ElevatedButton.icon(
                            onPressed: () {
                              if (_ocrManualController.text.trim().isNotEmpty) {
                                String valorDigitado = _ocrManualController.text.trim();
                                _processarValorCapturado(valorDigitado, digitado: true);
                              }
                            },
                            icon: const Icon(Icons.check, color: Colors.white),
                            label: const Text('Confirmar Medição', style: TextStyle(color: Colors.white)),
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange[800]),
                          ),
                        ],
                      )
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}