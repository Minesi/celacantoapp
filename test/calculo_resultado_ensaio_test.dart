import 'package:flutter_test/flutter_test.dart';

import 'package:celacantoapp/calculo_resultado_ensaio.dart';
import 'package:celacantoapp/ensaio_model.dart';
import 'package:celacantoapp/sala_model.dart';

SalaModel _equipamento(Map<String, Map<String, dynamic>> configEnsaios) => SalaModel(
      id: 'S1',
      nome: 'FUV 01',
      area: 0,
      volume: 0,
      grau: GrauSala.d,
      configEnsaios: configEnsaios,
    );

List<Map<String, dynamic>> _pontos(TipoEnsaio tipo, List<String> valores, {String estado = 'repouso', String? secundario}) => [
      for (final (i, valor) in valores.indexed)
        {
          'id': 'P-${tipo.name}-$estado-$i',
          'salaId': 'S1',
          'ensaioTipo': tipo.name,
          'numeroPonto': i + 1,
          'estado': estado,
          'valor05um': valor,
          'valor5um': secundario ?? '',
        },
    ];

void main() {
  test('velocidade corrigida na revisão recalcula média, DPR e conformidade', () {
    final sala = _equipamento({
      'velocidadeFluxo': {'pontos': '4'},
    });
    final original = {
      'id': 'RESULTADO-S1-velocidadeFluxo',
      'conforme': true,
      'dados': {'media': 0.45, 'criterio': '0,36 a 0,54 m/s'},
    };
    final calculo = CalculoResultadoEnsaio.dosPontos(
      sala: sala,
      tipo: TipoEnsaio.velocidadeFluxo,
      tipoProjeto: EnsaioModel.tipoFluxoLaminar,
      // Um ponto corrigido de 0,45 para 0,95 leva a média para fora da faixa.
      pontos: _pontos(TipoEnsaio.velocidadeFluxo, ['0,45', '0,45', '0,45', '0,95']),
      dados: Map<String, dynamic>.from(original['dados'] as Map),
    );
    final recalculado = calculo.recalcularResultado(original);
    expect(recalculado['conforme'], isFalse);
    expect((recalculado['dados'] as Map)['media'], closeTo(0.575, 1e-9));
    expect((recalculado['dados'] as Map)['desvioPadraoRelativo'], isNotNull);
    expect((recalculado['dados'] as Map)['criterio'], '0,36 a 0,54 m/s', reason: 'os demais dados ficam');
  });

  test('ensaio marcado como Informativo continua sem conformidade depois da correção', () {
    final sala = _equipamento({
      'velocidadeFluxo': {'pontos': '2'},
    });
    final recalculado = CalculoResultadoEnsaio.dosPontos(
      sala: sala,
      tipo: TipoEnsaio.velocidadeFluxo,
      tipoProjeto: EnsaioModel.tipoFluxoLaminar,
      pontos: _pontos(TipoEnsaio.velocidadeFluxo, ['0,90', '0,95']),
    ).recalcularResultado({
      'conforme': null,
      'dados': {'informativo': true},
    });
    expect(recalculado['conforme'], isNull);
  });

  test('contagem em repouso e operação reprova quando um ponto corrigido passa do limite do estado', () {
    final sala = _equipamento({
      'contagemParticulas': {
        'pontos': '2',
        'estado': 'ambos',
        'criterioMax_repouso': '3520',
        'criterioMax5um_repouso': '20',
        'criterioMax_operacao': '3520',
        'criterioMax5um_operacao': '20',
      },
    });
    final pontos = [
      ..._pontos(TipoEnsaio.contagemParticulas, ['100', '120'], secundario: '0'),
      ..._pontos(TipoEnsaio.contagemParticulas, ['200', '9000'], estado: 'operacao', secundario: '0'),
    ];
    final recalculado = CalculoResultadoEnsaio.dosPontos(
      sala: sala,
      tipo: TipoEnsaio.contagemParticulas,
      tipoProjeto: EnsaioModel.tipoFluxoLaminar,
      pontos: pontos,
    ).recalcularResultado({'conforme': true, 'dados': <String, dynamic>{}});
    expect(recalculado['conforme'], isFalse);
  });

  test('visualização continua com as verificações do técnico e conformidade marcada à mão é mantida', () {
    final sala = _equipamento({});
    final visualizacao = CalculoResultadoEnsaio.dosPontos(
      sala: sala,
      tipo: TipoEnsaio.visualizacaoFluxo,
      tipoProjeto: EnsaioModel.tipoPesagem,
      pontos: _pontos(TipoEnsaio.visualizacaoFluxo, ['1: Conforme']),
      dados: {
        'verificacoesVisualizacao': [true, true, true],
      },
    ).recalcularResultado({
      'conforme': true,
      'dados': {
        'verificacoesVisualizacao': [true, true, true],
      },
    });
    expect(visualizacao['conforme'], isTrue);

    // HVAC: vazão sem critério na elaboração → o técnico marcou a conformidade.
    final hvac = SalaModel(id: 'S1', nome: 'Sala 1', area: 10, volume: 30, grau: GrauSala.c);
    final vazao = CalculoResultadoEnsaio.dosPontos(
      sala: hvac,
      tipo: TipoEnsaio.vazaoInsuflacao,
      tipoProjeto: EnsaioModel.tipoHvac,
      pontos: _pontos(TipoEnsaio.vazaoInsuflacao, ['500']),
    ).recalcularResultado({'conforme': false, 'dados': <String, dynamic>{}});
    expect(vazao['conforme'], isFalse);
  });
}
