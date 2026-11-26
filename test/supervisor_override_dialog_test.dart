import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:celacantoapp/supervisor_override_dialog.dart';

void main() {
  testWidgets('exige justificativa antes de tentar validar o TOTP', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SizedBox.shrink()),
      ),
    );

    final liberacaoFuture = solicitarLiberacaoSupervisor(
      context: tester.element(find.byType(SizedBox)),
      titulo: 'Calibração vencida',
      mensagem: 'A ferramenta está fora da validade.',
    );
    await tester.pumpAndSettle();

    expect(find.text('Justificativa do técnico'), findsOneWidget);
    expect(find.text('Sem internet'), findsNothing);
    await tester.tap(find.text('Autorizar'));
    await tester.pump();

    expect(find.text('Informe a justificativa do técnico para continuar.'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(await liberacaoFuture, isNull);
  });

  testWidgets('supervisor/admin só informa o motivo, sem código do autenticador', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox.shrink())));

    final liberacaoFuture = solicitarJustificativaUsoPrivilegiado(
      context: tester.element(find.byType(SizedBox)),
      titulo: 'Validade Expirada',
      mensagem: 'Calibração vencida.',
      usuarioUid: 'uid-admin',
      usuarioNome: 'Admin',
      usuarioEmail: 'admin@empresa.com',
      justificativa: 'Uso da ferramenta CP-001 com calibração vencida.',
    );
    await tester.pumpAndSettle();

    expect(find.text('Código do autenticador'), findsNothing);
    await tester.tap(find.text('Confirmar uso'));
    await tester.pump();
    expect(find.text('Informe o motivo para continuar.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Ensaio urgente');
    await tester.tap(find.text('Confirmar uso'));
    await tester.pumpAndSettle();

    final liberacao = await liberacaoFuture;
    expect(liberacao?.metodo, 'privilegio_perfil');
    expect(liberacao?.supervisorUid, 'uid-admin');
    expect(liberacao?.justificativa, contains('Ensaio urgente'));
  });
}
