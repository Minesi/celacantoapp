import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'calculos_pesagem.dart';
import 'captura_ocr_page.dart';
import 'criterios_contagem.dart';
import 'ensaio_evidencia_policy.dart';
import 'ensaio_model.dart';
import 'execucao_database.dart';
import 'execucao_projeto_service.dart';
import 'evidencia_foto_page.dart';
import 'history_entry_model.dart';
import 'instrumento_model.dart';
import 'integridade_pesagem_form.dart';
import 'limite_observacoes.dart';
import 'regras_pesagem.dart';
import 'resultado_ensaio_model.dart';
import 'sala_model.dart';
import 'storage_upload_client.dart';
import 'supervisor_override_dialog.dart';
import 'validacao_ensaio_service.dart';

typedef CapturadorFotoEvidencia = Future<String?> Function(BuildContext context);

typedef CapturadorOcr = Future<ResultadoCapturaOcr?> Function(BuildContext context, String nomeFerramenta);

typedef EnviadorEvidencia =
    Future<String> Function({
      required String caminhoArquivo,
      required String caminhoStorage,
    });

// Verificações da visualização impressas nos modelos da Pesagem (cabine) e do Fluxo Laminar (fluxo).
List<String> _verificacoesVisualizacaoDo(String local) => [
      '1 - O sentido do fluxo de ar é para o interior $local',
      '2 - Não houve escape de ar do interior $local',
    ];

/// Fluxo Laminar horizontal: uma única verificação, como no modelo do cliente.
const List<String> _verificacoesVisualizacaoHorizontal = [
  'Dinâmica do fluxo de ar: o ar flui no sentido laminar, sem turbulências',
];

class ResultadoExecucaoEnsaio {
  final bool completo;
  final LiberacaoSupervisor? liberacao;
  final DateTime dataFim;

  const ResultadoExecucaoEnsaio({required this.completo, required this.dataFim, this.liberacao});
}

class ExecucaoEnsaioPage extends StatefulWidget {
  final String projetoId;
  final String execucaoId;
  final String tecnicoEmail;
  final DateTime dataInicio;
  final SalaModel sala;
  final EnsaioModel ensaio;
  final String dominio;
  final List<String> rotulos;
  final List<String?> filtroIds;
  final ExecucaoDatabase dbHelper;
  final ExecucaoProjetoService projetoService;
  final Map<String, List<InstrumentoModel>> ferramentasJaEscaneadas;
  final String tipoProjeto;
  final CapturadorFotoEvidencia? capturadorFoto;
  final CapturadorOcr? capturadorOcr;
  final List<String> dimensoesPorPonto;
  final EnviadorEvidencia? enviarEvidencia;

  const ExecucaoEnsaioPage({
    super.key,
    required this.projetoId,
    required this.execucaoId,
    required this.tecnicoEmail,
    required this.dataInicio,
    required this.sala,
    required this.ensaio,
    required this.dominio,
    required this.rotulos,
    required this.filtroIds,
    required this.dbHelper,
    required this.projetoService,
    required this.ferramentasJaEscaneadas,
    required this.tipoProjeto,
    this.capturadorFoto,
    this.capturadorOcr,
    this.dimensoesPorPonto = const [],
    this.enviarEvidencia,
  });

  @override
  State<ExecucaoEnsaioPage> createState() => _ExecucaoEnsaioPageState();
}

class _ExecucaoEnsaioPageState extends State<ExecucaoEnsaioPage> {
  late Map<String, List<InstrumentoModel>> _instrumentosPorTipo;
  late Map<String, List<TextEditingController>> _contagemPrincipaisPorEstado;
  late Map<String, List<TextEditingController>> _contagemSecundariosPorEstado;
  late List<TextEditingController> _controllersPrincipais;
  late List<TextEditingController> _controllersSecundarios;
  late TextEditingController _observacoesController;
  late TextEditingController _frequenciaController;
  late TextEditingController _concentracaoController;
  late TextEditingController _vazaoCriterioController;
  bool? _conforme;
  // Estados escolhidos na elaboração (Contagem e Ruído); demais ensaios usam um único estado.
  late final List<String> _estadosContagem = EstadosMedicao.daSala(widget.sala, widget.ensaio.tipo);
  late String _estadoContagem = _estadosContagem.first;
  String? _fotoEvidenciaUrl;
  bool _salvando = false;
  bool _enviandoFoto = false;
  final Map<String, String> _origemLeituras = {};
  Map<String, dynamic> _integridade = {};
  late final List<bool?> _verificacoesVisualizacao = List<bool?>.filled(_rotulosVerificacoes.length, null);
  final TextEditingController _tempoDissipacaoController = TextEditingController();
  final TextEditingController _tempoRecuperacaoController = TextEditingController();
  late List<TextEditingController> _controllersDistancias;

  bool get _ehContagemParticulas => widget.ensaio.tipo == TipoEnsaio.contagemParticulas;
  bool get _ehTemperaturaUmidade => widget.ensaio.tipo == TipoEnsaio.temperaturaUmidade;
  bool get _ehInducao => widget.ensaio.tipo == TipoEnsaio.inducaoContaminacao;
  bool get _ehRecuperacao => widget.ensaio.tipo == TipoEnsaio.recuperacaoParticulas;

  /// Ensaios com dois valores por ponto (gravados em valor05um e valor5um).
  bool get _temValorSecundario => _ehContagemParticulas || _ehTemperaturaUmidade || _ehInducao;

  String _rotuloPrincipal(int i) => _ehContagemParticulas
      ? '${_rotuloDoIndice(i)} — 0,5µm'
      : _ehTemperaturaUmidade
          ? '${_rotuloDoIndice(i)} — Temperatura (°C)'
          : _rotuloDoIndice(i);

  String get _rotuloSecundario => _ehContagemParticulas
      ? '5µm'
      : _ehTemperaturaUmidade
          ? 'Umidade (%UR)'
          : 'Concentração no lado sujo (μg/l)';
  bool get _ehRuido => widget.ensaio.tipo == TipoEnsaio.nivelRuido;
  bool get _ehDuploEstado => EstadosMedicao.aplicavel(widget.ensaio.tipo);
  bool get _exigeFotoEvidencia => ensaioExigeFotoEvidencia(widget.ensaio.tipo);
  bool get _ehRecuperacaoOuEnergia =>
      widget.ensaio.tipo == TipoEnsaio.recuperacaoParticulas || widget.ensaio.tipo == TipoEnsaio.quedaEnergia;
  bool get _permiteValorNegativo => widget.ensaio.tipo == TipoEnsaio.pressao;
  bool get _resultadoTextual => widget.ensaio.tipo == TipoEnsaio.visualizacaoFluxo;
  bool get _ehPesagem => widget.tipoProjeto == EnsaioModel.tipoPesagem;
  // Pesagem e Fluxo Laminar usam os mesmos campos próprios de visualização (verificações e tempo
  // de dissipação) e de paralelismo (L e X por ponto), que preenchem as tabelas dos dois modelos.
  bool get _temCamposDeCabine => widget.tipoProjeto != EnsaioModel.tipoHvac;

  /// Onde o ar deve entrar, como impresso no modelo de cada equipamento.
  String get _localDaVisualizacao => switch (widget.tipoProjeto) {
        EnsaioModel.tipoFluxoLaminar => 'do fluxo',
        EnsaioModel.tipoCapelaExaustao => 'da capela',
        _ => 'da cabine',
      };
  bool get _ehVisualizacaoPesagem => _temCamposDeCabine && widget.ensaio.tipo == TipoEnsaio.visualizacaoFluxo;
  bool get _ehFluxoHorizontal =>
      widget.tipoProjeto == EnsaioModel.tipoFluxoLaminar &&
      widget.sala.configEnsaios['equipamento']?['tipoFluxo']?.toString() == 'horizontal';
  List<String> get _rotulosVerificacoes =>
      _ehFluxoHorizontal ? _verificacoesVisualizacaoHorizontal : _verificacoesVisualizacaoDo(_localDaVisualizacao);
  // Velocidade com critério de média/DPR da elaboração (a Capela usa as aberturas do visor).
  bool get _ehVelocidadeComCriterio =>
      widget.ensaio.tipo == TipoEnsaio.velocidadeFluxo &&
      widget.tipoProjeto != EnsaioModel.tipoHvac &&
      widget.tipoProjeto != EnsaioModel.tipoCapelaExaustao;
  CriterioVelocidade get _criterioVelocidade =>
      CriterioVelocidade.daConfiguracao(widget.sala.configEnsaios[TipoEnsaio.velocidadeFluxo.name]);
  bool get _ehParalelismoPesagem => _temCamposDeCabine && widget.ensaio.tipo == TipoEnsaio.paralelismoFluxo;
  bool get _ehPesagemComCamposProprios => _ehVisualizacaoPesagem || _ehParalelismoPesagem;
  bool get _usaLeituraPorCamera =>
      widget.ensaio.tipo != TipoEnsaio.paralelismoFluxo && !_resultadoTextual;

  @override
  void initState() {
    super.initState();
    _instrumentosPorTipo = {
      for (final entry in widget.ferramentasJaEscaneadas.entries) entry.key: List<InstrumentoModel>.from(entry.value),
    };
    _contagemPrincipaisPorEstado = _ehDuploEstado
        ? {
            for (final estado in _estadosContagem)
              estado: List.generate(widget.rotulos.length, (_) => TextEditingController()),
          }
        : {};
    _contagemSecundariosPorEstado = _ehDuploEstado
        ? {
            for (final estado in _estadosContagem)
              estado: List.generate(widget.rotulos.length, (_) => TextEditingController()),
          }
        : {};
    _controllersPrincipais = _ehDuploEstado
        ? _contagemPrincipaisPorEstado[_estadoContagem]!
        : List.generate(widget.rotulos.length, (_) => TextEditingController());
    _controllersSecundarios = _ehDuploEstado
        ? _contagemSecundariosPorEstado[_estadoContagem]!
        : _ehParalelismoPesagem || _temValorSecundario
            ? List.generate(widget.rotulos.length, (_) => TextEditingController())
            : [];
    _controllersDistancias = _ehParalelismoPesagem
        ? List.generate(widget.rotulos.length, (_) => TextEditingController())
        : [];
    _observacoesController = TextEditingController();
    _frequenciaController = TextEditingController();
    _concentracaoController = TextEditingController();
    _vazaoCriterioController = TextEditingController();
    _carregarPontosExistentes();
    _carregarResultadoExistente();
  }

  Future<void> _carregarPontosExistentes() async {
    final pontos = await widget.dbHelper.getPontosLeituraPorSalaEEnsaio(widget.sala.id, widget.ensaio.tipo.name);
    if (!mounted || pontos.isEmpty) return;
    setState(() {
      for (final ponto in pontos) {
        final indice = (int.tryParse(ponto['numeroPonto']?.toString() ?? '') ?? 0) - 1;
        if (indice < 0 || indice >= _controllersPrincipais.length) continue;
        final estado = _ehDuploEstado ? _normalizarEstado(ponto['estado']) : _estadoContagem;
        final principais = _ehDuploEstado ? _contagemPrincipaisPorEstado[estado]! : _controllersPrincipais;
        final secundarios = _ehDuploEstado ? _contagemSecundariosPorEstado[estado]! : _controllersSecundarios;
        if (indice >= principais.length) continue;
        principais[indice].text = ponto['valor05um']?.toString() ?? '';
        if (_temValorSecundario && indice < secundarios.length) {
          secundarios[indice].text = ponto['valor5um']?.toString() ?? '';
        }
        final foto = ponto['fotoEvidenciaUrl']?.toString() ?? '';
        if (foto.isNotEmpty) _fotoEvidenciaUrl = foto;
      }
    });
  }

  Future<void> _carregarResultadoExistente() async {
    final resultado = await widget.dbHelper.getResultadoEnsaio(widget.sala.id, widget.ensaio.tipo.name);
    if (!mounted || resultado == null) return;
    final dados = resultado['dados'] is Map ? Map<String, dynamic>.from(resultado['dados']) : const <String, dynamic>{};
    setState(() {
      if (resultado['conforme'] is bool) _conforme = resultado['conforme'] as bool;
      _observacoesController.text = resultado['observacoes']?.toString() ?? '';
      _frequenciaController.text = dados['frequencia']?.toString() ?? '';
      _concentracaoController.text = dados['concentracao']?.toString() ?? '';
      _vazaoCriterioController.text = dados['vazaoCriterio']?.toString() ?? '';
      _tempoDissipacaoController.text = dados['tempoDissipacao']?.toString() ?? '';
    _tempoRecuperacaoController.text = dados['tempoRecuperacao']?.toString() ?? '';
      if (dados['integridade'] is Map) _integridade = Map<String, dynamic>.from(dados['integridade'] as Map);
      if (dados['verificacoesVisualizacao'] is List) {
        final verificacoes = dados['verificacoesVisualizacao'] as List;
        for (var i = 0; i < verificacoes.length && i < _verificacoesVisualizacao.length; i++) {
          _verificacoesVisualizacao[i] = verificacoes[i] as bool?;
        }
      }
      if (_ehParalelismoPesagem && dados['paralelismo'] is List) {
        final pontos = dados['paralelismo'] as List;
        for (var i = 0; i < pontos.length && i < _controllersDistancias.length; i++) {
          final ponto = Map<String, dynamic>.from(pontos[i] as Map);
          _controllersDistancias[i].text = ponto['distanciaL']?.toString() ?? '';
          _controllersSecundarios[i].text = ponto['distanciaX']?.toString() ?? '';
        }
      }
      if (_ehDuploEstado) {
        _estadoContagem = _normalizarEstado(dados['estado']);
        _controllersPrincipais = _contagemPrincipaisPorEstado[_estadoContagem]!;
        _controllersSecundarios = _contagemSecundariosPorEstado[_estadoContagem]!;
      }
    });
  }

  @override
  void dispose() {
    if (_ehDuploEstado) {
      for (final controllers in _contagemPrincipaisPorEstado.values) {
        for (final controller in controllers) {
          controller.dispose();
        }
      }
      for (final controllers in _contagemSecundariosPorEstado.values) {
        for (final controller in controllers) {
          controller.dispose();
        }
      }
    } else {
      for (final controller in _controllersPrincipais) {
        controller.dispose();
      }
      for (final controller in [..._controllersDistancias, ..._controllersSecundarios]) {
        controller.dispose();
      }
    }
    _tempoDissipacaoController.dispose();
    _tempoRecuperacaoController.dispose();
    _observacoesController.dispose();
    _frequenciaController.dispose();
    _concentracaoController.dispose();
    _vazaoCriterioController.dispose();
    super.dispose();
  }

  String _rotuloDoIndice(int index) => widget.rotulos[index];

  String _normalizarEstado(dynamic estado) =>
      _estadosContagem.contains(estado?.toString()) ? estado.toString() : _estadosContagem.first;

  void _selecionarEstadoContagem(String? estado) {
    if (!_ehDuploEstado || estado == null || !_estadosContagem.contains(estado)) return;
    setState(() {
      _estadoContagem = estado;
      _controllersPrincipais = _contagemPrincipaisPorEstado[estado]!;
      _controllersSecundarios = _contagemSecundariosPorEstado[estado]!;
    });
  }

  Future<void> _anexarFotoEvidencia() async {
    final capturador = widget.capturadorFoto ?? abrirCapturaFotoEvidencia;
    final path = await capturador(context);
    if (path == null) return;

    var urlFinal = 'local://$path';
    setState(() => _enviandoFoto = true);
    try {
      final caminhoNormalizado = path.toLowerCase();
      final extensao = caminhoNormalizado.endsWith('.png')
          ? '.png'
          : caminhoNormalizado.endsWith('.webp')
              ? '.webp'
              : caminhoNormalizado.endsWith('.gif')
                  ? '.gif'
                  : '.jpg';
      final caminhoStorage =
          'evidencias/${widget.projetoId}/${widget.sala.id}/${widget.ensaio.tipo.name}/'
          '${DateTime.now().millisecondsSinceEpoch}$extensao';
      final enviar = widget.enviarEvidencia ?? enviarImagemStorage;
      urlFinal = await enviar(
        caminhoArquivo: path,
        caminhoStorage: caminhoStorage,
      );
    } catch (e) {
      debugPrint('Evidência salva apenas localmente (offline?): $e');
    }

    if (!mounted) return;
    setState(() {
      _fotoEvidenciaUrl = urlFinal;
      _enviandoFoto = false;
    });
  }

  String _chaveLeitura(String estado, bool secundario, int indice) =>
      '${_ehDuploEstado ? estado : 'unico'}|${secundario ? 'secundario' : 'principal'}|$indice';

  Widget _botaoCamera(int indice, {bool secundario = false}) => IconButton(
        tooltip: 'Ler com a câmera',
        icon: const Icon(Icons.document_scanner_outlined),
        onPressed: _salvando || _enviandoFoto ? null : () => _lerComCamera(indice, secundario: secundario),
      );

  Future<void> _lerComCamera(int indiceInicial, {bool secundario = false}) async {
    final nomeFerramenta = widget.ensaio.ferramentasNecessarias.isEmpty
        ? widget.ensaio.nome
        : widget.ensaio.ferramentasNecessarias.first;
    final capturador = widget.capturadorOcr ?? _abrirCapturaOcr;
    final resultado = await capturador(context, nomeFerramenta);
    if (resultado == null || !mounted) return;
    final controllers = secundario ? _controllersSecundarios : _controllersPrincipais;
    setState(() {
      for (var k = 0; k < resultado.valores.length; k++) {
        final indice = indiceInicial + k;
        if (indice >= controllers.length) break;
        controllers[indice].text = resultado.valores[k];
        _origemLeituras[_chaveLeitura(_estadoContagem, secundario, indice)] =
            resultado.digitadosManualmente[k] ? 'manual' : 'ocr';
      }
    });
  }

  Future<ResultadoCapturaOcr?> _abrirCapturaOcr(BuildContext contexto, String nomeFerramenta) =>
      Navigator.push<ResultadoCapturaOcr>(
        contexto,
        MaterialPageRoute(builder: (_) => CapturaOcrPage(nomeFerramenta: nomeFerramenta)),
      );

  void _atualizarResultadoVisualizacao() {
    if (_verificacoesVisualizacao.contains(null)) {
      _controllersPrincipais.first.text = '';
      return;
    }
    _controllersPrincipais.first.text = [
      for (var i = 0; i < _verificacoesVisualizacao.length; i++)
        '${i + 1}: ${_verificacoesVisualizacao[i]! ? 'Conforme' : 'Não conforme'}',
    ].join('; ');
  }

  void _recalcularAngulosParalelismo() {
    setState(() {
      for (var i = 0; i < _controllersPrincipais.length; i++) {
        final distanciaL = RegrasPesagem.numero(_controllersDistancias[i].text);
        final distanciaX = RegrasPesagem.numero(_controllersSecundarios[i].text);
        final angulo = distanciaL == null || distanciaX == null
            ? null
            : CalculosPesagem.anguloParalelismoGraus(distanciaL: distanciaL, distanciaX: distanciaX);
        _controllersPrincipais[i].text = angulo == null ? '' : angulo.toStringAsFixed(2);
      }
    });
  }

  bool? _parcialIntegridade(String chave) => (_integridade['parcial'] as Map?)?[chave] as bool?;

  Map<String, dynamic> _configuracaoPorEstado(String estado) {
    final base = widget.sala.configEnsaios[widget.ensaio.tipo.name] ?? const <String, dynamic>{};
    if (_ehRuido) return _ehPesagem ? {...RegrasPesagem.limiteRuidoPesagem, ...base} : base;
    if (_ehContagemParticulas) {
      final semLimiteGeral = Map<String, dynamic>.of(base)..remove('criterioMax')..remove('criterioMax5um');
      return {...semLimiteGeral, ...ClassificacaoContagem.criteriosDoEstado(widget.sala, estado)};
    }
    return base;
  }

  List<Widget> _camposPesagemEspeciais() =>
      _ehVisualizacaoPesagem ? _camposVisualizacaoPesagem() : _camposParalelismoPesagem();

  List<Widget> _camposVisualizacaoPesagem() => [
        for (var i = 0; i < _verificacoesVisualizacao.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: DropdownButtonFormField<bool?>(
              initialValue: _verificacoesVisualizacao[i],
              decoration: InputDecoration(
                labelText: _rotulosVerificacoes[i],
              ),
              items: const [
                DropdownMenuItem<bool?>(value: null, child: Text('Selecione')),
                DropdownMenuItem<bool?>(value: true, child: Text('Conforme')),
                DropdownMenuItem<bool?>(value: false, child: Text('Não conforme')),
              ],
              onChanged: (valor) => setState(() {
                _verificacoesVisualizacao[i] = valor;
                _atualizarResultadoVisualizacao();
              }),
            ),
          ),
        if (!_ehFluxoHorizontal)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextField(
              controller: _tempoDissipacaoController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Tempo de dissipação (segundos)'),
            ),
          ),
      ];

  List<Widget> _camposParalelismoPesagem() => [
        for (var i = 0; i < _controllersPrincipais.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controllersDistancias[i],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => _recalcularAngulosParalelismo(),
                    decoration: InputDecoration(labelText: 'L (mm) — ${_rotuloDoIndice(i)}'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _controllersSecundarios[i],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => _recalcularAngulosParalelismo(),
                    decoration: InputDecoration(labelText: 'X (mm) — ${_rotuloDoIndice(i)}'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _controllersPrincipais[i].text.isEmpty
                        ? 'Ângulo: -'
                        : 'Ângulo: ${_controllersPrincipais[i].text} °',
                  ),
                ),
              ],
            ),
          ),
      ];

  bool get _todosCamposPreenchidos {
    final listasPrincipais = _ehDuploEstado ? _contagemPrincipaisPorEstado.values : [_controllersPrincipais];
    final listasSecundarias = _ehDuploEstado ? _contagemSecundariosPorEstado.values : [_controllersSecundarios];
    final principaisOk = listasPrincipais.every((lista) => lista.every((controller) => controller.text.trim().isNotEmpty));
    final secundariosOk = !_temValorSecundario ||
        listasSecundarias.every((lista) => lista.every((controller) => controller.text.trim().isNotEmpty));
    final fotoOk = !_exigeFotoEvidencia || (_fotoEvidenciaUrl != null && _fotoEvidenciaUrl!.isNotEmpty);
    final ferramentasOk =
        widget.ensaio.ferramentasNecessarias.every((tipo) => (_instrumentosPorTipo[tipo]?.isNotEmpty ?? false));
    final validacao = _validarTodosPontos();
    return principaisOk && secundariosOk && fotoOk && ferramentasOk && validacao.valido &&
        (validacao.conforme != null || _conforme != null);
  }

  ResultadoValidacaoEnsaio _validarPontos() {
    final resultado = _validarPontosPadrao();
    if (_ehRecuperacao) {
      final tempo = RegrasPesagem.numero(_tempoRecuperacaoController.text);
      return ResultadoValidacaoEnsaio(
        erros: [
          ...resultado.erros,
          if (tempo == null) 'Informe o tempo para restabelecer a condição (min).',
        ],
        conforme: tempo == null ? resultado.conforme : resultado.conforme != false && tempo <= 15,
      );
    }
    if (!_ehPesagem) {
      // Fluxo Laminar: visualização e paralelismo usam os mesmos campos (e regras) da Pesagem.
      if (_ehVisualizacaoPesagem) {
        return ResultadoValidacaoEnsaio(
          erros: resultado.erros,
          conforme: RegrasPesagem.visualizacaoConforme(_verificacoesVisualizacao),
        );
      }
      if (_ehParalelismoPesagem) {
        return ResultadoValidacaoEnsaio(
          erros: resultado.erros,
          conforme: RegrasPesagem.paralelismoConforme(_numerosDosControllers(_controllersPrincipais)),
        );
      }
      if (_ehVelocidadeComCriterio) {
        return ResultadoValidacaoEnsaio(
          erros: resultado.erros,
          conforme: RegrasPesagem.velocidadeConformePorFiltro(_gruposDeVelocidade(), criterio: _criterioVelocidade),
        );
      }
      return resultado;
    }
    final conforme = switch (widget.ensaio.tipo) {
      TipoEnsaio.velocidadeFluxo =>
        RegrasPesagem.velocidadeConformePorFiltro(_gruposDeVelocidade(), criterio: _criterioVelocidade),
      TipoEnsaio.visualizacaoFluxo => RegrasPesagem.visualizacaoConforme(_verificacoesVisualizacao),
      TipoEnsaio.integridadeFiltros => RegrasPesagem.integridadeFinal(
          concentracoesPct: _numerosDosControllers(_controllersPrincipais),
          resultadoParcial: [for (final chave in rotulosParcialIntegridade.keys) _parcialIntegridade(chave)],
          novoEnsaioConforme: _integridade['novoEnsaioConforme'] as bool?,
        ),
      TipoEnsaio.paralelismoFluxo => RegrasPesagem.paralelismoConforme(_numerosDosControllers(_controllersPrincipais)),
      _ => resultado.conforme,
    };
    return ResultadoValidacaoEnsaio(erros: resultado.erros, conforme: conforme);
  }

  ResultadoValidacaoEnsaio _validarPontosPadrao() {
    return const ValidacaoEnsaioService().validarPontos(
      tipo: widget.ensaio.tipo,
      valoresPrincipais: _controllersPrincipais.map((controller) => controller.text),
      valoresSecundarios: _controllersSecundarios.map((controller) => controller.text),
      configuracao: widget.sala.configEnsaios[widget.ensaio.tipo.name] ?? const <String, dynamic>{},
    );
  }

  ResultadoValidacaoEnsaio _validarTodosPontos() {
    if (!_ehDuploEstado) return _validarPontos();
    final erros = <String>[];
    var conforme = true;
    var temCriterio = false;
    for (final estado in _estadosContagem) {
      final resultado = const ValidacaoEnsaioService().validarPontos(
        tipo: widget.ensaio.tipo,
        valoresPrincipais: _contagemPrincipaisPorEstado[estado]!.map((controller) => controller.text),
        valoresSecundarios: _contagemSecundariosPorEstado[estado]!.map((controller) => controller.text),
        configuracao: _configuracaoPorEstado(estado),
      );
      erros.addAll(resultado.erros.map((erro) => '$estado: $erro'));
      if (resultado.conforme != null) temCriterio = true;
      if (resultado.conforme == false) conforme = false;
    }
    return ResultadoValidacaoEnsaio(erros: erros, conforme: temCriterio ? conforme : null);
  }

  Map<String, dynamic> _dadosResultadoCalculado() {
    final dados = <String, dynamic>{
      'criterio': _ehVelocidadeComCriterio
          ? _criterioVelocidade.descricao
          : widget.sala.configEnsaios[widget.ensaio.tipo.name]?['criterio'] ?? '',
      'frequencia': _frequenciaController.text.trim(),
      'concentracao': _concentracaoController.text.trim(),
      'vazaoCriterio': _vazaoCriterioController.text.trim(),
      'estado': _estadoContagem,
      if (_ehDuploEstado) 'estados': _estadosContagem,
    };
    final valores = _controllersPrincipais
        .map((controller) => double.tryParse(controller.text.trim().replaceAll(',', '.')))
        .whereType<double>()
        .toList();
    if (widget.ensaio.tipo == TipoEnsaio.velocidadeFluxo && valores.isNotEmpty) {
      final media = valores.reduce((a, b) => a + b) / valores.length;
      final somaQuadrados = valores.fold<double>(0, (soma, valor) {
        final diferenca = valor - media;
        return soma + diferenca * diferenca;
      });
      final desvioPadrao = valores.length > 1 ? math.sqrt(somaQuadrados / (valores.length - 1)) : 0;
      dados['media'] = media;
      dados['desvioPadrao'] = desvioPadrao;
      dados['desvioPadraoRelativo'] = media == 0 ? null : desvioPadrao / media * 100;
    }
    if (_ehPesagem && widget.ensaio.tipo == TipoEnsaio.velocidadeFluxo) {
      dados['vazaoPorFiltro'] = _vazaoPorFiltroPesagem();
    }
    if (_ehPesagem && widget.ensaio.tipo == TipoEnsaio.integridadeFiltros) {
      dados['integridade'] = _integridade;
    }
    if (_ehRecuperacao) dados['tempoRecuperacao'] = _tempoRecuperacaoController.text.trim();
    if (_ehVisualizacaoPesagem) {
      dados['verificacoesVisualizacao'] = List<bool?>.of(_verificacoesVisualizacao);
      dados['tempoDissipacao'] = _tempoDissipacaoController.text.trim();
    }
    if (_ehParalelismoPesagem) {
      dados['paralelismo'] = [
        for (var i = 0; i < _controllersPrincipais.length; i++)
          {
            'numeroPonto': i + 1,
            'distanciaL': _controllersDistancias[i].text.trim(),
            'distanciaX': _controllersSecundarios[i].text.trim(),
          },
      ];
    }
    return dados;
  }

  List<double?> _numerosDosControllers(List<TextEditingController> controllers) =>
      [for (final controller in controllers) RegrasPesagem.numero(controller.text)];

  /// Pontos de velocidade agrupados por unidade de filtro (pontos/filtro da elaboração).
  /// Sem filtros cadastrados, todos os pontos formam um único grupo.
  List<List<double?>> _gruposDeVelocidade() {
    final valores = _numerosDosControllers(_controllersPrincipais);
    final porFiltro =
        int.tryParse(widget.sala.configEnsaios[TipoEnsaio.velocidadeFluxo.name]?['pontos']?.toString() ?? '') ?? 0;
    if (porFiltro < 1 || widget.filtroIds.every((id) => id == null)) return [valores];
    return [
      for (var i = 0; i < valores.length; i += porFiltro)
        valores.sublist(i, math.min(i + porFiltro, valores.length)),
    ];
  }

  List<Map<String, dynamic>> _vazaoPorFiltroPesagem() {
    final velocidadesPorFiltro = <String, List<double>>{};
    final dimensoesPorFiltro = <String, String>{};
    for (var i = 0; i < _controllersPrincipais.length; i++) {
      final velocidade = RegrasPesagem.numero(_controllersPrincipais[i].text);
      if (velocidade == null) continue;
      // Sem filtros cadastrados (fora do HVAC) todos os pontos pertencem ao único filtro do ensaio.
      final chave = (i < widget.filtroIds.length ? widget.filtroIds[i] : null) ?? 'filtro-unico';
      velocidadesPorFiltro.putIfAbsent(chave, () => []).add(velocidade);
      dimensoesPorFiltro[chave] = i < widget.dimensoesPorPonto.length ? widget.dimensoesPorPonto[i] : '';
    }
    final medicoes = [
      for (final entrada in velocidadesPorFiltro.entries)
        MedicaoVelocidadeFiltro(dimensoes: dimensoesPorFiltro[entrada.key] ?? '', velocidades: entrada.value),
    ];
    return [for (final vazao in RegrasPesagem.vazaoPorFiltro(medicoes)) vazao.paraMapa()];
  }

  String _filtroIndice(int indice) {
    if (indice >= widget.filtroIds.length) return '';
    final filtroId = widget.filtroIds[indice];
    if (filtroId == null || filtroId.isEmpty) return '';
    return (widget.filtroIds.sublist(0, indice + 1).where((id) => id == filtroId).length).toString();
  }

  Future<void> _persistirPontos() async {
    await widget.dbHelper.deletePontosLeituraPorSalaEEnsaio(widget.sala.id, widget.ensaio.tipo.name);
    final estados = _ehDuploEstado ? _estadosContagem : [_estadoContagem];
    for (final estado in estados) {
      final principais = _ehDuploEstado ? _contagemPrincipaisPorEstado[estado]! : _controllersPrincipais;
      final secundarios = _ehDuploEstado ? _contagemSecundariosPorEstado[estado]! : _controllersSecundarios;
      for (var i = 0; i < principais.length; i++) {
        final sufixoEstado = _ehDuploEstado ? '-$estado' : '';
        await widget.dbHelper.insertPontoLeitura({
          'id': 'PONTO-${widget.sala.id}-${widget.ensaio.tipo.name}-$i$sufixoEstado',
          'projetoId': widget.projetoId,
          'salaId': widget.sala.id,
          'ensaioTipo': widget.ensaio.tipo.name,
          'numeroPonto': i + 1,
          'filtroId': i < widget.filtroIds.length ? (widget.filtroIds[i] ?? '') : '',
          'filtroIndice': _filtroIndice(i),
          'estado': estado,
          'valor05um': principais[i].text.trim(),
          'valor5um': _temValorSecundario ? secundarios[i].text.trim() : '',
          'fotoEvidenciaUrl': _fotoEvidenciaUrl ?? '',
          'dataHoraCaptura': DateTime.now().toIso8601String(),
        });
      }
    }
    final leituras = <Map<String, dynamic>>[];
    for (final estado in estados) {
      final principais = _ehDuploEstado ? _contagemPrincipaisPorEstado[estado]! : _controllersPrincipais;
      final secundarios = _ehDuploEstado ? _contagemSecundariosPorEstado[estado]! : _controllersSecundarios;
      for (var i = 0; i < principais.length; i++) {
        if (principais[i].text.trim().isEmpty) continue;
        leituras.add({
          'estado': estado,
          'numeroPonto': i + 1,
          'valor05um': principais[i].text.trim(),
          'origem05um': _origemLeituras[_chaveLeitura(estado, false, i)] ?? 'nao_informada',
          if (_temValorSecundario) 'valor5um': secundarios[i].text.trim(),
          if (_temValorSecundario) 'origem5um': _origemLeituras[_chaveLeitura(estado, true, i)] ?? 'nao_informada',
        });
      }
    }
    await widget.projetoService.salvarResultadoEnsaio(
      ResultadoEnsaioModel(
        id: 'RESULTADO-${widget.sala.id}-${widget.ensaio.tipo.name}',
        projetoId: widget.projetoId,
        salaId: widget.sala.id,
        ensaioTipo: widget.ensaio.tipo.name,
        conforme: _conforme,
        observacoes: _observacoesController.text.trim(),
        tecnicoEmail: widget.tecnicoEmail,
        dataHora: DateTime.now(),
        dados: _dadosResultadoCalculado(),
      ),
    );
    await widget.projetoService.atualizarFerramentasEscaneadas(widget.projetoId, _instrumentosPorTipo);
    await widget.projetoService.adicionarHistorico(
      widget.projetoId,
      HistoryEntry(
        usuario: widget.tecnicoEmail,
        dataHora: DateTime.now(),
        campo: 'leituras_ensaio',
        valorAntigo: '',
        valorNovo: widget.ensaio.tipo.name,
        detalhes: {
          'salaId': widget.sala.id,
          'salaNome': widget.sala.nome,
          'ensaioTipo': widget.ensaio.tipo.name,
          'tipoProjeto': widget.tipoProjeto,
          'leituras': leituras,
        },
      ),
    );
    await widget.projetoService.sincronizarPontosLeitura(widget.projetoId);
  }

  Future<void> _concluirEnsaio() async {
    if (_salvando) return;
    final validacao = _validarTodosPontos();
    if (!validacao.valido) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(validacao.erros.first), backgroundColor: Colors.amber),
      );
      return;
    }
    if (validacao.conforme != null) _conforme = validacao.conforme;
    if (!_todosCamposPreenchidos) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Preencha todos os campos, escaneie as ferramentas, selecione a conformidade e anexe a foto exigida.'),
          backgroundColor: Colors.amber,
        ),
      );
      return;
    }

    setState(() => _salvando = true);
    await _persistirPontos();

    if (!mounted) return;
    Navigator.of(context).pop(ResultadoExecucaoEnsaio(completo: true, dataFim: DateTime.now()));
  }

  Future<void> _encerrarIncompleto() async {
    final liberacao = await solicitarLiberacaoSupervisor(
      context: context,
      titulo: 'Teste Incompleto',
      mensagem: 'Nem todos os pontos de "${widget.ensaio.nome}" em "${widget.sala.nome}" foram preenchidos.\n\n'
          'Informe o código do autenticador do Supervisor para encerrar mesmo assim:',
      projetoId: widget.projetoId,
      salaId: widget.sala.id,
      ensaioTipo: widget.ensaio.tipo.name,
      ferramentaTipo: widget.ensaio.ferramentasNecessarias.join(', '),
      ferramentaTag: widget.ensaio.ferramentasNecessarias
          .expand((tipo) => widget.ferramentasJaEscaneadas[tipo] ?? const <InstrumentoModel>[])
          .map((instrumento) => instrumento.tag)
          .join(', '),
      justificativa: 'Encerramento incompleto do ensaio ${widget.ensaio.tipo.name} na sala ${widget.sala.nome}.',
    );
    if (liberacao == null) return;

    setState(() => _salvando = true);
    await _persistirPontos();

    if (!mounted) return;
    Navigator.of(context).pop(
      ResultadoExecucaoEnsaio(completo: false, dataFim: DateTime.now(), liberacao: liberacao),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.sala.nome} — ${widget.ensaio.nome}'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_ehRecuperacao) ...[
              TextField(
                controller: _tempoRecuperacaoController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Tempo para restabelecer a condição (min)'),
              ),
              const SizedBox(height: 12),
            ],
            if (_ehRecuperacaoOuEnergia)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.amber[50], borderRadius: BorderRadius.circular(8)),
                child: const Text('⏱ O tempo de recuperação não pode ultrapassar 15 minutos.',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            const SizedBox(height: 16),
            const Text('Ferramentas Necessárias', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ...widget.ensaio.ferramentasNecessarias.map((tipo) {
              final instrumentos = _instrumentosPorTipo[tipo] ?? const [];
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(tipo, style: const TextStyle(fontWeight: FontWeight.w600))),
                        Icon(
                          instrumentos.isEmpty ? Icons.error_outline : Icons.verified_outlined,
                          color: instrumentos.isEmpty ? Colors.red : Colors.green,
                        ),
                      ],
                    ),
                    if (instrumentos.isEmpty)
                      const Text('Nenhum instrumento vinculado ainda.', style: TextStyle(color: Colors.grey))
                    else
                      Wrap(spacing: 8, children: instrumentos.map((instrumento) => Chip(label: Text(instrumento.tag))).toList()),
                  ],
                ),
              );
            }),
            const SizedBox(height: 20),
            DropdownButtonFormField<bool?>(
              initialValue: _conforme,
              decoration: const InputDecoration(labelText: 'Conformidade'),
              items: const [
                DropdownMenuItem<bool?>(value: null, child: Text('Selecione')),
                DropdownMenuItem<bool?>(value: true, child: Text('Conforme')),
                DropdownMenuItem<bool?>(value: false, child: Text('Não conforme')),
              ],
              onChanged: (valor) => setState(() => _conforme = valor),
            ),
            const SizedBox(height: 12),
            if (widget.ensaio.tipo == TipoEnsaio.velocidadeFluxo || (_ehPesagem && widget.ensaio.tipo == TipoEnsaio.avaliacaoFiltragem))
              TextField(
                controller: _frequenciaController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Frequência (Hz)'),
              ),
            if (widget.ensaio.tipo == TipoEnsaio.contagemParticulas)
              TextField(
                controller: _concentracaoController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Concentração'),
              ),
            if (_ehDuploEstado && _estadosContagem.length > 1) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _estadoContagem,
                decoration: const InputDecoration(labelText: 'Estado da medição'),
                items: [
                  for (final estado in _estadosContagem)
                    DropdownMenuItem(value: estado, child: Text(EstadosMedicao.rotulo(estado))),
                ],
                onChanged: _selecionarEstadoContagem,
              ),
            ] else if (_ehDuploEstado)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Estado da medição: ${EstadosMedicao.rotulo(_estadoContagem)}'),
              ),
            if (widget.ensaio.tipo == TipoEnsaio.vazaoInsuflacao || widget.ensaio.tipo == TipoEnsaio.perdaCargaFiltros)
              TextField(
                controller: _vazaoCriterioController,
                decoration: const InputDecoration(labelText: 'Vazão / critério'),
              ),
            if (_ehVelocidadeComCriterio)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Critério configurado: ${_criterioVelocidade.descricao}'),
              )
            else if ((widget.sala.configEnsaios[widget.ensaio.tipo.name]?['criterio']?.toString() ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Critério configurado: ${widget.sala.configEnsaios[widget.ensaio.tipo.name]?['criterio']}'),
              ),
            const SizedBox(height: 12),
            if (_ehPesagem && widget.ensaio.tipo == TipoEnsaio.integridadeFiltros) ...[
              const SizedBox(height: 12),
              IntegridadePesagemForm(
                valor: _integridade,
                onChanged: (valor) => setState(() => _integridade = valor),
              ),
            ],
            TextField(
              controller: _observacoesController,
              minLines: 2,
              maxLines: LimiteObservacoes.linhas,
              inputFormatters: LimiteObservacoes.formatadores,
              decoration: const InputDecoration(
                labelText: 'Observações',
                helperText: 'Máximo de ${LimiteObservacoes.linhas} linhas no relatório.',
              ),
            ),
            const SizedBox(height: 20),
            Text(
                _ehContagemParticulas
                    ? 'Leituras (0,5 µm / 5 µm)'
                    : _ehTemperaturaUmidade
                        ? 'Leituras (temperatura / umidade)'
                        : 'Resultados',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            if (_ehPesagemComCamposProprios) ..._camposPesagemEspeciais() else
            ...List.generate(_controllersPrincipais.length, (i) {
              if (_temValorSecundario) {
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controllersPrincipais[i],
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => _origemLeituras[_chaveLeitura(_estadoContagem, false, i)] = 'manual',
                          decoration: InputDecoration(
                            labelText: _rotuloPrincipal(i),
                            suffixIcon: _botaoCamera(i),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _controllersSecundarios[i],
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => _origemLeituras[_chaveLeitura(_estadoContagem, true, i)] = 'manual',
                          decoration: InputDecoration(
                            labelText: _rotuloSecundario,
                            suffixIcon: _botaoCamera(i, secundario: true),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextField(
                  controller: _controllersPrincipais[i],
                  keyboardType: _resultadoTextual
                      ? TextInputType.text
                      : TextInputType.numberWithOptions(decimal: true, signed: _permiteValorNegativo),
                  onChanged: (_) => _origemLeituras[_chaveLeitura(_estadoContagem, false, i)] = 'manual',
                  decoration: InputDecoration(
                    suffixIcon: _usaLeituraPorCamera ? _botaoCamera(i) : null,
                    labelText: switch (widget.ensaio.tipo) {
                      TipoEnsaio.paralelismoFluxo => '${_rotuloDoIndice(i)} (°)',
                      TipoEnsaio.luminosidade => '${_rotuloDoIndice(i)} (lux)',
                      TipoEnsaio.nivelRuido => '${_rotuloDoIndice(i)} (dB)',
                      _ => _rotuloDoIndice(i),
                    },
                    helperText: _permiteValorNegativo
                        ? 'Use valor negativo se o fluxo estiver invertido'
                        : _resultadoTextual
                            ? 'Ex.: Conforme / Não conforme'
                            : null,
                  ),
                ),
              );
            }),
            if (_exigeFotoEvidencia) ...[
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: _enviandoFoto ? null : _anexarFotoEvidencia,
                icon: const Icon(Icons.camera_alt_outlined),
                label: Text(
                  _enviandoFoto
                      ? 'Enviando foto...'
                      : _fotoEvidenciaUrl == null
                          ? 'Anexar Foto de Evidência'
                          : 'Foto Anexada ✓',
                ),
              ),
            ],
            const SizedBox(height: 28),
            ElevatedButton(
              onPressed: _salvando || _enviandoFoto ? null : _concluirEnsaio,
              style: ElevatedButton.styleFrom(backgroundColor: Colors.blue, padding: const EdgeInsets.symmetric(vertical: 16)),
              child: const Text('Concluir Ensaio', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _salvando || _enviandoFoto ? null : _encerrarIncompleto,
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
              child: const Text('Encerrar Incompleto (requer supervisor)'),
            ),
          ],
        ),
      ),
    );
  }
}
