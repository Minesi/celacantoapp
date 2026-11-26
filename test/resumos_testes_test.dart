import 'package:flutter_test/flutter_test.dart';
import 'package:celacantoapp/ensaio_model.dart';
import 'package:celacantoapp/resumos_testes.dart';
import 'package:celacantoapp/teste_catalogo_model.dart';

void main() {
  TesteCatalogoModel registro(String chave, String resumo) =>
      TesteCatalogoModel(tipoEnsaio: chave, dominioEmpresa: 'd', resumo: resumo);

  test('resumo varia por tipo de projeto e usa o padrão da cliente', () {
    final visualizacaoFluxo = ResumosTestes.resumo(const {}, EnsaioModel.tipoFluxoLaminar, TipoEnsaio.visualizacaoFluxo);
    final visualizacaoHvac = ResumosTestes.resumo(const {}, EnsaioModel.tipoHvac, TipoEnsaio.visualizacaoFluxo);
    expect(visualizacaoFluxo, contains('visualizar o sentido do fluxo'));
    expect(visualizacaoHvac, contains('entre as salas classificadas'));
    expect(ResumosTestes.resumo(const {}, EnsaioModel.tipoAmostragem, TipoEnsaio.nivelRuido), contains('níveis de ruído'));
  });

  test('resumo salvo para o tipo vence o padrão; texto de teste antigo é ignorado', () {
    final catalogo = {
      ResumosTestes.chave(EnsaioModel.tipoFluxoLaminar, TipoEnsaio.luminosidade): registro('x', 'Resumo editado'),
      TipoEnsaio.inducaoContaminacao.name: registro('inducaoContaminacao', 'teste 1'),
      TipoEnsaio.quedaEnergia.name: registro('quedaEnergia', 'Resumo antigo'),
    };
    expect(ResumosTestes.resumo(catalogo, EnsaioModel.tipoFluxoLaminar, TipoEnsaio.luminosidade), 'Resumo editado');
    expect(ResumosTestes.resumo(catalogo, EnsaioModel.tipoFluxoLaminar, TipoEnsaio.inducaoContaminacao), '');
    expect(ResumosTestes.resumo(catalogo, EnsaioModel.tipoHvac, TipoEnsaio.quedaEnergia), 'Resumo antigo');
  });
}
