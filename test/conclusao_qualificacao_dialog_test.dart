import 'package:celacantoapp/conclusao_qualificacao_dialog.dart';
import 'package:celacantoapp/relatorio/relatorio_documento.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Abre o diálogo, toca nas opções e emite; devolve a conclusão (null = botão bloqueado).
  Future<Map<String, dynamic>?> concluir(WidgetTester tester, List<String> toques, {bool comInformativo = true}) async {
    ConclusaoQualificacao? resposta;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async =>
              resposta = await perguntarConclusaoQualificacao(context, comInformativo: comInformativo),
          child: const Text('abrir'),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    for (final opcao in toques) {
      await tester.tap(find.text(opcao));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Emitir relatório'));
    await tester.pumpAndSettle();
    return resposta?.toMap();
  }

  testWidgets('Informativo vale sozinho', (tester) async {
    expect(await concluir(tester, ['Informativo']), {'cumpre': null, 'informativo': true, 'comentarios': ''});
  });

  testWidgets('Informativo aceita também Cumpre ou Não cumpre', (tester) async {
    expect(await concluir(tester, ['Informativo', 'Cumpre']), {'cumpre': true, 'informativo': true, 'comentarios': ''});
  });

  testWidgets('Informativo com Não cumpre, em qualquer ordem', (tester) async {
    expect(await concluir(tester, ['Não cumpre', 'Informativo']),
        {'cumpre': false, 'informativo': true, 'comentarios': ''});
  });

  testWidgets('a segunda marcação pode ser desfeita', (tester) async {
    expect(await concluir(tester, ['Informativo', 'Cumpre', 'Cumpre']),
        {'cumpre': null, 'informativo': true, 'comentarios': ''});
  });

  testWidgets('sem nenhuma marcação não emite', (tester) async {
    expect(await concluir(tester, []), isNull);
    expect(find.text('Conclusão da qualificação'), findsOneWidget);
  });

  testWidgets('fora do Nitrogênio não há Informativo', (tester) async {
    expect(await concluir(tester, ['Cumpre'], comInformativo: false), {'cumpre': true, 'comentarios': ''});
    expect(find.text('Informativo'), findsNothing);
  });
}
