import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'app_theme.dart';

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
import 'rascunho_ensaio.dart';
import 'regras_analises.dart';
import 'regras_pesagem.dart';
import 'resultado_ensaio_model.dart';
import 'sala_model.dart';
import 'storage_upload_client.dart';
import 'supervisor_override_dialog.dart';
import 'validacao_ensaio_service.dart';

typedef CapturadorFotoEvidencia = Future<String?> Function(BuildContext context);

typedef CapturadorOcr = Future<ResultadoCapturaOcr?> Function(
  BuildContext context,
  String nomeFerramenta,
  int maxLeituras,
);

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

  /// Admin/Supervisor liberam o encerramento incompleto sem código do autenticador (só confirmam).
  final bool usuarioPrivilegiado;
  final String usuarioUid;
  final String nomeUsuario;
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
    this.usuarioPrivilegiado = false,
    this.usuarioUid = '',
    this.nomeUsuario = '',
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
  // Teste registrado sem julgamento de conformidade: grava conforme = null e dados.informativo.
  // Já vem marcado quando o elaborador escreveu "Informativo" no critério (ou, nas análises, em todos os parâmetros).
  late bool _informativo = criterioEhInformativo(widget.sala.configEnsaios[widget.ensaio.tipo.name]?['criterio']) ||
      (RegrasAnalises.ehAnalise(widget.ensaio.tipo) && RegrasAnalises.todosInformativos(widget.sala, widget.ensaio.tipo));
  // Análises (Nitrogênio, Ar Comprimido e Ar Climatizado): parâmetro e ponto de amostragem de cada campo.
  late final List<CelulaAnalise> _celulasAnalise =
      RegrasAnalises.ehAnalise(widget.ensaio.tipo) ? RegrasAnalises.celulas(widget.sala, widget.ensaio.tipo) : const [];
  // Estados escolhidos na elaboração (Contagem e Ruído); demais ensaios usam um único estado.
  late final List<String> _estadosContagem = EstadosMedicao.daSala(widget.sala, widget.ensaio.tipo);
  late String _estadoContagem = _estadosContagem.first;
  String? _fotoEvidenciaUrl;
  bool _salvando = false;
  bool _enviandoFoto = false;
  final Map<String, String> _origemLeituras = {};
  // Foto de cada leitura feita pela câmera (URL no Storage, ou local://caminho enquanto não sobe).
  final Map<String, String> _fotosOcr = {};
  Map<String, dynamic> _integridade = {};
  late final List<bool?> _verificacoesVisualizacao = List<bool?>.filled(_rotulosVerificacoes.length, null);
  final TextEditingController _tempoDissipacaoController = TextEditingController();
  final TextEditingController _tempoRecuperacaoController = TextEditingController();
  late List<TextEditingController> _controllersDistancias;

  late final String _chaveRascunho = RascunhoEnsaio.chave(widget.projetoId, widget.sala.id, widget.ensaio.tipo.name);
  Timer? _temporizadorRascunho;
  bool _alterado = false;
  bool _restaurando = true;
  bool _finalizado = false;

  Map<String, List<TextEditingController>> get _gruposPrincipais =>
      _ehDuploEstado ? _contagemPrincipaisPorEstado : {'unico': _controllersPrincipais};
  Map<String, List<TextEditingController>> get _gruposSecundarios =>
      _ehDuploEstado ? _contagemSecundariosPorEstado : {'unico': _controllersSecundarios};

  Iterable<TextEditingController> get _controllersDoRascunho => [
        ..._gruposPrincipais.values.expand((lista) => lista),
        ..._gruposSecundarios.values.expand((lista) => lista),
        ..._controllersDistancias,
        _observacoesController,
        _frequenciaController,
        _concentracaoController,
        _vazaoCriterioController,
        _tempoDissipacaoController,
        _tempoRecuperacaoController,
      ];

  void _marcarAlterado() {
    if (_restaurando || _finalizado) return;
    if (!_alterado && mounted) setState(() => _alterado = true);
    _alterado = true;
    _temporizadorRascunho?.cancel();
    _temporizadorRascunho = Timer(const Duration(milliseconds: 500), _gravarRascunho);
  }

  Map<String, dynamic> _instantaneoRascunho() => {
        'principais': {
          for (final e in _gruposPrincipais.entries) e.key: [for (final c in e.value) c.text],
        },
        'secundarios': {
          for (final e in _gruposSecundarios.entries) e.key: [for (final c in e.value) c.text],
        },
        'distancias': [for (final c in _controllersDistancias) c.text],
        'frequencia': _frequenciaController.text,
        'concentracao': _concentracaoController.text,
        'vazaoCriterio': _vazaoCriterioController.text,
        'observacoes': _observacoesController.text,
        'tempoDissipacao': _tempoDissipacaoController.text,
        'tempoRecuperacao': _tempoRecuperacaoController.text,
        'conforme': _conforme,
        'informativo': _informativo,
        'estado': _estadoContagem,
        'verificacoes': _verificacoesVisualizacao,
        'foto': _fotoEvidenciaUrl,
        'fotosOcr': Map<String, String>.of(_fotosOcr),
      };

  Future<void> _gravarRascunho() async {
    if (_finalizado) return;
    await RascunhoEnsaio.salvar(_chaveRascunho, _instantaneoRascunho());
  }

  /// Valores do rascunho (mais recentes que os já gravados) preenchem os campos; vazios não apagam nada.
  void _aplicarRascunho(Map<String, dynamic> rascunho) {
    void preencherGrupos(Map<String, List<TextEditingController>> grupos, dynamic bruto) {
      if (bruto is! Map) return;
      for (final grupo in grupos.entries) {
        final valores = bruto[grupo.key];
        if (valores is! List) continue;
        for (var i = 0; i < grupo.value.length && i < valores.length; i++) {
          final texto = valores[i]?.toString() ?? '';
          if (texto.isNotEmpty) grupo.value[i].text = texto;
        }
      }
    }

    void preencher(TextEditingController controller, dynamic valor) {
      final texto = valor?.toString() ?? '';
      if (texto.isNotEmpty) controller.text = texto;
    }

    preencherGrupos(_gruposPrincipais, rascunho['principais']);
    preencherGrupos(_gruposSecundarios, rascunho['secundarios']);
    final distancias = rascunho['distancias'];
    if (distancias is List) {
      for (var i = 0; i < _controllersDistancias.length && i < distancias.length; i++) {
        preencher(_controllersDistancias[i], distancias[i]);
      }
    }
    preencher(_frequenciaController, rascunho['frequencia']);
    preencher(_concentracaoController, rascunho['concentracao']);
    preencher(_vazaoCriterioController, rascunho['vazaoCriterio']);
    preencher(_observacoesController, rascunho['observacoes']);
    preencher(_tempoDissipacaoController, rascunho['tempoDissipacao']);
    preencher(_tempoRecuperacaoController, rascunho['tempoRecuperacao']);
    if (rascunho['conforme'] is bool) _conforme = rascunho['conforme'] as bool;
    if (rascunho['informativo'] == true) _informativo = true;
    final verificacoes = rascunho['verificacoes'];
    if (verificacoes is List) {
      for (var i = 0; i < verificacoes.length && i < _verificacoesVisualizacao.length; i++) {
        if (verificacoes[i] is bool) _verificacoesVisualizacao[i] = verificacoes[i] as bool;
      }
    }
    final foto = rascunho['foto']?.toString() ?? '';
    if (foto.isNotEmpty && (_fotoEvidenciaUrl ?? '').isEmpty) _fotoEvidenciaUrl = foto;
    final fotosOcr = rascunho['fotosOcr'];
    if (fotosOcr is Map) {
      fotosOcr.forEach((chave, url) {
        final endereco = url?.toString() ?? '';
        if (endereco.isNotEmpty) _fotosOcr.putIfAbsent(chave.toString(), () => endereco);
      });
    }
    if (_ehDuploEstado && _estadosContagem.contains(rascunho['estado']?.toString())) {
      _estadoContagem = rascunho['estado'].toString();
      _controllersPrincipais = _contagemPrincipaisPorEstado[_estadoContagem]!;
      _controllersSecundarios = _contagemSecundariosPorEstado[_estadoContagem]!;
    }
  }

  Future<void> _carregarEstadoInicial() async {
    await _carregarPontosExistentes();
    await _carregarResultadoExistente();
    _restaurando = false;
    final rascunho = await RascunhoEnsaio.ler(_chaveRascunho);
    if (!mounted || rascunho == null) return;
    _restaurando = true;
    setState(() => _aplicarRascunho(rascunho));
    _restaurando = false;
    setState(() => _alterado = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Rascunho recuperado: os valores digitados antes foram restaurados.')),
    );
  }

  Future<bool> _confirmarSaida() async {
    final sair = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sair do ensaio?'),
        content: const Text(
          'O ensaio ainda não foi concluído. Os valores digitados ficam salvos como rascunho neste '
          'aparelho e voltam quando você reabrir o ensaio.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Continuar editando')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Sair')),
        ],
      ),
    );
    return sair == true;
  }

  /// O que ainda falta para concluir, em frases curtas e na ordem em que o técnico resolve.
  List<String> _pendenciasConclusao(ResultadoValidacaoEnsaio validacao) {
    final pendencias = <String>[];
    var pontosVazios = 0;
    for (final lista in _gruposPrincipais.values) {
      pontosVazios += lista.where((c) => c.text.trim().isEmpty).length;
    }
    if (pontosVazios > 0) {
      pendencias.add('Preencha $pontosVazios ponto${pontosVazios == 1 ? '' : 's'} de medição.');
    }
    if (_temValorSecundario) {
      var vazios = 0;
      for (final lista in _gruposSecundarios.values) {
        vazios += lista.where((c) => c.text.trim().isEmpty).length;
      }
      if (vazios > 0) pendencias.add('Preencha $vazios valor${vazios == 1 ? '' : 'es'} secundário${vazios == 1 ? '' : 's'}.');
    }
    for (final tipo in widget.ensaio.ferramentasNecessarias) {
      if (_instrumentosPorTipo[tipo]?.isEmpty ?? true) pendencias.add('Vincule a ferramenta: $tipo.');
    }
    if (_exigeFotoEvidencia && (_fotoEvidenciaUrl ?? '').isEmpty) pendencias.add('Anexe a foto de evidência.');
    if (validacao.conforme == null && _conforme == null && !_informativo) pendencias.add('Selecione a conformidade.');
    return pendencias;
  }

  bool get _ehContagemParticulas => widget.ensaio.tipo == TipoEnsaio.contagemParticulas;
  bool get _ehTemperaturaUmidade => widget.ensaio.tipo == TipoEnsaio.temperaturaUmidade;
  bool get _ehInducao => widget.ensaio.tipo == TipoEnsaio.inducaoContaminacao;
  bool get _ehRecuperacao => widget.ensaio.tipo == TipoEnsaio.recuperacaoParticulas;
  bool get _ehAnalise => RegrasAnalises.ehAnalise(widget.ensaio.tipo);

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
  bool get _ehDuploEstado => EstadosMedicao.aplicavelNaSala(widget.sala, widget.ensaio.tipo);
  bool get _exigeFotoEvidencia => ensaioExigeFotoEvidencia(widget.ensaio.tipo);
  bool get _ehRecuperacaoOuEnergia =>
      widget.ensaio.tipo == TipoEnsaio.recuperacaoParticulas || widget.ensaio.tipo == TipoEnsaio.quedaEnergia;
  bool get _permiteValorNegativo => widget.ensaio.tipo == TipoEnsaio.pressao;
  bool get _resultadoTextual => widget.ensaio.tipo == TipoEnsaio.visualizacaoFluxo;
  bool get _ehPesagem => EnsaioModel.usaRegrasDaPesagem(widget.tipoProjeto);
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
      widget.ensaio.tipo != TipoEnsaio.paralelismoFluxo && !_resultadoTextual && !_ehAnalise;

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
    for (final controller in _controllersDoRascunho) {
      controller.addListener(_marcarAlterado);
    }
    unawaited(_carregarEstadoInicial());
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
      _informativo = resultado['conforme'] == null && dados['informativo'] == true;
      _observacoesController.text = resultado['observacoes']?.toString() ?? '';
      _frequenciaController.text = dados['frequencia']?.toString() ?? '';
      _concentracaoController.text = dados['concentracao']?.toString() ?? '';
      _vazaoCriterioController.text = dados['vazaoCriterio']?.toString() ?? '';
      _tempoDissipacaoController.text = dados['tempoDissipacao']?.toString() ?? '';
    _tempoRecuperacaoController.text = dados['tempoRecuperacao']?.toString() ?? '';
      if (dados['integridade'] is Map) _integridade = Map<String, dynamic>.from(dados['integridade'] as Map);
      if (dados['fotosOcr'] is List) {
        for (final item in dados['fotosOcr'] as List) {
          if (item is! Map) continue;
          final chave = item['chave']?.toString() ?? '';
          final url = item['url']?.toString() ?? '';
          if (chave.isNotEmpty && url.isNotEmpty) _fotosOcr[chave] = url;
        }
      }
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
    _temporizadorRascunho?.cancel();
    if (_alterado && !_finalizado) unawaited(RascunhoEnsaio.salvar(_chaveRascunho, _instantaneoRascunho()));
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

  Future<void> _anexarFotoEvidencia() async {
    final capturador = widget.capturadorFoto ?? abrirCapturaFotoEvidencia;
    final path = await capturador(context);
    if (path == null) return;

    setState(() => _enviandoFoto = true);
    final urlFinal = await _enviarFoto(path);

    if (!mounted) return;
    setState(() {
      _fotoEvidenciaUrl = urlFinal;
      _enviandoFoto = false;
    });
  }

  /// Sobe a foto para o Storage. Sem conexão, devolve local://caminho para tentar de novo depois.
  Future<String> _enviarFoto(String path, {String prefixo = ''}) async {
    if (path.startsWith('local://')) path = path.substring('local://'.length);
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
          '$prefixo${DateTime.now().microsecondsSinceEpoch}$extensao';
      final enviar = widget.enviarEvidencia ?? enviarImagemStorage;
      return await enviar(caminhoArquivo: path, caminhoStorage: caminhoStorage);
    } catch (e) {
      debugPrint('Foto salva apenas localmente (offline?): $e');
      return 'local://$path';
    }
  }

  /// Fotos das leituras pela câmera: guarda o caminho local na hora e troca pela URL quando subir.
  Future<void> _enviarFotosOcr(Map<String, String> caminhosPorChave) async {
    for (final entrada in caminhosPorChave.entries) {
      final url = await _enviarFoto(entrada.value, prefixo: 'ocr_');
      if (!mounted) return;
      // Se o técnico refez a leitura enquanto subia, a foto nova vale.
      if (_fotosOcr[entrada.key] != 'local://${entrada.value}') continue;
      setState(() => _fotosOcr[entrada.key] = url);
      _marcarAlterado();
    }
  }

  /// Antes de gravar, tenta de novo subir as fotos que ficaram só no aparelho.
  Future<void> _reenviarFotosLocais() async {
    final evidencia = _fotoEvidenciaUrl ?? '';
    if (evidencia.startsWith('local://')) {
      final url = await _enviarFoto(evidencia);
      if (!url.startsWith('local://')) _fotoEvidenciaUrl = url;
    }
    for (final chave in _fotosOcr.keys.toList()) {
      final atual = _fotosOcr[chave]!;
      if (!atual.startsWith('local://')) continue;
      final url = await _enviarFoto(atual, prefixo: 'ocr_');
      if (!url.startsWith('local://')) _fotosOcr[chave] = url;
    }
  }

  String _chaveLeitura(String estado, bool secundario, int indice) =>
      '${_ehDuploEstado ? estado : 'unico'}|${secundario ? 'secundario' : 'principal'}|$indice';

  /// Campos de leitura de um estado (no ensaio sem estado, os controllers únicos).
  List<Widget> _camposDeLeitura(String estado, {String prefixo = ''}) {
    final principais = _principaisDo(estado);
    final secundarios = _secundariosDo(estado);
    return List.generate(principais.length, (i) {
      if (_temValorSecundario) {
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: principais[i],
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => _origemLeituras[_chaveLeitura(estado, false, i)] = 'manual',
                  decoration: InputDecoration(
                    labelText: '$prefixo${_rotuloPrincipal(i)}',
                    suffixIcon: _botaoCamera(i, estado: estado),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: secundarios[i],
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => _origemLeituras[_chaveLeitura(estado, true, i)] = 'manual',
                  decoration: InputDecoration(
                    labelText: '$prefixo$_rotuloSecundario',
                    suffixIcon: _botaoCamera(i, secundario: true, estado: estado),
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
          controller: principais[i],
          textInputAction: TextInputAction.next,
          keyboardType: _resultadoTextual || _ehAnalise
              ? TextInputType.text
              : TextInputType.numberWithOptions(decimal: true, signed: _permiteValorNegativo),
          onChanged: (_) => _origemLeituras[_chaveLeitura(estado, false, i)] = 'manual',
          decoration: InputDecoration(
            suffixIcon: _usaLeituraPorCamera ? _botaoCamera(i, estado: estado) : null,
            labelText: prefixo +
                switch (widget.ensaio.tipo) {
                  TipoEnsaio.paralelismoFluxo => '${_rotuloDoIndice(i)} (°)',
                  TipoEnsaio.luminosidade => '${_rotuloDoIndice(i)} (lux)',
                  TipoEnsaio.nivelRuido => '${_rotuloDoIndice(i)} (dB)',
                  _ => _rotuloDoIndice(i),
                },
            helperText: _permiteValorNegativo
                ? 'Use valor negativo se o fluxo estiver invertido'
                : _resultadoTextual
                    ? 'Ex.: Conforme / Não conforme'
                    : i < _celulasAnalise.length
                        ? 'Critério: ${_celulasAnalise[i].parametro.textoCriterio}'
                        : null,
          ),
        ),
      );
    });
  }

  /// Ar Climatizado: Relação I/E calculada (fungos do ponto ÷ fungos do ponto externo), atualizada ao digitar.
  Widget _relacoesIE() {
    final pontos = RegrasAnalises.pontos(widget.sala);
    final ie = RegrasAnalises.parametros(widget.sala, widget.ensaio.tipo)
        .where((p) => p.chave == RegrasAnalises.chaveRelacaoIE)
        .firstOrNull;
    if (ie == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge(_controllersPrincipais),
      builder: (_, _) {
        final relacoes = RegrasAnalises.relacoesIE(
            widget.sala, widget.ensaio.tipo, [for (final c in _controllersPrincipais) c.text]);
        return Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${ie.nome} — calculada (critério ${ie.textoCriterio})',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              if (!pontos.any((p) => p.externo))
                const Text('Cadastre o ponto externo na elaboração para calcular a relação.',
                    style: TextStyle(color: Colors.red)),
              for (final MapEntry(key: indice, value: valor) in relacoes.entries)
                Text('${pontos[indice].ponto}: ${valor == null ? '-' : valor.toStringAsFixed(2).replaceAll('.', ',')}'),
            ],
          ),
        );
      },
    );
  }

  Widget _botaoCamera(int indice, {bool secundario = false, String? estado}) => IconButton(
        tooltip: 'Ler com a câmera',
        icon: const Icon(Icons.document_scanner_outlined),
        onPressed: _salvando || _enviandoFoto
            ? null
            : () => _lerComCamera(indice, secundario: secundario, estado: estado ?? _estadoContagem),
      );

  List<TextEditingController> _principaisDo(String estado) =>
      _ehDuploEstado ? _contagemPrincipaisPorEstado[estado]! : _controllersPrincipais;
  List<TextEditingController> _secundariosDo(String estado) =>
      _ehDuploEstado ? _contagemSecundariosPorEstado[estado]! : _controllersSecundarios;

  Future<void> _lerComCamera(int indiceInicial, {bool secundario = false, required String estado}) async {
    final nomeFerramenta = widget.ensaio.ferramentasNecessarias.isEmpty
        ? widget.ensaio.nome
        : widget.ensaio.ferramentasNecessarias.first;
    final capturador = widget.capturadorOcr ?? _abrirCapturaOcr;
    final controllers = secundario ? _secundariosDo(estado) : _principaisDo(estado);
    // Só os pontos definidos na elaboração, a partir do campo tocado.
    final restantes = controllers.length - indiceInicial;
    if (restantes < 1) return;
    final resultado = await capturador(context, nomeFerramenta, restantes);
    if (resultado == null || !mounted) return;
    final fotosParaEnviar = <String, String>{};
    setState(() {
      for (var k = 0; k < resultado.valores.length; k++) {
        final indice = indiceInicial + k;
        if (indice >= controllers.length) break;
        final chave = _chaveLeitura(estado, secundario, indice);
        controllers[indice].text = resultado.valores[k];
        _origemLeituras[chave] = resultado.digitadosManualmente[k] ? 'manual' : 'ocr';
        final caminhoFoto = k < resultado.caminhosFotos.length ? resultado.caminhosFotos[k] : null;
        if (caminhoFoto != null && caminhoFoto.isNotEmpty) {
          _fotosOcr[chave] = 'local://$caminhoFoto';
          fotosParaEnviar[chave] = caminhoFoto;
        }
      }
    });
    if (fotosParaEnviar.isNotEmpty) {
      _marcarAlterado();
      unawaited(_enviarFotosOcr(fotosParaEnviar));
    }
  }

  Future<ResultadoCapturaOcr?> _abrirCapturaOcr(BuildContext contexto, String nomeFerramenta, int maxLeituras) =>
      Navigator.push<ResultadoCapturaOcr>(
        contexto,
        MaterialPageRoute(builder: (_) => CapturaOcrPage(nomeFerramenta: nomeFerramenta, maxLeituras: maxLeituras)),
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
              isExpanded: true,
              initialValue: _verificacoesVisualizacao[i],
              decoration: InputDecoration(
                labelText: _rotulosVerificacoes[i],
              ),
              items: const [
                DropdownMenuItem<bool?>(value: null, child: Text('Selecione')),
                DropdownMenuItem<bool?>(value: true, child: Text('Conforme')),
                DropdownMenuItem<bool?>(value: false, child: Text('Não conforme')),
              ],
              onChanged: (valor) {
                setState(() {
                  _verificacoesVisualizacao[i] = valor;
                  _atualizarResultadoVisualizacao();
                });
                _marcarAlterado();
              },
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
        (validacao.conforme != null || _conforme != null || _informativo);
  }

  ResultadoValidacaoEnsaio _validarPontos() {
    if (_ehAnalise) {
      final valores = [for (final controller in _controllersPrincipais) controller.text];
      return ResultadoValidacaoEnsaio(
        erros: [
          for (final (i, valor) in valores.indexed)
            if (valor.trim().isEmpty) '${_rotuloDoIndice(i)}: informe o resultado.',
          ...RegrasAnalises.errosDosValores(widget.sala, widget.ensaio.tipo, valores),
        ],
        conforme: RegrasAnalises.conformeDoEnsaio(widget.sala, widget.ensaio.tipo, valores),
      );
    }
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

  /// Fotos das leituras pela câmera, com o ponto e o valor que ficou no campo.
  List<Map<String, dynamic>> _listaFotosOcr() {
    final lista = <Map<String, dynamic>>[];
    final estados = _ehDuploEstado ? _estadosContagem : [_estadoContagem];
    for (final estado in estados) {
      for (final secundario in [false, true]) {
        final controllers = secundario ? _secundariosDo(estado) : _principaisDo(estado);
        for (var i = 0; i < controllers.length; i++) {
          final chave = _chaveLeitura(estado, secundario, i);
          final url = _fotosOcr[chave];
          if (url == null || url.isEmpty) continue;
          lista.add({
            'chave': chave,
            'url': url,
            'numeroPonto': i + 1,
            'estado': estado,
            'campo': secundario ? 'secundario' : 'principal',
            'valor': controllers[i].text.trim(),
          });
        }
      }
    }
    return lista;
  }

  Map<String, dynamic> _dadosResultadoCalculado() {
    final dados = <String, dynamic>{
      'criterio': _ehVelocidadeComCriterio
          ? _criterioVelocidade.descricao
          : _ehAnalise
              ? RegrasAnalises.parametros(widget.sala, widget.ensaio.tipo)
                  .map((p) => '${p.nome}: ${p.textoCriterio}')
                  .join('; ')
              : widget.sala.configEnsaios[widget.ensaio.tipo.name]?['criterio'] ?? '',
      'frequencia': _frequenciaController.text.trim(),
      'concentracao': _concentracaoController.text.trim(),
      'vazaoCriterio': _vazaoCriterioController.text.trim(),
      'estado': _estadoContagem,
      if (_ehDuploEstado) 'estados': _estadosContagem,
      if (_fotosOcr.isNotEmpty) 'fotosOcr': _listaFotosOcr(),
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
    if (_informativo) dados['informativo'] = true;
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
    await _reenviarFotosLocais();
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
        conforme: _informativo ? null : _conforme,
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
    // A conformidade calculada pelos critérios só não se aplica quando o técnico marcou "Informativo".
    if (validacao.conforme != null && !_informativo) _conforme = validacao.conforme;
    final pendencias = _pendenciasConclusao(validacao);
    if (pendencias.isNotEmpty || !_todosCamposPreenchidos) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            pendencias.isEmpty ? 'Revise os campos do ensaio antes de concluir.' : 'Falta: ${pendencias.join(' ')}',
          ),
          backgroundColor: Colors.amber,
          duration: const Duration(seconds: 6),
        ),
      );
      return;
    }

    setState(() => _salvando = true);
    await _persistirPontos();
    await _descartarRascunho();

    if (!mounted) return;
    Navigator.of(context).pop(ResultadoExecucaoEnsaio(completo: true, dataFim: DateTime.now()));
  }

  Future<void> _descartarRascunho() async {
    _finalizado = true;
    _temporizadorRascunho?.cancel();
    await RascunhoEnsaio.apagar(_chaveRascunho);
  }

  Future<void> _encerrarIncompleto() async {
    final resumo = 'Nem todos os pontos de "${widget.ensaio.nome}" em "${widget.sala.nome}" foram preenchidos.';
    final contexto = 'Encerramento incompleto do ensaio ${widget.ensaio.tipo.name} na sala ${widget.sala.nome}.';
    final liberacao = widget.usuarioPrivilegiado
        ? await solicitarJustificativaUsoPrivilegiado(
            context: context,
            titulo: 'Teste Incompleto',
            mensagem: '$resumo\n\nDeseja encerrar o teste incompleto? A liberação ficará registrada no histórico.',
            usuarioUid: widget.usuarioUid,
            usuarioNome: widget.nomeUsuario.isEmpty ? widget.tecnicoEmail : widget.nomeUsuario,
            usuarioEmail: widget.tecnicoEmail,
            justificativa: contexto,
            rotuloConfirmar: 'Encerrar',
          )
        : await solicitarLiberacaoSupervisor(
            context: context,
            titulo: 'Teste Incompleto',
            mensagem: '$resumo\n\nInforme o código do autenticador do Supervisor/Admin para encerrar mesmo assim:',
            projetoId: widget.projetoId,
            salaId: widget.sala.id,
            ensaioTipo: widget.ensaio.tipo.name,
            ferramentaTipo: widget.ensaio.ferramentasNecessarias.join(', '),
            ferramentaTag: widget.ensaio.ferramentasNecessarias
                .expand((tipo) => widget.ferramentasJaEscaneadas[tipo] ?? const <InstrumentoModel>[])
                .map((instrumento) => instrumento.tag)
                .join(', '),
            justificativa: contexto,
          );
    if (liberacao == null) return;

    setState(() => _salvando = true);
    await _persistirPontos();
    await _descartarRascunho();

    if (!mounted) return;
    Navigator.of(context).pop(
      ResultadoExecucaoEnsaio(completo: false, dataFim: DateTime.now(), liberacao: liberacao),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_alterado || _finalizado || _salvando,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (!await _confirmarSaida() || !context.mounted) return;
        await _gravarRascunho();
        if (context.mounted) Navigator.of(context).pop();
      },
      child: _conteudo(context),
    );
  }

  Widget _conteudo(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.sala.nome} — ${widget.ensaio.nome}'),
      ),
      body: SingleChildScrollView(
        padding: Tela.paddingConteudo(context, larguraMaxima: 960),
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
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: _informativo ? 'informativo' : _conforme == null ? null : (_conforme! ? 'conforme' : 'nao_conforme'),
              decoration: const InputDecoration(labelText: 'Conformidade'),
              items: const [
                DropdownMenuItem<String?>(value: null, child: Text('Selecione')),
                DropdownMenuItem<String?>(value: 'conforme', child: Text('Conforme')),
                DropdownMenuItem<String?>(value: 'nao_conforme', child: Text('Não conforme')),
                DropdownMenuItem<String?>(value: 'informativo', child: Text('Informativo')),
              ],
              onChanged: (valor) {
                setState(() {
                  _informativo = valor == 'informativo';
                  _conforme = valor == 'conforme' ? true : valor == 'nao_conforme' ? false : null;
                });
                _marcarAlterado();
              },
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
            if (_ehDuploEstado && _estadosContagem.length == 1)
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
            if (_ehPesagemComCamposProprios)
              ..._camposPesagemEspeciais()
            else if (_ehDuploEstado && _estadosContagem.length > 1)
              // Repouso e Operação na mesma tela, um bloco por estado.
              for (final estado in _estadosContagem) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(EstadosMedicao.rotulo(estado),
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                ),
                ..._camposDeLeitura(estado, prefixo: '${EstadosMedicao.rotulo(estado)} — '),
              ]
            else
              ..._camposDeLeitura(_estadoContagem),
            if (_ehAnalise) _relacoesIE(),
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
              style: ElevatedButton.styleFrom(backgroundColor: AppCores.azul, padding: const EdgeInsets.symmetric(vertical: 16)),
              child: const Text('Concluir Ensaio', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _salvando || _enviandoFoto ? null : _encerrarIncompleto,
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
              child: Text(widget.usuarioPrivilegiado
                  ? 'Encerrar Incompleto'
                  : 'Encerrar Incompleto (requer supervisor)'),
            ),
          ],
        ),
      ),
    );
  }
}
