import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:celacantoapp/database_helper.dart';

void main() {
  final db = DatabaseHelper();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    DatabaseHelper.nomeDoArquivo = 'celacanto_sincronizacao_test.db';
  });

  setUp(() => db.recriarBancoLocal());

  Map<String, dynamic> projetoDaNuvem(String id, {String cnpj = '111', List pontos = const []}) => {
        'id': id,
        'cnpjEmpresa': cnpj,
        'tipoProjeto': 'Fluxo Laminar',
        'status': 'prontoParaCampo',
        'history': const [],
        'salas': const [],
        'handlingUnits': const [],
        'pontosLeitura': pontos,
        'resultadosEnsaios': const [],
      };

  Map<String, dynamic> ponto(String id, String projetoId, String valor) =>
      {'id': id, 'projetoId': projetoId, 'salaId': 's1', 'ensaioTipo': 'contagemParticulas', 'valor05um': valor};

  Future<Map<String, dynamic>> projeto(String id) async =>
      (await db.getProjetos()).firstWhere((p) => p['id'] == id);

  test('leitura gravada em campo deixa o projeto pendente', () async {
    await db.insertProjetoSincronizado(projetoDaNuvem('P1'));
    expect((await projeto('P1'))['sincronizado'], 1);

    await db.insertPontoLeitura(ponto('PT1', 'P1', '15'));

    expect((await projeto('P1'))['sincronizado'], 0);
    expect(await db.idsProjetosPendentes(), {'P1'});
  });

  test('ferramentas e status alterados no aparelho também ficam pendentes', () async {
    await db.insertProjetoSincronizado(projetoDaNuvem('P1'));
    await db.atualizarFerramentasEscaneadasProjeto('P1', {'Anemômetro': []});
    expect((await projeto('P1'))['sincronizado'], 0);

    await db.insertProjetoSincronizado(projetoDaNuvem('P2'));
    await db.atualizarStatusEHistoricoProjeto('P2', novoStatus: 'emRevisao', historicoCompleto: const []);
    expect((await projeto('P2'))['sincronizado'], 0);
  });

  test('download da nuvem não sobrescreve projeto com leituras ainda não enviadas', () async {
    await db.insertProjetoSincronizado(projetoDaNuvem('P1', pontos: [ponto('PT1', 'P1', '10')]));
    await db.insertPontoLeitura(ponto('PT1', 'P1', '99')); // corrigido sem internet

    final gravou = await db.insertProjetoSincronizado(projetoDaNuvem('P1', pontos: [ponto('PT1', 'P1', '10')]));

    expect(gravou, isFalse);
    final pontos = await db.getPontosLeituraPorProjeto('P1');
    expect(pontos.single['valor05um'], '99');
    expect((await projeto('P1'))['sincronizado'], 0);
  });

  test('download de projeto já enviado segue a nuvem, inclusive pontos apagados lá', () async {
    await db.insertProjetoSincronizado(
      projetoDaNuvem('P1', pontos: [ponto('PT1', 'P1', '10'), ponto('PT2', 'P1', '11')]),
    );

    await db.insertProjetoSincronizado(projetoDaNuvem('P1', pontos: [ponto('PT1', 'P1', '12')]));

    final pontos = await db.getPontosLeituraPorProjeto('P1');
    expect(pontos.map((p) => p['id']), ['PT1']);
    expect(pontos.single['valor05um'], '12');
    expect((await projeto('P1'))['sincronizado'], 1);
  });

  test('projeto removido da nuvem some do aparelho; pendente e de outra empresa ficam', () async {
    await db.insertProjetoSincronizado(projetoDaNuvem('REMOVIDO', pontos: [ponto('PT1', 'REMOVIDO', '1')]));
    await db.insertProjetoSincronizado(projetoDaNuvem('MANTIDO'));
    await db.insertProjetoSincronizado(projetoDaNuvem('PENDENTE'));
    await db.insertPontoLeitura(ponto('PT2', 'PENDENTE', '5'));
    await db.insertProjetoSincronizado(projetoDaNuvem('OUTRA', cnpj: '222'));

    final removidos = await db.removerProjetosAusentesDaNuvem(idsNaNuvem: {'MANTIDO'}, cnpjs: {'111'});

    expect(removidos, 1);
    final ids = (await db.getProjetos()).map((p) => p['id']).toSet();
    expect(ids, {'MANTIDO', 'PENDENTE', 'OUTRA'});
    expect(await db.getPontosLeituraPorProjeto('REMOVIDO'), isEmpty);
  });

  test('aparelho na versão 10 ganha a coluna versaoLocal ao atualizar', () async {
    final banco = await db.database;
    await banco.execute('ALTER TABLE projetos DROP COLUMN versaoLocal');
    await banco.execute('PRAGMA user_version = 10');
    await db.fecharBanco();

    final atualizado = await db.database;
    final colunas = (await atualizado.rawQuery('PRAGMA table_info(projetos)')).map((c) => c['name']);
    expect(colunas, contains('versaoLocal'));
  });
}
