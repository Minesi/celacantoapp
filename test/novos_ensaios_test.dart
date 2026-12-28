import 'package:flutter_test/flutter_test.dart';

import 'package:celacantoapp/ensaio_model.dart';
import 'package:celacantoapp/filtro_model.dart';
import 'package:celacantoapp/norma_calculo_service.dart';
import 'package:celacantoapp/regras_analises.dart';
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

  test('Capela mede a pressão uma vez por par de ambientes, sem mudar a visualização do fluxo', () {
    final capela = _sala({
      'pressao': {
        'ambientes': [
          {'maior': 'Laboratório', 'menor': 'Corredor', 'minimo': '5', 'maximo': ''},
          {'maior': 'Corredor', 'menor': 'Externo', 'minimo': '', 'maximo': '15'},
        ],
      },
      'vazaoInsuflacao': {'pontos': '3', 'volumeSala': '100'},
    }, nome: 'CAP 01');
    expect(norma.pontosExigidos(capela, TipoEnsaio.pressao), 2);
    expect(norma.rotulosDosPontos(capela, TipoEnsaio.pressao), ['Laboratório → Corredor', 'Corredor → Externo']);
    expect(norma.pontosExigidos(capela, TipoEnsaio.visualizacaoFluxo), 1);
    expect(norma.pontosExigidos(capela, TipoEnsaio.vazaoInsuflacao), 3);
    final ensaiosDaCapela = EnsaioModel.catalogoDoTipo(EnsaioModel.tipoCapelaExaustao).map((e) => e.tipo);
    expect(ensaiosDaCapela, containsAll([TipoEnsaio.vazaoInsuflacao, TipoEnsaio.pressao]));
  });

  test('Fluxo Laminar com filtros cadastrados mede um ponto por filtro e a velocidade por filtro', () {
    final fluxo = SalaModel(
      id: 'S1',
      nome: 'FUV 03',
      area: 0,
      volume: 0,
      grau: GrauSala.d,
      filtros: [
        FiltroModel(id: 'F1', tipo: TipoFiltro.h14, quantidade: 1, localizacao: LocalizacaoFiltro.terminal, dimensoes: '1220 x 610 x 78'),
        FiltroModel(id: 'F2', tipo: TipoFiltro.h13, quantidade: 1, localizacao: LocalizacaoFiltro.terminal, dimensoes: '610 x 305 x 78'),
      ],
      configEnsaios: const {'velocidadeFluxo': {'pontos': '3'}},
    );
    expect(norma.pontosExigidos(fluxo, TipoEnsaio.avaliacaoFiltragem), 2);
    expect(norma.pontosExigidos(fluxo, TipoEnsaio.integridadeFiltros), 2);
    expect(norma.pontosExigidos(fluxo, TipoEnsaio.velocidadeFluxo), 6);
    expect(norma.rotulosDosPontos(fluxo, TipoEnsaio.velocidadeFluxo)[3], 'F2 (H13) — Ponto 1');
    expect(EnsaioModel.catalogoDoTipo(EnsaioModel.tipoFluxoLaminar).map((e) => e.tipo),
        contains(TipoEnsaio.inducaoContaminacao));
  });

  test('temperatura e umidade usam os pontos da elaboração; indução tem um ponto', () {
    final sala = _sala({'temperaturaUmidade': {'pontos': '2'}});
    expect(norma.pontosExigidos(sala, TipoEnsaio.temperaturaUmidade), 2);
    expect(norma.pontosExigidos(sala, TipoEnsaio.inducaoContaminacao), 1);
    expect(norma.rotulosDosPontos(sala, TipoEnsaio.inducaoContaminacao), ['Penetração no lado limpo (%)']);
  });

  test('catálogo traz os ensaios de cada modelo do cliente', () {
    List<TipoEnsaio> doTipo(String tipo) => EnsaioModel.catalogoDoTipo(tipo).map((e) => e.tipo).toList();
    // Mesma ordem dos anexos do modelo Word da Capela.
    expect(doTipo(EnsaioModel.tipoCapelaExaustao), [
      TipoEnsaio.velocidadeFluxo,
      TipoEnsaio.vazaoInsuflacao,
      TipoEnsaio.nivelRuido,
      TipoEnsaio.luminosidade,
      TipoEnsaio.pressao,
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
    // A Amostragem tem os mesmos oito ensaios da Pesagem e mede o ruído sem estado.
    expect(doTipo(EnsaioModel.tipoAmostragem), doTipo(EnsaioModel.tipoPesagem));
    expect(EnsaioModel.usaRegrasDaPesagem(EnsaioModel.tipoAmostragem), isTrue);
    expect(EnsaioModel.ruidoSemEstado(EnsaioModel.tipoAmostragem), isTrue);
    expect(EnsaioModel.ruidoSemEstado(EnsaioModel.tipoPesagem), isFalse);
    // Na elaboração as cabines ficam agrupadas em "Cabine"; o projeto guarda o subtipo.
    expect(EnsaioModel.tiposDaElaboracao, isNot(contains(EnsaioModel.tipoPesagem)));
    for (final subtipo in EnsaioModel.subtiposCabine.keys) {
      expect(EnsaioModel.grupoDoTipo(subtipo), EnsaioModel.tipoCabine);
      expect(EnsaioModel.tiposDeProjeto, contains(subtipo));
    }
    expect(EnsaioModel.grupoDoTipo(EnsaioModel.tipoHvac), EnsaioModel.tipoHvac);
  });

  group('análises por ponto de amostragem', () {
    final climatizado = _sala({
      'equipamento': {
        'pontosAmostragem': [
          {'ponto': 'Início BAG Room', 'amostra': '16305-1'},
          {'ponto': 'Sala de Operações', 'amostra': '16305-12'},
          {'ponto': 'Frente Portaria', 'amostra': '16306-17', 'externo': true},
        ],
      },
    }, nome: 'Bloco A');
    const microbiologia = TipoEnsaio.microbiologiaAr;

    test('campo tem um valor por ponto × parâmetro; o ponto externo só mede fungos e a I/E é calculada', () {
      expect(norma.pontosExigidos(climatizado, microbiologia), 7);
      final rotulos = norma.rotulosDosPontos(climatizado, microbiologia);
      expect(rotulos.take(3), [
        'Início BAG Room — Fungos (UFC/m³)',
        'Início BAG Room — Bactérias Mesófilas (UFC/m³)',
        'Início BAG Room — Fungos Patogênicos e Toxigênicos',
      ]);
      expect(rotulos.last, 'Frente Portaria — Fungos (UFC/m³)');
      expect(norma.pontosExigidosParaExecucao(climatizado, TipoEnsaio.dioxidoCarbono), 3);
      expect(norma.pontosExigidos(climatizado, TipoEnsaio.parametrosFisicosAr), 6);
    });

    test('conformidade usa a I/E e aceita resultados de laboratório como "<1"', () {
      final valores = ['18', '9', 'Ausente', '33', '7', 'Ausente', '32'];
      final relacoes = RegrasAnalises.relacoesIE(climatizado, microbiologia, valores);
      expect(relacoes.map((i, v) => MapEntry(i, v!.toStringAsFixed(2))), {0: '0.56', 1: '1.03'});
      expect(RegrasAnalises.conformeDoEnsaio(climatizado, microbiologia, valores), isTrue);
      // Fungos do externo muito baixos levam a I/E de 33 ÷ 20 = 1,65, acima de 1,5.
      expect(RegrasAnalises.conformeDoEnsaio(climatizado, microbiologia, [...valores.take(6), '<20']), isFalse);
      expect(RegrasAnalises.errosDosValores(climatizado, microbiologia, ['dezoito', ...valores.skip(1)]), hasLength(1));
      expect(RegrasAnalises.numero('<0,58 ppm'), 0.58);
    });

    test('fungos do ponto externo são só referência: critério N/A e sem julgamento', () {
      final externo = RegrasAnalises.celulas(climatizado, microbiologia).last.parametro;
      expect(externo.textoCriterio, 'N/A');
      expect(RegrasAnalises.celulas(climatizado, microbiologia).first.parametro.textoCriterio, '≤ 750 UFC/m³');
      expect(RegrasAnalises.conformeDoEnsaio(
          climatizado, microbiologia, ['18', '9', 'Ausente', '33', '7', 'Ausente', '900']), isTrue);
      expect(RegrasAnalises.conformeDoEnsaio(
          climatizado, microbiologia, ['800', '9', 'Ausente', '33', '7', 'Ausente', '900']), isFalse);
      // O CO₂ continua julgado no externo.
      expect(RegrasAnalises.conformeDoEnsaio(climatizado, TipoEnsaio.dioxidoCarbono, ['500', '500', '701']), isFalse);
    });

    test('Relação I/E é cortada em duas casas, como no relatório da cliente', () {
      expect([for (final f in ['14', '18', '22', '29', '32', '33']) RegrasAnalises.relacaoIE(f, '32')],
          [0.43, 0.56, 0.68, 0.90, 1.0, 1.03]);
      expect(RegrasAnalises.relacaoIE('1496', '1000'), 1.49);
      expect(RegrasAnalises.relacaoIE('57', '100'), 0.57);
    });

    test('parâmetros escolhidos e critérios editados na elaboração', () {
      final arComprimido = _sala({
        'equipamento': {
          'pontosAmostragem': [
            {'ponto': 'ARF-ARA-002', 'amostra': '20053278'},
          ],
        },
        'contaminantesGasosos': {
          'parametros': [
            {'chave': 'oxigenio'},
            {'chave': 'dioxidoCarbono', 'maximo': '100'},
          ],
        },
      });
      final parametros = RegrasAnalises.parametros(arComprimido, TipoEnsaio.contaminantesGasosos);
      expect(parametros.map((p) => p.textoCriterio), ['19,5 a 23,5 %', '≤ 100 ppm']);
      expect(RegrasAnalises.conformeDoEnsaio(arComprimido, TipoEnsaio.contaminantesGasosos, ['20,749', '92,204']), isTrue);
      expect(RegrasAnalises.conformeDoEnsaio(arComprimido, TipoEnsaio.contaminantesGasosos, ['20,749', '120']), isFalse);
      // Nitrogênio: tudo informativo, o ensaio não é julgado.
      final nitrogenio = _sala({
        'equipamento': {
          'pontosAmostragem': [
            {'ponto': 'PTN-356'},
          ],
        },
      });
      expect(RegrasAnalises.todosInformativos(nitrogenio, TipoEnsaio.gasesNitrogenio), isTrue);
      expect(RegrasAnalises.conformeDoEnsaio(
          nitrogenio, TipoEnsaio.gasesNitrogenio, ['17,1', '<0,58', '116', '99,99', 'Inodoro', 'Incolor']), isNull);
    });

    test('catálogo dos tipos de utilidades', () {
      List<TipoEnsaio> doTipo(String tipo) => EnsaioModel.catalogoDoTipo(tipo).map((e) => e.tipo).toList();
      expect(doTipo(EnsaioModel.tipoNitrogenio), [TipoEnsaio.particulasViaveis, TipoEnsaio.gasesNitrogenio]);
      expect(doTipo(EnsaioModel.tipoArComprimido), [TipoEnsaio.teorOleo, TipoEnsaio.contaminantesGasosos]);
      expect(doTipo(EnsaioModel.tipoArClimatizado), [
        TipoEnsaio.microbiologiaAr,
        TipoEnsaio.dioxidoCarbono,
        TipoEnsaio.parametrosFisicosAr,
        TipoEnsaio.materialParticulado,
      ]);
      expect(EnsaioModel.tiposDaElaboracao,
          containsAll([EnsaioModel.tipoNitrogenio, EnsaioModel.tipoArComprimido, EnsaioModel.tipoArClimatizado]));
    });
  });
}
