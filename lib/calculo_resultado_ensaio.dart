// lib/calculo_resultado_ensaio.dart
// Conformidade e números (média, DPR) do resultado de um ensaio, calculados a partir das leituras e da
// configuração da elaboração. A execução em campo e a revisão (correção de leituras pelo elaborador ou
// pelo supervisor) usam este mesmo cálculo, para o relatório não ficar com a conformidade antiga.
import 'dart:math' as math;

import 'criterios_contagem.dart';
import 'ensaio_model.dart';
import 'integridade_pesagem_form.dart' show rotulosParcialIntegridade;
import 'regras_analises.dart';
import 'regras_pesagem.dart';
import 'sala_model.dart';
import 'validacao_ensaio_service.dart';

class CalculoResultadoEnsaio {
  final SalaModel sala;
  final TipoEnsaio tipo;
  final String? tipoProjeto;

  /// Leituras principais e secundárias por estado (Contagem e Ruído em repouso/operação); os demais
  /// ensaios têm um único estado.
  final Map<String, List<String>> principais;
  final Map<String, List<String>> secundarios;

  /// Filtro de cada ponto (null = sem filtro cadastrado): agrupa a velocidade por filtro.
  final List<String?> filtroIds;

  /// Campos próprios do ensaio já guardados no resultado: integridade da Pesagem, verificações da
  /// visualização e tempo da recuperação.
  final Map<String, dynamic> dados;

  /// Rótulo do ponto nas mensagens de erro (a execução usa o rótulo exibido na tela).
  final String Function(int indice)? rotuloDoPonto;

  const CalculoResultadoEnsaio({
    required this.sala,
    required this.tipo,
    required this.tipoProjeto,
    required this.principais,
    this.secundarios = const {},
    this.filtroIds = const [],
    this.dados = const {},
    this.rotuloDoPonto,
  });

  /// Monta o cálculo a partir dos pontos gravados (`valor05um` = principal, `valor5um` = secundário).
  factory CalculoResultadoEnsaio.dosPontos({
    required SalaModel sala,
    required TipoEnsaio tipo,
    required String? tipoProjeto,
    required List<Map<String, dynamic>> pontos,
    Map<String, dynamic> dados = const {},
  }) {
    final duploEstado = EstadosMedicao.aplicavelNaSala(sala, tipo);
    final estados = EstadosMedicao.daSala(sala, tipo);
    final ordenados = [...pontos]..sort((a, b) => _numeroDoPonto(a).compareTo(_numeroDoPonto(b)));
    final principais = <String, List<String>>{};
    final secundarios = <String, List<String>>{};
    final filtroIds = <String?>[];
    for (final estado in estados) {
      final doEstado = ordenados.where((p) => !duploEstado || _estadoDoPonto(p) == estado).toList();
      principais[estado] = [for (final p in doEstado) p['valor05um']?.toString() ?? ''];
      secundarios[estado] = [for (final p in doEstado) p['valor5um']?.toString() ?? ''];
      if (estado == estados.first) {
        filtroIds.addAll([
          for (final p in doEstado) (p['filtroId']?.toString() ?? '').isEmpty ? null : p['filtroId'].toString(),
        ]);
      }
    }
    return CalculoResultadoEnsaio(
      sala: sala,
      tipo: tipo,
      tipoProjeto: tipoProjeto,
      principais: principais,
      secundarios: secundarios,
      filtroIds: filtroIds,
      dados: dados,
    );
  }

  static int _numeroDoPonto(Map<String, dynamic> ponto) => int.tryParse(ponto['numeroPonto']?.toString() ?? '') ?? 0;

  static String _estadoDoPonto(Map<String, dynamic> ponto) =>
      ponto['estado']?.toString() == EstadosMedicao.operacao ? EstadosMedicao.operacao : EstadosMedicao.repouso;

  bool get _duploEstado => EstadosMedicao.aplicavelNaSala(sala, tipo);
  bool get _ehPesagem => EnsaioModel.usaRegrasDaPesagem(tipoProjeto);
  bool get _temCamposDeCabine => tipoProjeto != EnsaioModel.tipoHvac;
  bool get _ehVisualizacaoPesagem => _temCamposDeCabine && tipo == TipoEnsaio.visualizacaoFluxo;
  bool get _ehParalelismoPesagem => _temCamposDeCabine && tipo == TipoEnsaio.paralelismoFluxo;
  bool get _ehVelocidadeComCriterio =>
      tipo == TipoEnsaio.velocidadeFluxo &&
      tipoProjeto != EnsaioModel.tipoHvac &&
      tipoProjeto != EnsaioModel.tipoCapelaExaustao;
  CriterioVelocidade get _criterioVelocidade =>
      CriterioVelocidade.daConfiguracao(sala.configEnsaios[TipoEnsaio.velocidadeFluxo.name]);

  List<String> get _valores => principais.values.isEmpty ? const [] : principais.values.first;
  List<String> get _valoresSecundarios => secundarios.values.isEmpty ? const [] : secundarios.values.first;
  List<double?> get _numeros => [for (final valor in _valores) RegrasPesagem.numero(valor)];

  String _rotulo(int indice) => rotuloDoPonto?.call(indice) ?? 'Ponto ${indice + 1}';

  /// Limites de cada estado: o ruído da Pesagem tem limite próprio e a contagem usa a classe do estado.
  Map<String, dynamic> configuracaoDoEstado(String estado) {
    final base = sala.configEnsaios[tipo.name] ?? const <String, dynamic>{};
    if (tipo == TipoEnsaio.nivelRuido) return _ehPesagem ? {...RegrasPesagem.limiteRuidoPesagem, ...base} : base;
    if (tipo == TipoEnsaio.contagemParticulas) {
      final semLimiteGeral = Map<String, dynamic>.of(base)..remove('criterioMax')..remove('criterioMax5um');
      return {...semLimiteGeral, ...ClassificacaoContagem.criteriosDoEstado(sala, estado)};
    }
    return base;
  }

  /// Erros das leituras e conformidade pelos critérios (null = o ensaio não tem critério calculado).
  ResultadoValidacaoEnsaio validar() {
    if (_duploEstado) return _validarPorEstado();
    if (RegrasAnalises.ehAnalise(tipo)) {
      return ResultadoValidacaoEnsaio(
        erros: [
          for (final (i, valor) in _valores.indexed)
            if (valor.trim().isEmpty) '${_rotulo(i)}: informe o resultado.',
          ...RegrasAnalises.errosDosValores(sala, tipo, _valores),
        ],
        conforme: RegrasAnalises.conformeDoEnsaio(sala, tipo, _valores),
      );
    }
    final resultado = const ValidacaoEnsaioService().validarPontos(
      tipo: tipo,
      valoresPrincipais: _valores,
      valoresSecundarios: _valoresSecundarios,
      configuracao: sala.configEnsaios[tipo.name] ?? const <String, dynamic>{},
    );
    if (tipo == TipoEnsaio.recuperacaoParticulas) {
      final tempo = RegrasPesagem.numero(dados['tempoRecuperacao']?.toString() ?? '');
      return ResultadoValidacaoEnsaio(
        erros: [
          ...resultado.erros,
          if (tempo == null) 'Informe o tempo para restabelecer a condição (min).',
        ],
        conforme: tempo == null ? resultado.conforme : resultado.conforme != false && tempo <= 15,
      );
    }
    final conforme = switch (tipo) {
      _ when _ehVisualizacaoPesagem => RegrasPesagem.visualizacaoConforme(_verificacoesVisualizacao),
      _ when _ehParalelismoPesagem => RegrasPesagem.paralelismoConforme(_numeros),
      _ when _ehVelocidadeComCriterio =>
        RegrasPesagem.velocidadeConformePorFiltro(_gruposDeVelocidade(), criterio: _criterioVelocidade),
      TipoEnsaio.integridadeFiltros when _ehPesagem => RegrasPesagem.integridadeFinal(
          concentracoesPct: _numeros,
          resultadoParcial: [for (final chave in rotulosParcialIntegridade.keys) _parcialIntegridade(chave)],
          novoEnsaioConforme: _integridade['novoEnsaioConforme'] as bool?,
        ),
      _ => resultado.conforme,
    };
    return ResultadoValidacaoEnsaio(erros: resultado.erros, conforme: conforme);
  }

  ResultadoValidacaoEnsaio _validarPorEstado() {
    final erros = <String>[];
    var conforme = true;
    var temCriterio = false;
    for (final estado in principais.keys) {
      final resultado = const ValidacaoEnsaioService().validarPontos(
        tipo: tipo,
        valoresPrincipais: principais[estado]!,
        valoresSecundarios: secundarios[estado] ?? const [],
        configuracao: configuracaoDoEstado(estado),
      );
      erros.addAll(resultado.erros.map((erro) => '$estado: $erro'));
      if (resultado.conforme != null) temCriterio = true;
      if (resultado.conforme == false) conforme = false;
    }
    return ResultadoValidacaoEnsaio(erros: erros, conforme: temCriterio ? conforme : null);
  }

  Map<String, dynamic> get _integridade =>
      dados['integridade'] is Map ? Map<String, dynamic>.from(dados['integridade'] as Map) : const {};

  bool? _parcialIntegridade(String chave) => (_integridade['parcial'] as Map?)?[chave] as bool?;

  List<bool?> get _verificacoesVisualizacao => [
        for (final item in (dados['verificacoesVisualizacao'] as List?) ?? const []) item is bool ? item : null,
      ];

  /// Pontos de velocidade agrupados por unidade de filtro (pontos/filtro da elaboração).
  /// Sem filtros cadastrados, todos os pontos formam um único grupo.
  List<List<double?>> _gruposDeVelocidade() {
    final valores = _numeros;
    final porFiltro = int.tryParse(sala.configEnsaios[TipoEnsaio.velocidadeFluxo.name]?['pontos']?.toString() ?? '') ?? 0;
    if (porFiltro < 1 || filtroIds.every((id) => id == null)) return [valores];
    return [
      for (var i = 0; i < valores.length; i += porFiltro) valores.sublist(i, math.min(i + porFiltro, valores.length)),
    ];
  }

  /// Média, desvio padrão e DPR da velocidade (vazio nos demais ensaios ou sem leituras numéricas).
  Map<String, dynamic> estatisticas() {
    if (tipo != TipoEnsaio.velocidadeFluxo) return const {};
    final valores = _valores.map((valor) => double.tryParse(valor.trim().replaceAll(',', '.'))).whereType<double>().toList();
    if (valores.isEmpty) return const {};
    final media = valores.reduce((a, b) => a + b) / valores.length;
    final somaQuadrados = valores.fold<double>(0, (soma, valor) => soma + (valor - media) * (valor - media));
    final desvioPadrao = valores.length > 1 ? math.sqrt(somaQuadrados / (valores.length - 1)) : 0.0;
    return {
      'media': media,
      'desvioPadrao': desvioPadrao,
      'desvioPadraoRelativo': media == 0 ? null : desvioPadrao / media * 100,
    };
  }

  /// Resultado gravado com a conformidade e as estatísticas recalculadas. O "Informativo" do técnico e a
  /// conformidade marcada à mão (ensaios sem critério calculado) são mantidos.
  Map<String, dynamic> recalcularResultado(Map<String, dynamic> resultado) {
    final dadosAtuais = resultado['dados'] is Map ? Map<String, dynamic>.from(resultado['dados'] as Map) : <String, dynamic>{};
    final informativo = resultado['conforme'] == null && dadosAtuais['informativo'] == true;
    final calculado = validar().conforme;
    return {
      ...resultado,
      'conforme': informativo ? null : calculado ?? resultado['conforme'],
      'dados': {...dadosAtuais, ...estatisticas()},
    };
  }
}
