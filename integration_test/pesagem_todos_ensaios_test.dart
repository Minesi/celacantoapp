// E2E da Cabine de Pesagem (padrão) ou da Cabine de Amostragem com os oito ensaios selecionados.
// Executar a partir da raiz do projeto:
// flutter test integration_test/pesagem_todos_ensaios_test.dart -d windows --dart-define=E2E_EMAIL=<admin> --dart-define=E2E_SENHA=<senha>
// Amostragem: acrescente --dart-define=E2E_TIPO=amostragem (ruído sem estado, contagem Grau A).

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:celacantoapp/database_helper.dart';
import 'package:celacantoapp/firebase_options.dart';
import 'package:celacantoapp/main.dart' show MyApp;
import 'package:celacantoapp/sessao_local.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const emailTeste = String.fromEnvironment('E2E_EMAIL');
  const senhaTeste = String.fromEnvironment('E2E_SENHA');
  const e2eAndroid = bool.fromEnvironment('E2E_ANDROID');
  const cnpjEmpresaTeste = '11.222.333/0001-81';
  const nomeFantasiaTeste = 'EMPRESA TESTE AUTOMATIZADO';
  const ehAmostragem = String.fromEnvironment('E2E_TIPO') == 'amostragem';
  const rotuloTipo = ehAmostragem ? 'Amostragem' : 'Pesagem';
  const tipoProjeto = ehAmostragem ? 'Cabine de Amostragem' : 'Cabine de Pesagem';
  // A Amostragem mede o ruído numa única série; a Pesagem, em repouso e em operação.
  const pontosRuido = ehAmostragem ? 5 : 10;
  const classeContagem = ehAmostragem ? 'Grau A' : 'Grau C';
  // Pontos exigidos por ensaio: contagem conta dois estados (e o ruído também, na Pesagem).
  const totalExigido = 15 + pontosRuido;
  final semCredenciais = emailTeste.isEmpty || senhaTeste.isEmpty;
  final dominioTeste = emailTeste.split('@').last.toLowerCase();
  final marca = DateTime.now().millisecondsSinceEpoch;
  final sufixoTag = ehAmostragem ? 'AMO' : 'PES';
  final nomeSistemaTeste = 'SISTEMA ${rotuloTipo.toUpperCase()} E2E $marca';
  final areaTeste = 'AREA ${rotuloTipo.toUpperCase()} E2E $marca';
  final repaintKey = GlobalKey();
  final screenshotsDir = Directory(
    '${Directory.systemTemp.path}${Platform.pathSeparator}celacanto-e2e-${rotuloTipo.toLowerCase()}-$marca',
  );
  final passos = <String>[];
  final tags = <String, String>{
    'Manômetro': 'MAN-$sufixoTag-E2E-$marca',
    'Anemômetro': 'ANE-$sufixoTag-E2E-$marca',
    'Fotômetro': 'FOT-$sufixoTag-E2E-$marca',
    'Decibelímetro': 'DEC-$sufixoTag-E2E-$marca',
    'Luxímetro': 'LUX-$sufixoTag-E2E-$marca',
    'Máquina de Fumaça': 'FUM-$sufixoTag-E2E-$marca',
    'Contador de Partículas': 'CNT-$sufixoTag-E2E-$marca',
  };
  final fotoFake = File(
    '${Directory.systemTemp.path}${Platform.pathSeparator}celacanto-$sufixoTag-e2e-$marca.png',
  );
  var numeroPasso = 0;
  String? projetoIdExecucao;
  String? registroEmail;

  Future<void> waitFor(
    WidgetTester tester,
    Finder finder, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final limite = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(limite)) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await tester.pump();
      if (finder.evaluate().isNotEmpty) return;
    }
    throw TestFailure('Tempo esgotado esperando por: $finder');
  }

  Future<void> aguardar(WidgetTester tester, Duration duracao) async {
    final limite = DateTime.now().add(duracao);
    while (DateTime.now().isBefore(limite)) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await tester.pump();
    }
  }

  Future<void> aguardarSincronizacao(WidgetTester tester) async {
    final limite = DateTime.now().add(const Duration(minutes: 3));
    while (DateTime.now().isBefore(limite)) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await tester.pump();
      if (find.textContaining('Sincronizando').evaluate().isEmpty) return;
    }
    throw TestFailure('Sincronização de projetos não terminou');
  }

  Future<void> tocar(WidgetTester tester, Finder finder) async {
    await waitFor(tester, finder);
    await tester.ensureVisible(finder);
    final limite = DateTime.now().add(const Duration(seconds: 10));
    while (DateTime.now().isBefore(limite)) {
      await tester.pump();
      if (finder.hitTestable().evaluate().isNotEmpty) {
        await tester.tap(finder);
        await aguardar(tester, const Duration(milliseconds: 600));
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    throw TestFailure('Alvo não ficou tocável: $finder');
  }

  Future<void> escolherNoDropdown(
    WidgetTester tester,
    Finder dropdown,
    String opcao,
  ) async {
    await tocar(tester, dropdown);
    await tester.tap(find.text(opcao).last);
    await aguardar(tester, const Duration(milliseconds: 600));
  }

  Finder campoFormulario(String label) =>
      find.widgetWithText(TextFormField, label);

  // Rótulo exato: evita casar "Ponto 1" dentro de "L (mm) — Ponto 1".
  Finder campoPorRotulo(String rotulo) => find.byWidgetPredicate((widget) {
    return widget is TextField && widget.decoration?.labelText == rotulo;
  });

  Finder dropdownComRotulo(String label) => find.byWidgetPredicate((widget) {
    return widget is DropdownButtonFormField &&
        widget.decoration.labelText == label;
  });

  Future<void> preencherCampo(
    WidgetTester tester,
    Finder campo,
    String valor,
  ) async {
    expect(campo, findsOneWidget, reason: 'Campo não encontrado: $campo');
    await tester.ensureVisible(campo);
    await tester.enterText(campo, valor);
    await aguardar(tester, const Duration(milliseconds: 200));
  }

  void anotar(
    String verificacao, {
    String resultado = 'OK',
    String evidencia = '-',
  }) {
    numeroPasso++;
    passos.add(
      '| ${numeroPasso.toString().padLeft(2, '0')} | $verificacao | $resultado | $evidencia |',
    );
  }

  Future<void> capturar(
    WidgetTester tester,
    String rotulo,
    String verificacao, {
    String resultado = 'OK',
  }) async {
    await aguardar(tester, const Duration(milliseconds: 300));
    final boundary =
        repaintKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final imagem = await boundary.toImage(pixelRatio: 1.0);
    final bytes = (await imagem.toByteData(
      format: ui.ImageByteFormat.png,
    ))!.buffer.asUint8List();
    final nome = '${(numeroPasso + 1).toString().padLeft(2, '0')}_$rotulo.png';
    await File('${screenshotsDir.path}/$nome').writeAsBytes(bytes);
    anotar(verificacao, resultado: resultado, evidencia: nome);
  }

  Future<Map<String, dynamic>> projetoDoTeste() async {
    final projetos = await DatabaseHelper().getProjetos();
    final doTeste = projetos
        .where((projeto) => projeto['area'] == areaTeste)
        .toList();
    expect(
      doTeste,
      hasLength(1),
      reason: 'Deve existir exatamente um projeto para a área do teste',
    );
    return doTeste.single;
  }

  Future<void> aguardarStatus(
    String status, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final limite = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(limite)) {
      if ((await projetoDoTeste())['status'] == status) return;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    throw TestFailure('Projeto não chegou ao status $status');
  }

  // Sem espaço entre tags removidas: runs do Word que dividem uma palavra continuam juntas.
  String textoDoDocx(File arquivo) {
    final zip = ZipDecoder().decodeBytes(arquivo.readAsBytesSync());
    final partes = zip.files
        .where((item) => RegExp(r'^word/(document|header\d+|footer\d+)\.xml$').hasMatch(item.name))
        .toList();
    expect(partes, isNotEmpty, reason: 'DOCX sem word/document.xml');
    return partes
        .map((item) => utf8.decode(item.content as List<int>).replaceAll(RegExp(r'<[^>]+>'), ''))
        .join(' ');
  }

  Future<void> selecionarConforme(WidgetTester tester) async {
    await escolherNoDropdown(
      tester,
      dropdownComRotulo('Conformidade'),
      'Conforme',
    );
  }

  Future<void> anexarFoto(WidgetTester tester) async {
    await tocar(tester, find.text('Anexar Foto de Evidência'));
    await waitFor(tester, find.text('Foto Anexada ✓'));
  }

  Future<void> abrirEnsaio(WidgetTester tester, String rotuloChip) async {
    await tocar(tester, find.widgetWithText(ActionChip, rotuloChip));
    await waitFor(tester, find.text('Concluir Ensaio'));
  }

  Future<void> concluirEnsaio(WidgetTester tester, int realizadosDepois) async {
    await tocar(tester, find.text('Concluir Ensaio'));
    await waitFor(
      tester,
      find.text('Testes realizados: $realizadosDepois de $totalExigido'),
    );
  }

  setUpAll(() async {
    if (semCredenciais) return;
    if (Platform.isWindows || Platform.isLinux) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: -1,
    );

    if (screenshotsDir.existsSync()) screenshotsDir.deleteSync(recursive: true);
    screenshotsDir.createSync(recursive: true);
    const pngFake =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
    await fotoFake.writeAsBytes(base64Decode(pngFake));

    final db = DatabaseHelper();
    await db.insertEmpresa({
      'cnpj': cnpjEmpresaTeste,
      'razaoSocial': 'Empresa Teste Automatizado LTDA',
      'nomeFantasia': nomeFantasiaTeste,
      'dominio_empresa': dominioTeste,
    });
    for (final entrada in tags.entries) {
      if (entrada.key == 'Máquina de Fumaça') continue;
      await db.insertInstrumento({
        'id': 'teste-${entrada.value}',
        'tipo': entrada.key,
        'tag': entrada.value,
        'numeroSerie': 'SN-${entrada.value}',
        'numeroCertificado': 'CERT-${entrada.value}',
        'validade': '12/2030',
        'estaValido': 1,
        'dominio_empresa': dominioTeste,
      });
    }
  });

  tearDownAll(() async {
    if (fotoFake.existsSync()) {
      try {
        await fotoFake.delete();
      } on FileSystemException {
        // O arquivo pode já ter sido removido pelo fluxo de encerramento.
      }
    }
    if (semCredenciais) return;
    final relatorio = StringBuffer()
      ..writeln('# Execução E2E — $tipoProjeto com os oito ensaios')
      ..writeln()
      ..writeln('Data/Hora: ${DateTime.now()}  ')
      ..writeln('Usuário: $emailTeste  ')
      ..writeln('Área do teste: $areaTeste  ')
      ..writeln('Projeto: ${projetoIdExecucao ?? '-'}  ')
      ..writeln('Registro de e-mail: ${registroEmail ?? '-'}')
      ..writeln()
      ..writeln('| # | Verificação | Resultado | Evidência |')
      ..writeln('|---|---|---|---|')
      ..writeln(passos.join('\n'));
    await File(
      '${screenshotsDir.path}/RELATORIO_EXECUCAO.md',
    ).writeAsString(relatorio.toString());
  });

  testWidgets('$rotuloTipo: executa os oito ensaios, aprova e emite DOCX', (
    tester,
  ) async {
    final alvoDesktop = defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS;
    if (!e2eAndroid && alvoDesktop) {
      await tester.binding.setSurfaceSize(const Size(1400, 2200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
    }

    Future<String?> capturadorFotoFake(BuildContext _) async => fotoFake.path;

    // A sessão agora é mantida entre aberturas do app; o teste precisa começar na tela de login.
    await const SessaoLocal().marcarEncerrada();
    await tester.pumpWidget(
      RepaintBoundary(
        key: repaintKey,
        child: MyApp(capturadorFoto: capturadorFotoFake),
      ),
    );
    await aguardar(tester, const Duration(milliseconds: 500));

    final camposLogin = find.byType(TextFormField);
    await tester.enterText(camposLogin.at(0), emailTeste);
    await tester.enterText(camposLogin.at(1), senhaTeste);
    await tocar(tester, find.widgetWithText(ElevatedButton, 'Entrar'));
    await waitFor(tester, find.text('Utilização do Relatório'));
    await capturar(tester, 'home', 'Login do usuário E2E');

    final empresas = await FirebaseFirestore.instance
        .collection('empresas')
        .where('cnpj', isEqualTo: cnpjEmpresaTeste)
        .limit(1)
        .get();
    expect(
      empresas.docs,
      isNotEmpty,
      reason: 'A empresa do teste precisa existir no Firestore',
    );
    final empresaNuvem = empresas.docs.single.data();
    final nomeEmpresaNuvem =
        (empresaNuvem['nome_fantasia'] ??
                empresaNuvem['nomeFantasia'] ??
                cnpjEmpresaTeste)
            .toString();

    await tocar(tester, find.text('Elaboração do Relatório'));
    await waitFor(tester, find.text('Empresa Cliente'));
    final dropdownsTexto = find.byType(DropdownButtonFormField<String>);
    await escolherNoDropdown(tester, dropdownsTexto.at(0), nomeFantasiaTeste);
    await escolherNoDropdown(tester, dropdownsTexto.at(1), 'Cabine');
    await escolherNoDropdown(tester, dropdownComRotulo('Tipo de cabine'), rotuloTipo);
    await tester.enterText(
      find.widgetWithText(TextField, 'Área / local de instalação do equipamento'),
      areaTeste,
    );
    await tester.pump();

    await tocar(tester, find.text('Nova identificação'));
    await waitFor(tester, find.byType(AlertDialog));
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      nomeSistemaTeste,
    );
    await tocar(tester, find.text('Criar'));
    await waitFor(tester, find.text(nomeSistemaTeste));

    const nomesEnsaios = [
      'Avaliação do Sistema de Filtragem',
      'Velocidade e Uniformidade do Fluxo de Ar',
      'Integridade de Filtros',
      'Nível de Ruído',
      'Luminosidade',
      'Paralelismo do Fluxo de Ar',
      'Visualização do Fluxo de Ar',
      'Contagem de Partículas',
    ];
    for (final nomeEnsaio in nomesEnsaios) {
      final checkbox = find.widgetWithText(CheckboxListTile, nomeEnsaio);
      await waitFor(tester, checkbox);
      await tocar(tester, checkbox);
    }

    // Campos "Pontos" na ordem do catálogo: avaliação, velocidade, integridade, ruído,
    // luminosidade, paralelismo e contagem (a visualização não pede quantidade).
    final pontosConfig = campoFormulario('Pontos');
    expect(pontosConfig, findsNWidgets(7));
    const pontosPorEnsaio = ['1', '1', '1', '5', '5', '4', '1'];
    for (var indice = 0; indice < pontosPorEnsaio.length; indice++) {
      await preencherCampo(
        tester,
        pontosConfig.at(indice),
        pontosPorEnsaio[indice],
      );
    }
    // Um único filtro por ensaio; as dimensões dão a área e a vazão do anexo 2.
    for (final (rotulo, valor) in const [('Filtro', 'HEPA H14'), ('Dimensões do filtro (mm)', '610x610')]) {
      final campos = campoFormulario(rotulo);
      expect(campos, findsNWidgets(3));
      for (var indice = 0; indice < 3; indice++) {
        await preencherCampo(tester, campos.at(indice), valor);
      }
    }
    // Contagem nos dois estados (e o ruído, na Pesagem); Grau C na Pesagem e Grau A na Amostragem.
    final estados = dropdownComRotulo('Estado');
    expect(estados, findsNWidgets(ehAmostragem ? 1 : 2));
    for (var indice = 0; indice < (ehAmostragem ? 1 : 2); indice++) {
      await escolherNoDropdown(tester, estados.at(indice), 'Repouso e Operação');
    }
    await escolherNoDropdown(tester, dropdownComRotulo('Classificação (Repouso)'), classeContagem);
    await escolherNoDropdown(tester, dropdownComRotulo('Classificação (Operação)'), classeContagem);
    await capturar(
      tester,
      'elaboracao_oito_ensaios',
      'Elaboração da $rotuloTipo com os oito ensaios, $classeContagem e o filtro HEPA H14',
    );

    await tocar(tester, find.text('Concluir Elaboração'));
    await waitFor(tester, find.text('Projetos Realizados'));

    final db = DatabaseHelper();
    final projeto = await projetoDoTeste();
    final projetoId = projeto['id'].toString();
    projetoIdExecucao = projetoId;
    expect(projeto['status'], 'prontoParaCampo');
    expect(projeto['tipoProjeto'], tipoProjeto);
    expect(
      List<String>.from(jsonDecode(projeto['ensaiosSelecionados'].toString())),
      containsAll(const [
        'avaliacaoFiltragem',
        'velocidadeFluxo',
        'integridadeFiltros',
        'nivelRuido',
        'luminosidade',
        'paralelismoFluxo',
        'visualizacaoFluxo',
        'contagemParticulas',
      ]),
    );
    final salas = await db.getSalasComFiltrosPorProjeto(projetoId);
    final handlingUnits = await db.getHandlingUnitsPorProjeto(projetoId);
    expect(handlingUnits, isEmpty);
    expect(salas.single['nome'], nomeSistemaTeste);
    final configEnsaios = Map<String, dynamic>.from(
      salas.single['configEnsaios'] as Map,
    );
    expect(configEnsaios['nivelRuido']['pontos'].toString(), '5');
    expect(configEnsaios['nivelRuido']['estado'], ehAmostragem ? 'unico' : 'ambos');
    expect(configEnsaios['velocidadeFluxo'].containsKey('mediaEsperada'), isFalse);
    expect(configEnsaios['velocidadeFluxo']['dimensoesFiltro'], '610x610');
    expect(configEnsaios['contagemParticulas']['classe_operacao'], classeContagem);
    anotar(
      'Projeto $projetoId pronto para campo com a $rotuloTipo, oito ensaios, $classeContagem e o filtro HEPA H14',
    );

    await tocar(tester, find.text('Utilização do Relatório'));
    await waitFor(tester, find.widgetWithText(TextField, 'Área'));
    await tester.enterText(find.widgetWithText(TextField, 'Área'), areaTeste);
    final cardDoProjeto = find.descendant(
      of: find.byType(ListTile),
      matching: find.textContaining(areaTeste),
    );
    await waitFor(tester, cardDoProjeto);
    await tocar(tester, cardDoProjeto.first);
    await waitFor(tester, find.text('Ferramentas do relatório'));

    Future<void> digitarTag(String tipo) async {
      final card = find
          .ancestor(of: find.text(tipo), matching: find.byType(Card))
          .first;
      final teclado = find.descendant(
        of: card,
        matching: find.byIcon(Icons.keyboard),
      );
      await tocar(tester, teclado);
      await waitFor(tester, find.text('Digitar TAG para $tipo'));
      final campo = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(campo, tags[tipo]!);
      await tocar(tester, find.text('Validar'));
      await waitFor(tester, find.text(tags[tipo]!));
    }

    for (final tipo in tags.keys) {
      await digitarTag(tipo);
    }
    await tocar(tester, find.text('Continuar para as salas'));
    await waitFor(tester, find.text('Testes realizados: 0 de $totalExigido'));
    anotar('Sete tipos de instrumento vinculados para os oito ensaios');

    // Avaliação: perda de carga do filtro (Pa), conforme manual.
    await abrirEnsaio(tester, 'Avaliação do Sistema de Filtragem (0/1)');
    await preencherCampo(tester, campoPorRotulo('Ponto 1'), '250');
    await selecionarConforme(tester);
    await concluirEnsaio(tester, 1);

    // Velocidade: média 0,46 m/s, dentro de 0,36–0,54 e desvio zero.
    await abrirEnsaio(tester, 'Velocidade e Uniformidade do Fluxo de Ar (0/1)');
    await preencherCampo(tester, campoPorRotulo('Ponto 1'), '0,46');
    await selecionarConforme(tester);
    await concluirEnsaio(tester, 2);

    // Integridade: concentração 0,006% (limite 0,01%) e resultado parcial conforme.
    await abrirEnsaio(tester, 'Integridade de Filtros (0/1)');
    await preencherCampo(tester, campoPorRotulo('Ponto 1'), '0,006');
    for (final parcial in const [
      'Assentamento do filtro',
      'Estrutura do filtro',
      'Meio filtrante',
    ]) {
      await escolherNoDropdown(tester, dropdownComRotulo(parcial), 'Conforme');
    }
    await selecionarConforme(tester);
    await concluirEnsaio(tester, 3);

    // Ruído, limite 85 dB: na Pesagem 5 pontos em repouso e 5 em operação; na Amostragem uma série de 5.
    await abrirEnsaio(tester, 'Nível de Ruído (0/$pontosRuido)');
    if (ehAmostragem) {
      expect(dropdownComRotulo('Estado da medição'), findsNothing);
      for (var ponto = 1; ponto <= 5; ponto++) {
        await preencherCampo(tester, campoPorRotulo('Ponto $ponto (dB)'), '60');
      }
    } else {
      // Repouso e Operação aparecem juntos na tela.
      for (var ponto = 1; ponto <= 5; ponto++) {
        await preencherCampo(tester, campoPorRotulo('Repouso — Ponto $ponto (dB)'), '60');
        await preencherCampo(tester, campoPorRotulo('Operação — Ponto $ponto (dB)'), '62');
      }
    }
    await selecionarConforme(tester);
    await concluirEnsaio(tester, 3 + pontosRuido);

    // Luminosidade: cinco pontos, todos acima de 500 lux.
    await abrirEnsaio(tester, 'Luminosidade (0/5)');
    for (var ponto = 1; ponto <= 5; ponto++) {
      await preencherCampo(tester, campoPorRotulo('Ponto $ponto (lux)'), '520');
    }
    await selecionarConforme(tester);
    await concluirEnsaio(tester, 8 + pontosRuido);

    // Paralelismo: L 1000 mm e X 100 mm resultam em 5,71°, abaixo de 14°.
    await abrirEnsaio(tester, 'Paralelismo do Fluxo de Ar (0/4)');
    for (var ponto = 1; ponto <= 4; ponto++) {
      await preencherCampo(
        tester,
        campoPorRotulo('L (mm) — Ponto $ponto'),
        '1000',
      );
      await preencherCampo(
        tester,
        campoPorRotulo('X (mm) — Ponto $ponto'),
        '100',
      );
    }
    await anexarFoto(tester);
    await selecionarConforme(tester);
    await concluirEnsaio(tester, 12 + pontosRuido);

    // Visualização: as duas verificações conforme e tempo de dissipação de 30 s.
    await abrirEnsaio(tester, 'Visualização do Fluxo de Ar (0/1)');
    for (final verificacao in const [
      '1 - O sentido do fluxo de ar é para o interior da cabine',
      '2 - Não houve escape de ar do interior da cabine',
    ]) {
      await escolherNoDropdown(tester, dropdownComRotulo(verificacao), 'Conforme');
    }
    await preencherCampo(
      tester,
      campoPorRotulo('Tempo de dissipação (segundos)'),
      '30',
    );
    await anexarFoto(tester);
    await selecionarConforme(tester);
    await concluirEnsaio(tester, 13 + pontosRuido);

    // Contagem: repouso e operação dentro da classe escolhida, com foto de evidência em cada estado.
    final (contagemRepouso, contagemOperacao) = ehAmostragem ? ('3000', '3200') : ('100000', '120000');
    await abrirEnsaio(tester, 'Contagem de Partículas (0/2)');
    await preencherCampo(tester, campoPorRotulo('Repouso — Ponto 1 — 0,5µm'), contagemRepouso);
    await preencherCampo(tester, campoPorRotulo('Repouso — 5µm'), '5');
    await preencherCampo(tester, campoPorRotulo('Operação — Ponto 1 — 0,5µm'), contagemOperacao);
    await preencherCampo(tester, campoPorRotulo('Operação — 5µm'), '6');
    await anexarFoto(tester);
    await selecionarConforme(tester);
    await concluirEnsaio(tester, totalExigido);
    await aguardarStatus('emRevisao');

    final pontosLeitura = await db.getPontosLeituraPorProjeto(projetoId);
    expect(pontosLeitura, hasLength(totalExigido));
    expect(
      pontosLeitura
          .where((ponto) => ponto['ensaioTipo'] == 'contagemParticulas')
          .map((ponto) => ponto['estado'])
          .toSet(),
      {'repouso', 'operacao'},
    );
    final estadosRuido = pontosLeitura
        .where((ponto) => ponto['ensaioTipo'] == 'nivelRuido')
        .map((ponto) => ponto['estado'])
        .toSet();
    if (ehAmostragem) {
      expect(estadosRuido.intersection({'repouso', 'operacao'}), isEmpty);
    } else {
      expect(estadosRuido, {'repouso', 'operacao'});
    }
    final tiposComFoto = {
      'paralelismoFluxo',
      'visualizacaoFluxo',
      'contagemParticulas',
    };
    expect(
      pontosLeitura
          .where((ponto) => tiposComFoto.contains(ponto['ensaioTipo']))
          .every(
            (ponto) => (ponto['fotoEvidenciaUrl']?.toString() ?? '').isNotEmpty,
          ),
      isTrue,
      reason: 'Ensaios com política de foto devem persistir a evidência',
    );
    expect(await db.getResultadosEnsaioPorProjeto(projetoId), hasLength(8));
    anotar(
      'Campo concluído: $totalExigido pontos, estados de Ruído e Contagem conforme o tipo, fotos persistidas',
    );

    await tocar(tester, find.byIcon(Icons.arrow_back));
    await waitFor(tester, find.text('Utilização do Relatório'));
    await tester.pageBack();
    await waitFor(tester, find.text('Projetos Realizados'));
    await tocar(tester, find.text('Projetos Realizados'));
    await waitFor(tester, find.widgetWithText(TextField, 'Área'));
    await aguardarSincronizacao(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Área'), areaTeste);
    await waitFor(tester, find.byTooltip('Revisar e aprovar (elaborador)'));
    expect(find.byTooltip('Baixar / enviar relatório'), findsNothing);
    await tocar(tester, find.byTooltip('Revisar e aprovar (elaborador)'));
    await waitFor(tester, find.text('Revisão dos Resultados'));
    await tocar(tester, find.text('Continuar para aprovação'));
    await waitFor(tester, find.text('Aprovar como elaborador?'));
    await tocar(tester, find.text('Aprovar'));
    await waitFor(
      tester,
      find.text('Relatório aprovado pelo elaborador. Aguardando aprovação do supervisor.'),
    );
    expect((await projetoDoTeste())['status'], 'aprovadoElaborador');
    await waitFor(tester, find.byTooltip('Revisar e aprovar (supervisor)'));
    await tocar(tester, find.byTooltip('Revisar e aprovar (supervisor)'));
    await waitFor(tester, find.text('Revisão dos Resultados'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Observações da revisão'),
      'Revisão dos oito ensaios da $rotuloTipo confirmada.',
    );
    await tocar(tester, find.text('Continuar para aprovação'));
    await waitFor(tester, find.text('Aprovar relatório?'));
    await tocar(tester, find.text('Aprovar definitivamente'));
    await waitFor(tester, find.text('Conclusão da qualificação'));
    await tocar(tester, find.text('Cumpre'));
    await tocar(tester, find.text('Emitir relatório'));

    const sucesso = 'Relatório aprovado e gerado. Envio e download liberados.';
    bool ehFalha(String texto) {
      return texto.startsWith('Relatório aprovado, mas a geração falhou') ||
          texto.startsWith('Falha ao aprovar/gerar relatório');
    }

    final resultadoEmissao = find.byWidgetPredicate((widget) {
      if (widget is! Text || widget.data == null) return false;
      return widget.data == sucesso || ehFalha(widget.data!);
    });
    await waitFor(
      tester,
      resultadoEmissao,
      timeout: const Duration(seconds: 330),
    );
    final mensagem = tester.widget<Text>(resultadoEmissao.first).data!;
    if (mensagem != sucesso) {
      await capturar(
        tester,
        'FALHA_emissao',
        'Emissão da $rotuloTipo: $mensagem',
        resultado: 'FALHA',
      );
      fail(mensagem);
    }
    await capturar(
      tester,
      'relatorio_emitido',
      'DOCX da $rotuloTipo gerado e e-mail enviado',
    );

    await waitFor(tester, find.text('Relatório pronto'));
    await tocar(tester, find.text('Enviar e-mail'));
    await waitFor(
      tester,
      find.text('Relatório enviado por e-mail com sucesso.'),
      timeout: const Duration(seconds: 200),
    );

    final projetoAprovado = await projetoDoTeste();
    expect(projetoAprovado['status'], 'aprovado');
    final historico = List<Map<String, dynamic>>.from(
      jsonDecode(projetoAprovado['history'].toString()),
    );
    final aprovacao = historico.lastWhere(
      (entrada) =>
          entrada['campo'] == 'status' && entrada['valorNovo'] == 'aprovado',
    );
    expect(
      ((aprovacao['detalhes'] as Map)['conclusao'] as Map)['cumpre'],
      isTrue,
    );

    final servidor = await FirebaseFirestore.instance
        .collection('projetos')
        .doc(projetoId)
        .get(const GetOptions(source: Source.server));
    expect(servidor.exists, isTrue);
    final projetoServidor = servidor.data()!;
    expect(projetoServidor['status'], 'aprovado');
    expect((projetoServidor['pontosLeitura'] as List), hasLength(totalExigido));
    expect((projetoServidor['resultadosEnsaios'] as List), hasLength(8));
    anotar(
      'Firestore contém o projeto da $rotuloTipo aprovado, $totalExigido pontos e oito resultados',
    );

    QueryDocumentSnapshot<Map<String, dynamic>>? envio;
    final limiteEmail = DateTime.now().add(const Duration(seconds: 30));
    while (envio == null && DateTime.now().isBefore(limiteEmail)) {
      final envios = await FirebaseFirestore.instance
          .collection('relatorios_email')
          .where('projetoId', isEqualTo: projetoId)
          .get(const GetOptions(source: Source.server));
      envio = envios.docs
          .where((documento) => documento.data()['status'] == 'enviado')
          .firstOrNull;
      if (envio == null) await Future<void>.delayed(const Duration(seconds: 2));
    }
    expect(
      envio,
      isNotNull,
      reason: 'Nenhum registro enviado em relatorios_email para $projetoId',
    );
    expect(envio!.data()['destinatario'], emailTeste.toLowerCase());
    registroEmail = 'relatorios_email/${envio.id}';

    final downloads = Platform.environment['USERPROFILE']!;
    final arquivo = File(
      '$downloads/Downloads/Celacanto/Relatorio_$projetoId.docx',
    );
    expect(
      arquivo.existsSync(),
      isTrue,
      reason: 'Relatório não encontrado em ${arquivo.path}',
    );
    final texto = textoDoDocx(arquivo);
    final textoMaiusculo = texto.toUpperCase();

    // Anexos 1 a 8 e 9 a 11 com a numeração gerada pelas condições de ensaio.
    for (final anexo in const [
      'ANEXO 1 - AVALIAÇÃO DO SISTEMA DE FILTRAGEM',
      'ANEXO 2 - VELOCIDADE E UNIFORMIDADE DO FLUXO DE AR',
      'ANEXO 3 - INTEGRIDADE E ESTANQUEIDADE DE FILTROS ABSOLUTOS',
      'ANEXO 4 - NÍVEL DE RUÍDO',
      'ANEXO 5 - VERIFICAÇÃO DA INTENSIDADE LUMINOSA',
      'ANEXO 6 - PARALELISMO DO FLUXO DE AR',
      'ANEXO 7 - ENSAIO DE CONTAGEM DE PARTÍCULAS',
      'ANEXO 8 - VISUALIZAÇÃO DO FLUXO DE AR',
      'ANEXO 9 – VERIFICAÇÃO DA CALIBRAÇÃO',
      'ANEXO 10 - REGISTRO DE ASSINATURAS',
      'ANEXO 11 - CONCLUSÃO DE QUALIFICAÇÃO',
    ]) {
      expect(
        textoMaiusculo,
        contains(anexo),
        reason: 'DOCX sem anexo "$anexo"',
      );
    }

    // Valores calculados e medidos em cada anexo.
    for (final esperado in [
      '0,46', // velocidade média (anexo 2)
      '0,3721', // área do filtro 610x610 mm (anexo 2)
      '616,2', // vazão em m³/h (anexo 2)
      '0,006', // concentração (anexo 3)
      '5,71', // ângulo de paralelismo (anexo 6)
      ...(ehAmostragem ? const ['3.000', '3.200'] : const ['100.000', '120.000']), // 0,5 µm (anexo 7)
      'Glicerina',
      'Unidirecional',
      'Conforme',
      '30 segundos',
      ...(ehAmostragem
          ? const ['Cabine de Amostragem', 'Valor do Limite Superior de Confiança']
          : const ['Cabine de Pesagem', 'Média Encontrada']),
    ]) {
      expect(texto, contains(esperado), reason: 'DOCX sem valor "$esperado"');
    }

    for (final esperado in [
      nomeEmpresaNuvem,
      areaTeste,
      nomeSistemaTeste,
      'HEPA H14',
      '$classeContagem (Repouso)',
      '$classeContagem (Operação)',
      tags['Manômetro']!,
      tags['Contador de Partículas']!,
    ]) {
      expect(texto, contains(esperado), reason: 'DOCX sem "$esperado"');
    }
    // Cabeçalho com o código do relatório no padrão CCR-MMMAA-NNN.
    expect(RegExp(r'CCR-[A-Z]{3}\d{2}-\d{3}').hasMatch(texto), isTrue, reason: 'DOCX sem código CCR');
    expect(
      RegExp(r'\{[A-ZÀ-Ú0-9_ .#/-]+\}').hasMatch(texto),
      isFalse,
      reason: 'DOCX com placeholder sem substituição',
    );
    final urlsEvidencias = pontosLeitura
        .where((ponto) => tiposComFoto.contains(ponto['ensaioTipo']))
        .map((ponto) => ponto['fotoEvidenciaUrl']?.toString() ?? '');
    expect(
      urlsEvidencias.every(
        (url) => Uri.tryParse(url)?.host == 'firebasestorage.googleapis.com',
      ),
      isTrue,
      reason: 'Evidências não publicadas no Firebase Storage (upload negado)',
    );
    anotar(
      'DOCX da $rotuloTipo contém os anexos, instrumentos, equipamento, valores e sem placeholders',
    );
  }, skip: semCredenciais);
}
