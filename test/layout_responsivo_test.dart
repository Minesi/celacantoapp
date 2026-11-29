import 'package:celacantoapp/app_theme.dart';
import 'package:celacantoapp/auth_service.dart';
import 'package:celacantoapp/home_page.dart';
import 'package:celacantoapp/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

const _tamanhos = {
  'celular': Size(390, 844),
  'tablet em pé': Size(800, 1280),
  'tablet deitado': Size(1280, 800),
  'computador': Size(1920, 1080),
};

Future<void> _renderizar(WidgetTester tester, Size tamanho, Widget pagina) async {
  tester.view.physicalSize = tamanho;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(theme: AppTheme.claro, home: pagina));
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    PackageInfo.setMockInitialValues(
      appName: 'Celacanto',
      packageName: 'celacantoapp',
      version: '1.2.0',
      buildNumber: '1',
      buildSignature: '',
    );
    final mensageiro = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    mensageiro.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (_) async => ['wifi'],
    );
    mensageiro.setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(onListen: (_, _) {}),
    );
  });

  for (final MapEntry(key: nome, value: tamanho) in _tamanhos.entries) {
    testWidgets('login cabe na tela ($nome)', (tester) async {
      await _renderizar(tester, tamanho, const LoginPage());
      expect(tester.takeException(), isNull);
      expect(find.widgetWithText(ElevatedButton, 'Entrar'), findsOneWidget);
    });

    for (final perfil in PerfilUsuario.values) {
      testWidgets('menu principal de ${perfil.name} cabe na tela ($nome)', (tester) async {
        await _renderizar(
          tester,
          tamanho,
          HomePage(perfil: perfil, nomeUsuario: 'Usuário com nome bem comprido', emailUsuario: 'u@teste.local'),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Projetos Realizados'), findsOneWidget);
        final autenticadorVisivel = perfil == PerfilUsuario.admin || perfil == PerfilUsuario.supervisor;
        expect(find.text('Configuração do Autenticador'), autenticadorVisivel ? findsOneWidget : findsNothing);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
