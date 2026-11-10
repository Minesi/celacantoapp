import 'package:flutter_test/flutter_test.dart';

import 'package:celacantoapp/ensaio_model.dart';
import 'package:celacantoapp/norma_calculo_service.dart';
import 'package:celacantoapp/sala_model.dart';

SalaModel _sala(Map<String, Map<String, dynamic>> configEnsaios, {String nome = 'Corredor'}) => SalaModel(
      id: 'S1',
      nome: nome,
      area: 10,
      volume: 30,
      grau: GrauSala.d,
      configEnsaios: configEnsaios,
    );

void main() {
  final norma = NormaCalculoService();

  test('Capela repete os pontos da velocidade em cada abertura do visor', () {
    final capela = _sala({
      'velocidadeFluxo': {
        'pontos': '5',
        'aberturas': [
          {'abertura': '30', 'area': '0,30', 'minimo': '0,50', 'maximo': '0,70'},
          {'abertura': '15', 'area': '0,15', 'minimo': '0,70', 'maximo': ''},
        ],
      },
    }, nome: 'CAP 01');
    expect(norma.pontosExigidos(capela, TipoEnsaio.velocidadeFluxo), 10);
    final rotulos = norma.rotulosDosPontos(capela, TipoEnsaio.velocidadeFluxo);
    expect(rotulos.first, 'Abertura 30% — Ponto 1');
    expect(rotulos[5], 'Abertura 15% — Ponto 1');
    expect(rotulos.last, 'Abertura 15% — Ponto 5');
  });

  test('HVAC mede pressão e visualização uma vez por par de salas', () {
    final corredor = _sala({
      'pressao': {
        'pares': [
          {'menor': 'Compressão', 'minimo': '20', 'maximo': '30'},
          {'menor': 'Externo', 'minimo': '10', 'maximo': ''},
        ],
      },
    });
    expect(norma.pontosExigidos(corredor, TipoEnsaio.pressao), 2);
    expect(norma.pontosExigidos(corredor, TipoEnsaio.visualizacaoFluxo), 2);
    expect(norma.rotulosDosPontos(corredor, TipoEnsaio.pressao), ['Corredor → Compressão', 'Corredor → Externo']);
    expect(norma.filtrosDosPontos(corredor, TipoEnsaio.pressao), [null, null]);
  });

  test('temperatura e umidade usam os pontos da elaboração; indução tem um ponto', () {
    final sala = _sala({'temperaturaUmidade': {'pontos': '2'}});
    expect(norma.pontosExigidos(sala, TipoEnsaio.temperaturaUmidade), 2);
    expect(norma.pontosExigidos(sala, TipoEnsaio.inducaoContaminacao), 1);
    expect(norma.rotulosDosPontos(sala, TipoEnsaio.inducaoContaminacao), ['Penetração no lado limpo (%)']);
  });

  test('catálogo traz os ensaios de cada modelo do cliente', () {
    List<TipoEnsaio> doTipo(String tipo) => EnsaioModel.catalogoDoTipo(tipo).map((e) => e.tipo).toList();
    expect(doTipo(EnsaioModel.tipoCapelaExaustao), [
      TipoEnsaio.velocidadeFluxo,
      TipoEnsaio.nivelRuido,
      TipoEnsaio.luminosidade,
      TipoEnsaio.visualizacaoFluxo,
    ]);
    expect(doTipo(EnsaioModel.tipoCabineSegurancaBiologica), containsAll([
      TipoEnsaio.avaliacaoFiltragem,
      TipoEnsaio.integridadeFiltros,
      TipoEnsaio.contagemParticulas,
      TipoEnsaio.inducaoContaminacao,
    ]));
    expect(doTipo(EnsaioModel.tipoHvac), containsAll([
      TipoEnsaio.vazaoInsuflacao,
      TipoEnsaio.perdaCargaFiltros,
      TipoEnsaio.pressao,
      TipoEnsaio.temperaturaUmidade,
      TipoEnsaio.recuperacaoParticulas,
    ]));
    expect(EnsaioModel.tipoPesagem, 'Cabine de Pesagem');
  });
}
