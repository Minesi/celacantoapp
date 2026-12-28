import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:celacantoapp/atualizacao_windows_service.dart';
import 'package:celacantoapp/pasta_banco_desktop.dart';

void main() {
  group('versão mais nova', () {
    bool maisNova(String remota, int buildRemoto, String local, int buildLocal) => AtualizacaoWindowsService.ehMaisNova(
          versaoRemota: remota,
          buildRemoto: buildRemoto,
          versaoLocal: local,
          buildLocal: buildLocal,
        );

    test('compara número a número, não como texto', () {
      expect(maisNova('1.3.10', 10, '1.3.9', 9), isTrue);
      expect(maisNova('1.4.0', 7, '1.3.9', 9), isTrue);
      expect(maisNova('1.3.2', 6, '1.3.2', 6), isFalse);
      expect(maisNova('1.3.1', 5, '1.3.2', 6), isFalse, reason: 'nunca volta para uma versão antiga');
    });

    test('mesma versão com build maior também atualiza', () {
      expect(maisNova('1.3.2', 7, '1.3.2', 6), isTrue);
    });
  });

  test('manifesto incompleto ou sem https não gera atualização', () {
    const hash = 'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90';
    final valido = InfoAtualizacao.doJson({
      'versao': '1.3.2',
      'build': 6,
      'url': 'https://ocrion-eda2a.web.app/atualizacoes/windows/CelacantoRelatorios-Setup-1.3.2.exe',
      'sha256': hash.toUpperCase(),
    });
    expect(valido?.versao, '1.3.2');
    expect(valido?.sha256, hash);
    expect(InfoAtualizacao.doJson({'versao': '1.3.2', 'url': 'http://x/setup.exe', 'sha256': hash}), isNull);
    expect(InfoAtualizacao.doJson({'versao': '1.3.2', 'url': 'https://x/setup.exe', 'sha256': 'abc'}), isNull);
    expect(InfoAtualizacao.doJson({'url': 'https://x/setup.exe', 'sha256': hash}), isNull);
  });

  group('pasta do banco no computador', () {
    late Directory raiz;
    setUp(() async => raiz = await Directory.systemTemp.createTemp('pasta_banco_'));
    tearDown(() async => raiz.delete(recursive: true));

    test('copia o banco antigo (com o WAL) para a pasta nova e mantém o original', () async {
      final antiga = p.join(raiz.path, 'antiga');
      final nova = p.join(raiz.path, 'nova');
      await Directory(antiga).create();
      await File(p.join(antiga, 'banco.db')).writeAsString('dados');
      await File(p.join(antiga, 'banco.db-wal')).writeAsString('wal');

      final copiou = await PastaBancoDesktop.migrar(pastaAntiga: antiga, pastaNova: nova, nomeDoArquivo: 'banco.db');

      expect(copiou, isTrue);
      expect(await File(p.join(nova, 'banco.db')).readAsString(), 'dados');
      expect(await File(p.join(nova, 'banco.db-wal')).readAsString(), 'wal');
      expect(await File(p.join(antiga, 'banco.db')).exists(), isTrue);
    });

    test('não sobrescreve o banco que já está na pasta nova', () async {
      final antiga = p.join(raiz.path, 'antiga');
      final nova = p.join(raiz.path, 'nova');
      await Directory(antiga).create();
      await Directory(nova).create();
      await File(p.join(antiga, 'banco.db')).writeAsString('antigo');
      await File(p.join(nova, 'banco.db')).writeAsString('atual');

      final copiou = await PastaBancoDesktop.migrar(pastaAntiga: antiga, pastaNova: nova, nomeDoArquivo: 'banco.db');

      expect(copiou, isFalse);
      expect(await File(p.join(nova, 'banco.db')).readAsString(), 'atual');
    });

    test('sem banco antigo só cria a pasta nova', () async {
      final nova = p.join(raiz.path, 'nova');
      final copiou = await PastaBancoDesktop.migrar(
          pastaAntiga: p.join(raiz.path, 'nao_existe'), pastaNova: nova, nomeDoArquivo: 'banco.db');
      expect(copiou, isFalse);
      expect(await Directory(nova).exists(), isTrue);
    });

    test('procura o banco antigo também na instalação em Program Files e no VirtualStore', () {
      final pastas = PastaBancoDesktop.pastasAntigas({
        'ProgramFiles': r'C:\Program Files',
        'LOCALAPPDATA': r'C:\Users\u\AppData\Local',
      });
      expect(pastas, hasLength(3));
      expect(pastas[1], contains(p.join('Program Files', 'Celacanto Relatorios', '.dart_tool')));
      expect(pastas[2], contains(p.join('VirtualStore', 'Program Files', 'Celacanto Relatorios')));
      expect(PastaBancoDesktop.pastasAntigas(const {}), hasLength(1));
    });
  });
}
