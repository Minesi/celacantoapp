import 'package:flutter_test/flutter_test.dart';
import 'package:celacantoapp/limpeza_cache_service.dart';

void main() {
  late List<String> chamadas;

  LimpezaCacheService servico({int pendentes = 0, bool servidorOk = true, bool downloadOk = true}) {
    return LimpezaCacheService(EtapasLimpezaCache(
      enviarPendencias: () async => chamadas.add('enviar'),
      contarPendentes: () async => pendentes,
      confirmarServidor: () async {
        chamadas.add('servidor');
        if (!servidorOk) throw Exception('offline');
      },
      apagarBancoLocal: () async => chamadas.add('apagar'),
      baixarDados: (aoAvancar) async {
        chamadas.add('baixar');
        aoAvancar('Baixando projetos...');
        if (!downloadOk) throw Exception('caiu');
        return '3 projeto(s) carregados da nuvem.';
      },
    ));
  }

  setUp(() => chamadas = []);

  test('envia pendências, confirma o servidor, apaga e baixa de novo', () async {
    final etapas = <String>[];
    final resultado = await servico().limparERecarregar(aoAvancar: etapas.add);

    expect(resultado.concluida, isTrue);
    expect(resultado.mensagem, contains('3 projeto(s)'));
    expect(chamadas, ['enviar', 'servidor', 'apagar', 'baixar']);
    expect(etapas, contains('Baixando projetos...'));
  });

  test('com dados de campo não enviados, nada é apagado', () async {
    final resultado = await servico(pendentes: 2).limparERecarregar();

    expect(resultado.concluida, isFalse);
    expect(resultado.mensagem, contains('2 projeto(s)'));
    expect(chamadas, isNot(contains('apagar')));
  });

  test('sem conexão com o servidor, nada é apagado', () async {
    final resultado = await servico(servidorOk: false).limparERecarregar();

    expect(resultado.concluida, isFalse);
    expect(chamadas, isNot(contains('apagar')));
  });

  test('download interrompido avisa que a recarga ficou incompleta', () async {
    final resultado = await servico(downloadOk: false).limparERecarregar();

    expect(resultado.concluida, isFalse);
    expect(resultado.mensagem, contains('download não terminou'));
  });
}
