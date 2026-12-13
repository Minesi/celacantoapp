import 'package:flutter_test/flutter_test.dart';
import 'package:celacantoapp/sincronizacao_projeto.dart';

void main() {
  Map<String, dynamic> entrada(String campo) => {'usuario': 't@x.com', 'dataHora': '2026-12-13T10:00:00', 'campo': campo};

  test('só envia os campos de campo que mudaram, nunca salas nem máquinas', () {
    final alteracoes = SincronizacaoProjeto.alteracoes(
      local: {
        'salas': [{'id': 's1', 'projetoId': 'p', 'qtdDifusores': null}],
        'handlingUnits': [{'id': 'h1'}],
        'pontosLeitura': [{'id': 'p1', 'valor05um': '12'}],
        'resultadosEnsaios': [{'id': 'r1', 'dados': {'media': 1}}],
        'ferramentasEscaneadas': {'Anemômetro': []},
        'paralelismo': null,
        'status': 'prontoParaCampo',
        'history': const [],
      },
      nuvem: {
        'salas': [{'id': 's1'}],
        'handlingUnits': const [],
        'pontosLeitura': [{'id': 'p1', 'valor05um': '10'}],
        'resultadosEnsaios': [{'id': 'r1', 'dados': {'media': 1.0}}],
        'ferramentasEscaneadas': {'Anemômetro': []},
        'status': 'prontoParaCampo',
        'history': const [],
      },
    );

    expect(alteracoes.campos.keys, ['pontosLeitura']);
    expect(alteracoes.historicoNovo, isEmpty);
  });

  test('histórico vai só com as entradas que a nuvem não tem', () {
    final alteracoes = SincronizacaoProjeto.alteracoes(
      local: {'history': [entrada('a'), entrada('b')], 'status': 'prontoParaCampo'},
      nuvem: {'history': [entrada('a')], 'status': 'prontoParaCampo'},
    );
    expect(alteracoes.historicoNovo, [entrada('b')]);
    expect(alteracoes.campos, isEmpty);
  });

  test('status só avança: aparelho atrasado não faz o relatório voltar', () {
    final avancou = SincronizacaoProjeto.alteracoes(
      local: {'status': 'emRevisao'},
      nuvem: {'status': 'prontoParaCampo'},
    );
    final atrasado = SincronizacaoProjeto.alteracoes(
      local: {'status': 'emRevisao'},
      nuvem: {'status': 'aprovadoElaborador'},
    );
    expect(avancou.campos['status'], 'emRevisao');
    expect(atrasado.campos.containsKey('status'), isFalse);
  });

  test('nuvem em aprovação ou aprovada', () {
    expect(SincronizacaoProjeto.nuvemJaAvancou('emRevisao'), isFalse);
    expect(SincronizacaoProjeto.nuvemJaAvancou('aprovadoElaborador'), isTrue);
    expect(SincronizacaoProjeto.nuvemAprovada('aprovado'), isTrue);
    expect(SincronizacaoProjeto.nuvemAprovada(null), isFalse);
  });
}
