import 'package:flutter_test/flutter_test.dart';

import 'package:celacantoapp/criterios_contagem.dart';
import 'package:celacantoapp/ensaio_model.dart';
import 'package:celacantoapp/filtro_model.dart';
import 'package:celacantoapp/norma_calculo_service.dart';
import 'package:celacantoapp/sala_model.dart';

SalaModel _equipamento(Map<String, Map<String, dynamic>> config) =>
    SalaModel(id: 'S1', nome: 'Fluxo Laminar 1', area: 0, volume: 0, grau: GrauSala.d, configEnsaios: config);

void main() {
  test('estados seguem a escolha da elaboração; sem escolha mede os dois', () {
    expect(EstadosMedicao.doConfig({'estado': 'repouso'}), ['repouso']);
    expect(EstadosMedicao.doConfig({'estado': 'operacao'}), ['operacao']);
    expect(EstadosMedicao.doConfig({'estado': 'ambos'}), ['repouso', 'operacao']);
    expect(EstadosMedicao.doConfig(null), ['repouso', 'operacao']);
  });

  test('ruído marcado como sem estado (Capela) não é medido por repouso/operação', () {
    final capela = _equipamento({'nivelRuido': {'pontos': '5', 'estado': 'unico'}});
    final norma = NormaCalculoService();
    expect(EstadosMedicao.aplicavelNaSala(capela, TipoEnsaio.nivelRuido), isFalse);
    expect(EstadosMedicao.daSala(capela, TipoEnsaio.nivelRuido), ['repouso']);
    expect(norma.pontosExigidosParaExecucao(capela, TipoEnsaio.nivelRuido), 5);

    final cabine = _equipamento({'nivelRuido': {'pontos': '5', 'estado': 'ambos'}});
    expect(EstadosMedicao.aplicavelNaSala(cabine, TipoEnsaio.nivelRuido), isTrue);
    expect(norma.pontosExigidosParaExecucao(cabine, TipoEnsaio.nivelRuido), 10);
  });

  test('limites da IN 35 por grau e estado e da ISO 14644-1', () {
    expect(ClassificacaoContagem.limites('Grau C', 'repouso'), {'criterioMax': 352000, 'criterioMax5um': 2930});
    expect(ClassificacaoContagem.limites('Grau C', 'operacao'), {'criterioMax': 3520000, 'criterioMax5um': 29300});
    expect(ClassificacaoContagem.limites('Grau D', 'operacao'), isEmpty);
    expect(ClassificacaoContagem.limites('ISO 7', 'operacao'), {'criterioMax': 352000, 'criterioMax5um': 2930});
    expect(ClassificacaoContagem.limites('ISO 5', 'repouso'), {'criterioMax': 3520});
  });

  test('limite digitado na elaboração prevalece sobre o da classificação', () {
    final sala = _equipamento({
      'contagemParticulas': {'classe_repouso': 'Grau C', 'criterioMax_repouso': '100000', 'criterioMax5um_repouso': ''},
    });
    expect(ClassificacaoContagem.criteriosDoEstado(sala, 'repouso'), {'criterioMax': '100000', 'criterioMax5um': 2930});
  });

  test('sala de HVAC sem classificação escolhida usa o grau da sala', () {
    final sala = SalaModel(id: 'S', nome: 'Sala', area: 10, volume: 30, grau: GrauSala.b, handlingUnitId: 'HU');
    expect(ClassificacaoContagem.criteriosDoEstado(sala, 'operacao'), {'criterioMax': 352000, 'criterioMax5um': 2930});
  });

  test('equipamento sem filtros usa os pontos definidos, repetidos por estado', () {
    final norma = NormaCalculoService();
    final sala = _equipamento({
      'avaliacaoFiltragem': {'pontos': '4'},
      'velocidadeFluxo': {'pontos': '9'},
      'contagemParticulas': {'pontos': '3', 'estado': 'ambos'},
      'nivelRuido': {'pontos': '5', 'estado': 'operacao'},
    });
    expect(norma.pontosExigidos(sala, TipoEnsaio.avaliacaoFiltragem), 4);
    expect(norma.pontosExigidos(sala, TipoEnsaio.velocidadeFluxo), 9);
    expect(norma.pontosExigidosParaExecucao(sala, TipoEnsaio.contagemParticulas), 6);
    expect(norma.pontosExigidosParaExecucao(sala, TipoEnsaio.nivelRuido), 5);
    expect(norma.rotulosDosPontos(sala, TipoEnsaio.velocidadeFluxo).last, 'Ponto 9');
  });

  test('HVAC continua com um ponto por unidade de filtro', () {
    final sala = SalaModel(
      id: 'S', nome: 'Sala', area: 10, volume: 30, grau: GrauSala.c, handlingUnitId: 'HU',
      filtros: [FiltroModel(id: 'F', tipo: TipoFiltro.h14, quantidade: 3, localizacao: LocalizacaoFiltro.terminal)],
    );
    expect(NormaCalculoService().pontosExigidos(sala, TipoEnsaio.integridadeFiltros), 3);
  });
}
