// integration_test/manual_capturas_test.dart
//
// Percorre o app do início ao fim (login -> elaboração -> campo -> aprovação em 2 instâncias ->
// relatório -> telas de apoio) e salva uma imagem de cada tela em docs/manual_imagens/utilizacao/,
// usadas em docs/Manual_Utilizacao_Completo.md. Grava um projeto real no Firebase (área "MANUAL ...").
// Depois de rodar, gere o .docx com: python scripts/gerar_manual_docx.py
//
//   flutter test integration_test/manual_capturas_test.dart -d windows \
//     --dart-define=E2E_EMAIL=<admin> --dart-define=E2E_SENHA=<senha>

import 'dart:io';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:celacantoapp/firebase_options.dart';
import 'package:celacantoapp/main.dart' show MyApp;
import 'package:celacantoapp/sessao_local.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const email = String.fromEnvironment('E2E_EMAIL');
  const senha = String.fromEnvironment('E2E_SENHA');
  const semCredenciais = email == '' || senha == '';
  const nomeEmpresa = 'Celacanto';
  const tag = 'CEL-321';
  final marca = DateTime.now().millisecondsSinceEpoch;
  final area = 'MANUAL Sala Limpa 01 $marca';
  final equipamento = 'Fluxo Laminar Exemplo $marca';
  const tamanho = Size(1280, 800);

  final chave = GlobalKey();
  final pasta = Directory('docs/manual_imagens/utilizacao');
  var numero = 0;

  Future<void> aguardar(WidgetTester tester, Duration duracao) async {
    final limite = DateTime.now().add(duracao);
    while (DateTime.now().isBefore(limite)) {
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await tester.pump();
    }
  }

  Future<void> esperar(WidgetTester tester, Finder f, {Duration timeout = const Duration(seconds: 40)}) async {
    final limite = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(limite)) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await tester.pump();
      if (f.evaluate().isNotEmpty) return;
    }
    throw TestFailure('Tempo esgotado esperando por: $f');
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await aguardar(tester, const Duration(milliseconds: 700));
  }

  Future<void> escolher(WidgetTester tester, Finder dropdown, String opcao) async {
    await tocar(tester, dropdown);
    await tester.tap(find.text(opcao).last);
    await aguardar(tester, const Duration(milliseconds: 700));
  }

  Future<void> foto(WidgetTester tester, String nome) async {
    await aguardar(tester, const Duration(milliseconds: 500));
    final limite = chave.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final imagem = await limite.toImage(pixelRatio: 1.0);
    final bytes = (await imagem.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    numero++;
    await File('${pasta.path}/${numero.toString().padLeft(2, '0')}_$nome.png').writeAsBytes(bytes);
  }

  Future<void> voltarParaHome(WidgetTester tester) async {
    while (find.text('Menu principal').evaluate().isEmpty) {
      final voltar = find.byType(BackButton).evaluate().isNotEmpty ? find.byType(BackButton) : find.byIcon(Icons.arrow_back);
      await tocar(tester, voltar.first);
      final sair = find.text('Sair sem salvar');
      if (sair.evaluate().isNotEmpty) await tocar(tester, sair);
    }
  }

  Future<void> esperarSincronizacao(WidgetTester tester) async {
    final limite = DateTime.now().add(const Duration(seconds: 180));
    while (find.textContaining('Sincronizando').evaluate().isNotEmpty && DateTime.now().isBefore(limite)) {
      await aguardar(tester, const Duration(milliseconds: 500));
    }
  }

  Future<void> definirTela(WidgetTester tester, Size tela) async {
    // setSurfaceSize muda só a área desenhada; a view muda também o MediaQuery usado pelo layout.
    tester.view.physicalSize = tela;
    tester.view.devicePixelRatio = 1;
    await tester.binding.setSurfaceSize(tela);
  }

  setUpAll(() async {
    if (semCredenciais) return;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: true, cacheSizeBytes: -1);
    if (pasta.existsSync()) pasta.deleteSync(recursive: true);
    pasta.createSync(recursive: true);
  });

  testWidgets('capturas do manual', (tester) async {
    await definirTela(tester, tamanho);
    addTearDown(() {
      tester.view.reset();
      tester.binding.setSurfaceSize(null);
    });
    await const SessaoLocal().marcarEncerrada();
    await tester.pumpWidget(RepaintBoundary(key: chave, child: const MyApp()));
    await esperar(tester, find.text('Entrar'));

    // 1. Login
    final campos = find.byType(TextFormField);
    await tester.enterText(campos.at(0), email);
    await tester.enterText(campos.at(1), senha);
    await foto(tester, 'login');
    await tocar(tester, find.widgetWithText(ElevatedButton, 'Entrar'));
    await esperar(tester, find.text('Menu principal'));
    await aguardar(tester, const Duration(seconds: 2));
    await foto(tester, 'menu_principal');

    // 2. Elaboração
    await tocar(tester, find.text('Elaboração do Relatório'));
    await esperar(tester, find.text('Empresa Cliente'));
    await aguardar(tester, const Duration(seconds: 2));
    await foto(tester, 'elaboracao_vazia');
    final dropdowns = find.byType(DropdownButtonFormField<String>);
    await escolher(tester, dropdowns.at(0), nomeEmpresa);
    await escolher(tester, dropdowns.at(1), 'Fluxo Laminar');
    await tocar(tester, find.text('Nova identificação'));
    await esperar(tester, find.byType(AlertDialog));
    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), equipamento);
    await foto(tester, 'elaboracao_novo_equipamento');
    await tocar(tester, find.text('Criar'));
    await esperar(tester, find.text(equipamento));
    await tester.enterText(find.widgetWithText(TextField, 'Área / local de instalação do equipamento'), area);
    await tester.pump();
    await tocar(tester, find.text('Integridade de Filtros').first);
    await tocar(tester, find.text('Adicionar filtro'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Dimensões (mm)'), '1250 x 730');
    await tester.enterText(find.widgetWithText(TextFormField, 'Qtd.'), '2');
    await aguardar(tester, const Duration(milliseconds: 500));
    await tester.ensureVisible(find.text('Integridade de Filtros').first);
    await foto(tester, 'elaboracao_ensaios');
    await tester.ensureVisible(find.text('Concluir Elaboração'));
    await foto(tester, 'elaboracao_concluir');
    await tocar(tester, find.text('Concluir Elaboração'));
    await esperar(tester, find.text('Menu principal'));

    // 3. Utilização em campo
    await tocar(tester, find.text('Utilização do Relatório'));
    await esperar(tester, find.widgetWithText(TextField, 'Área'));
    await tester.enterText(find.widgetWithText(TextField, 'Área'), area);
    final cartao = find.descendant(of: find.byType(ListTile), matching: find.textContaining(area));
    await esperar(tester, cartao);
    await foto(tester, 'campo_lista');
    await tocar(tester, cartao.first);
    await esperar(tester, find.text('Ferramentas do relatório'));
    await foto(tester, 'campo_ferramentas');
    await tocar(tester, find.byIcon(Icons.keyboard).first);
    await esperar(tester, find.byType(AlertDialog));
    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), tag);
    await foto(tester, 'campo_digitar_tag');
    await tocar(tester, find.text('Validar'));
    await esperar(tester, find.descendant(of: find.byType(Chip), matching: find.text(tag)));
    await foto(tester, 'campo_ferramenta_validada');
    await tocar(tester, find.text('Continuar para as salas'));
    await esperar(tester, find.textContaining('Testes realizados'));
    await foto(tester, 'campo_execucao');

    final botaoEnsaio = find.textContaining('Integridade de Filtros (0/');
    await tocar(tester, botaoEnsaio.first);
    await esperar(tester, find.text('Concluir Ensaio'));
    await foto(tester, 'ensaio_vazio');
    await tester.enterText(find.widgetWithText(TextField, 'Filtro 1 (H14)'), '0.005');
    await tester.enterText(find.widgetWithText(TextField, 'Filtro 2 (H14)'), '0.008');
    await escolher(tester, find.byType(DropdownButtonFormField<String?>).first, 'Conforme');
    await foto(tester, 'ensaio_preenchido');
    await tocar(tester, find.text('Concluir Ensaio'));
    await esperar(tester, find.textContaining('Relatório já finalizado'));
    await foto(tester, 'campo_concluido');
    await voltarParaHome(tester);

    // 4. Aprovação em duas instâncias
    await tocar(tester, find.text('Projetos Realizados'));
    await esperar(tester, find.widgetWithText(TextField, 'Área'));
    await tester.enterText(find.widgetWithText(TextField, 'Área'), area);
    await esperar(tester, find.byIcon(Icons.rule), timeout: const Duration(seconds: 120));
    await esperarSincronizacao(tester);
    await foto(tester, 'projetos_em_revisao');
    await tocar(tester, find.byIcon(Icons.rule));
    await esperar(tester, find.text('Revisão dos Resultados'));
    await foto(tester, 'revisao_resultados');
    await tocar(tester, find.byIcon(Icons.edit_outlined).first);
    await esperar(tester, find.text('Editar ponto 1'));
    await foto(tester, 'revisao_corrigir_ponto');
    await tocar(tester, find.text('Cancelar').last);
    await tocar(tester, find.text('Continuar para aprovação'));
    await esperar(tester, find.text('Aprovar como elaborador?'));
    await foto(tester, 'aprovacao_elaborador');
    await tocar(tester, find.text('Aprovar'));
    await esperar(tester, find.byIcon(Icons.task_alt), timeout: const Duration(seconds: 120));
    await foto(tester, 'projetos_aguardando_supervisor');
    await tocar(tester, find.byIcon(Icons.task_alt));
    await esperar(tester, find.text('Revisão dos Resultados'));
    await tester.enterText(find.widgetWithText(TextField, 'Observações da revisão'), 'Resultados conferidos.');
    await tocar(tester, find.text('Continuar para aprovação'));
    await esperar(tester, find.text('Aprovar relatório?'));
    await foto(tester, 'aprovacao_supervisor');
    await tocar(tester, find.text('Aprovar definitivamente'));
    await esperar(tester, find.text('Conclusão da qualificação'));
    await tocar(tester, find.text('Cumpre'));
    await foto(tester, 'conclusao_qualificacao');
    await tocar(tester, find.text('Emitir relatório'));
    await esperar(tester, find.text('Relatório pronto'), timeout: const Duration(seconds: 330));
    await foto(tester, 'relatorio_pronto');
    await tocar(tester, find.text('Fechar'));
    await esperar(tester, find.byIcon(Icons.download_outlined), timeout: const Duration(seconds: 120));
    await foto(tester, 'projetos_aprovado');
    await voltarParaHome(tester);

    // 5. Telas de apoio
    for (final (menu, nome, espera) in [
      ('Gestão de Ferramentas', 'gestao_ferramentas', 'Cadastrar Nova Ferramenta Padrão'),
      ('Configuração do Autenticador', 'configuracao_autenticador', 'Autenticador de liberação'),
      ('Cadastrar Novo Usuário', 'cadastro_usuario', 'Cadastrar Novo Usuário'),
      ('Perfil', 'perfil', 'Alterar Senha de Acesso'),
    ]) {
      await tocar(tester, find.text(menu).first);
      await esperar(tester, find.text(espera));
      await aguardar(tester, const Duration(seconds: 2));
      await foto(tester, nome);
      await voltarParaHome(tester);
    }

    // 6. Mesmo menu em tablet em pé e celular
    for (final (nome, tamanhoTela) in [('menu_tablet', const Size(800, 1100)), ('menu_celular', const Size(400, 820))]) {
      await definirTela(tester, tamanhoTela);
      await aguardar(tester, const Duration(seconds: 1));
      await foto(tester, nome);
    }
  }, skip: semCredenciais);
}
