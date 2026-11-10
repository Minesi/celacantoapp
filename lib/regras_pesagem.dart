// lib/regras_pesagem.dart
// Critérios de aceitação do modelo de Pesagem (anexos 1 a 8), sem dependência de tela ou banco.
import 'dart:math' as math;

import 'calculos_pesagem.dart';

class MedicaoVelocidadeFiltro {
  final String dimensoes;
  final List<double> velocidades;

  const MedicaoVelocidadeFiltro({required this.dimensoes, required this.velocidades});
}

class VazaoFiltro {
  final double? mediaMs;
  final double? areaM2;
  final double? vazaoM3h;

  const VazaoFiltro({this.mediaMs, this.areaM2, this.vazaoM3h});

  Map<String, dynamic> paraMapa() => {'mediaMs': mediaMs, 'areaM2': areaM2, 'vazaoM3h': vazaoM3h};
}

/// Critério da velocidade escolhido na elaboração (média mín./máx. em m/s e DPR máximo em %).
/// Campo ausente usa o padrão (0,36 a 0,54 m/s, DPR ≤ 15%); campo apagado fica sem limite.
/// Espelho de `criterioDeVelocidade` em functions/modelo_cliente.js.
class CriterioVelocidade {
  static const String chaveMinimo = 'velocidadeMin';
  static const String chaveMaximo = 'velocidadeMax';
  static const String chaveDesvio = 'desvioMax';
  static const Map<String, String> padroes = {chaveMinimo: '0,36', chaveMaximo: '0,54', chaveDesvio: '15'};

  final double? minimoMs;
  final double? maximoMs;
  final double? desvioMaxPct;

  const CriterioVelocidade({
    this.minimoMs = RegrasPesagem.velocidadeMinMs,
    this.maximoMs = RegrasPesagem.velocidadeMaxMs,
    this.desvioMaxPct = RegrasPesagem.desvioRelativoMaxPct,
  });

  factory CriterioVelocidade.daConfiguracao(Map<String, dynamic>? configuracao) {
    double? valor(String chave) {
      final bruto = configuracao?[chave];
      return RegrasPesagem.numero((bruto ?? padroes[chave]).toString());
    }

    return CriterioVelocidade(
      minimoMs: valor(chaveMinimo),
      maximoMs: valor(chaveMaximo),
      desvioMaxPct: valor(chaveDesvio),
    );
  }

  static String _texto(double valor) =>
      valor == valor.roundToDouble() ? valor.toInt().toString() : valor.toString().replaceAll('.', ',');

  /// Ex.: "média 0,36 a 0,54 m/s; DPR ≤ 15%".
  String get descricao {
    final media = minimoMs != null && maximoMs != null
        ? '${_texto(minimoMs!)} a ${_texto(maximoMs!)}'
        : minimoMs != null
            ? '> ${_texto(minimoMs!)}'
            : maximoMs != null
                ? '≤ ${_texto(maximoMs!)}'
                : '-';
    return 'média $media m/s${desvioMaxPct == null ? '' : '; DPR ≤ ${_texto(desvioMaxPct!)}%'}';
  }

  bool atende(double media, double? desvioPct) =>
      (minimoMs == null || (maximoMs == null ? media > minimoMs! : media >= minimoMs!)) &&
      (maximoMs == null || media <= maximoMs!) &&
      (desvioMaxPct == null || (desvioPct != null && desvioPct <= desvioMaxPct!));
}

class RegrasPesagem {
  const RegrasPesagem._();

  static const double velocidadeMinMs = 0.36;
  static const double velocidadeMaxMs = 0.54;
  static const double desvioRelativoMaxPct = 15;
  static const double integridadeMaxPct = 0.01;
  static const double paralelismoMaxGraus = 14;
  static const Map<String, dynamic> limiteRuidoPesagem = {'criterioMax': 85};

  static double? numero(String texto) => double.tryParse(texto.trim().replaceAll(',', '.'));

  /// Desvio-padrão amostral relativo (%) à média; null sem valores ou com média zero.
  static double? desvioPadraoRelativoPct(List<double> valores) {
    if (valores.isEmpty) return null;
    final media = valores.reduce((a, b) => a + b) / valores.length;
    if (media == 0) return null;
    final somaQuadrados = valores.fold<double>(0, (soma, valor) => soma + (valor - media) * (valor - media));
    final desvio = valores.length > 1 ? math.sqrt(somaQuadrados / (valores.length - 1)) : 0.0;
    return desvio / media * 100;
  }

  /// Critério sobre a média e o desvio relativo; null enquanto faltar algum ponto.
  static bool? velocidadeConforme(List<double?> velocidades, {CriterioVelocidade criterio = const CriterioVelocidade()}) {
    if (velocidades.isEmpty || velocidades.contains(null)) return null;
    final valores = velocidades.cast<double>();
    final media = valores.reduce((a, b) => a + b) / valores.length;
    return criterio.atende(media, desvioPadraoRelativoPct(valores));
  }

  /// Cada filtro (grupo de pontos) precisa atender o critério sozinho.
  static bool? velocidadeConformePorFiltro(List<List<double?>> grupos,
          {CriterioVelocidade criterio = const CriterioVelocidade()}) =>
      todosConformes([for (final grupo in grupos) velocidadeConforme(grupo, criterio: criterio)]);

  static List<VazaoFiltro> vazaoPorFiltro(List<MedicaoVelocidadeFiltro> medicoes) => [
        for (final medicao in medicoes) _vazao(medicao),
      ];

  static VazaoFiltro _vazao(MedicaoVelocidadeFiltro medicao) {
    if (medicao.velocidades.isEmpty) return const VazaoFiltro();
    final media = medicao.velocidades.reduce((a, b) => a + b) / medicao.velocidades.length;
    final area = CalculosPesagem.areaFiltroM2(medicao.dimensoes);
    return VazaoFiltro(
      mediaMs: media,
      areaM2: area,
      vazaoM3h: area == null ? null : CalculosPesagem.vazaoM3h(velocidadeMediaMs: media, areaM2: area),
    );
  }

  /// Todos os itens conformes; falha se algum falhar, null enquanto algum não tiver resposta.
  static bool? todosConformes(List<bool?> itens) {
    if (itens.isEmpty) return null;
    if (itens.contains(false)) return false;
    if (itens.contains(null)) return null;
    return true;
  }

  static bool? visualizacaoConforme(List<bool?> verificacoes) => todosConformes(verificacoes);

  /// Um novo ensaio após ações corretivas prevalece sobre a medição inicial.
  static bool? integridadeFinal({
    required List<double?> concentracoesPct,
    required List<bool?> resultadoParcial,
    bool? novoEnsaioConforme,
  }) {
    if (novoEnsaioConforme != null) return novoEnsaioConforme;
    final concentracoes = integridadeConforme(concentracoesPct);
    final parcial = todosConformes(resultadoParcial);
    if (concentracoes == null || parcial == null) return null;
    return concentracoes && parcial;
  }

  static bool? integridadeConforme(List<double?> concentracoesPct) {
    if (concentracoesPct.isEmpty || concentracoesPct.contains(null)) return null;
    return concentracoesPct.every((valor) => valor! <= integridadeMaxPct);
  }

  static bool? paralelismoConforme(List<double?> angulosGraus) {
    if (angulosGraus.isEmpty || angulosGraus.contains(null)) return null;
    return angulosGraus.every((valor) => valor! <= paralelismoMaxGraus);
  }
}
