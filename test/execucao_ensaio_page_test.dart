import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:celacantoapp/captura_ocr_page.dart';
import 'package:celacantoapp/ensaio_model.dart';
import 'package:celacantoapp/execucao_database.dart';
import 'package:celacantoapp/execucao_ensaio_page.dart';
import 'package:celacantoapp/execucao_projeto_service.dart';
import 'package:celacantoapp/history_entry_model.dart';
import 'package:celacantoapp/instrumento_model.dart';
import 'package:celacantoapp/norma_calculo_service.dart';
import 'package:celacantoapp/resultado_ensaio_model.dart';
import 'package:celacantoapp/sala_model.dart';

class _FakeExecucaoProjetoService implements ExecucaoProjetoService {
  final resultados = <ResultadoEnsaioModel>[];
  final historicos = <HistoryEntry>[];
  int sincronizacoes = 0;

  @override
  Future<void> atualizarFerramentasEscaneadas(String projetoId, Map<String, List<InstrumentoModel>> ferramentas) async {}

  @override
  Future<void> salvarResultadoEnsaio(ResultadoEnsaioModel resultado) async {
    resultados.add(resultado);
  }

  @override
  Future<void> sincronizarPontosLeitura(String projetoId) async {
    sincronizacoes++;
  }

  @override
  Future<void> adicionarHistorico(String projetoId, HistoryEntry entrada) async {
    historicos.add(entrada);
  }
}

class _FakeExecucaoDatabase implements ExecucaoDatabase {
  final pontos = <Map<String, dynamic>>[];

  @override
  Future<int> deletePontosLeituraPorSalaEEnsaio(String salaId, String ensaioTipo) async {
    pontos.removeWhere((ponto) => ponto['salaId'] == salaId && ponto['ensaioTipo'] == ensaioTipo);
    return 0;
  }

  @override
  Future<Map<String, dynamic>?> getResultadoEnsaio(String salaId, String ensaioTipo) async => null;

  @override
  Future<List<Map<String, dynamic>>> getPontosLeituraPorSalaEEnsaio(String salaId, String ensaioTipo) async =>
      pontos.where((ponto) => ponto['salaId'] == salaId && ponto['ensaioTipo'] == ensaioTipo).toList();

  @override
  Future<int> insertPontoLeitura(Map<String, dynamic> ponto) async {
    pontos.removeWhere((item) => item['id'] == ponto['id']);
    pontos.add(Map<String, dynamic>.from(ponto));
    return pontos.length;
  }
}

InstrumentoModel _instrumento(String tipo) => InstrumentoModel(
      tipo: tipo,
      tag: 'TAG-01',
      numeroSerie: 'SERIE-01',
      numeroCertificado: 'CERT-01',
      validade: '12/2099',
      estaValido: true,
      dominioEmpresa: 'teste.local',
    );

SalaModel _sala({TipoEnsaio? tipo}) => SalaModel(
      id: 'S1',
      nome: 'Sala 1',
      area: 10,
      volume: 30,
      grau: GrauSala.d,
      configEnsaios: tipo == null ? const {} : {tipo.name: {'pontos': '1'}},
    );

Widget _app({
  required EnsaioModel ensaio,
  required SalaModel sala,
  required _FakeExecucaoDatabase database,
  required _FakeExecucaoProjetoService projetoService,
  CapturadorFotoEvidencia? capturadorFoto,
  CapturadorOcr? capturadorOcr,
  bool usuarioPrivilegiado = false,
  String tipoProjeto = 'Fluxo Laminar',
  List<String> dimensoesPorPonto = const [],
  List<String> rotulos = const ['Ponto 1'],
  List<String?> filtroIds = const [null],
}) {
  final instrumento = _instrumento(ensaio.ferramentasNecessarias.single);
  return MaterialApp(
    home: ExecucaoEnsaioPage(
      projetoId: 'P1',
      execucaoId: 'E1',
      tecnicoEmail: 'tecnico@teste.local',
      dataInicio: DateTime(2026, 10, 7),
      sala: sala,
      ensaio: ensaio,
      dominio: 'teste.local',
      tipoProjeto: tipoProjeto,
      dimensoesPorPonto: dimensoesPorPonto,
      rotulos: rotulos,
      filtroIds: filtroIds,
      dbHelper: database,
      projetoService: projetoService,
      ferramentasJaEscaneadas: {ensaio.ferramentasNecessarias.single: [instrumento]},
      capturadorFoto: capturadorFoto,
      capturadorOcr: capturadorOcr,
      usuarioPrivilegiado: usuarioPrivilegiado,
      usuarioUid: 'UID-ADMIN',
      nomeUsuario: 'Admin Teste',
      enviarEvidencia: ({required caminhoArquivo, required caminhoStorage}) async =>
          'https://firebasestorage.googleapis.com/v0/b/teste/o/$caminhoStorage',
    ),
  );
}

const _verificacaoPesagem1 = '1 - O sentido do fluxo de ar é para o interior da cabine';
const _verificacaoPesagem2 = '2 - Não houve escape de ar do interior da cabine';

EnsaioModel _ensaioVisualizacao() => EnsaioModel(
      tipo: TipoEnsaio.visualizacaoFluxo,
      nome: 'Visualização do Fluxo de Ar',
      ferramentasNecessarias: const ['Máquina de Fumaça'],
    );

Finder _dropdownComRotulo(String rotulo) => find.byWidgetPredicate(
      (widget) => widget is DropdownButtonFormField && widget.decoration.labelText == rotulo,
    );

Finder _campoComRotulo(String rotulo) => find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.labelText == rotulo,
    );

Future<void> _escolherOpcao(WidgetTester tester, Finder dropdown, String opcao) async {
  await tester.ensureVisible(dropdown);
  await tester.tap(dropdown);
  await tester.pumpAndSettle();
  await tester.tap(find.text(opcao).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('voltar com valores digitados pede confirmação antes de sair', (tester) async {
    final ensaio = EnsaioModel(
      tipo: TipoEnsaio.luminosidade,
      nome: 'Luminosidade',
      ferramentasNecessarias: const ['Luxímetro'],
    );
    await tester.pumpWidget(_app(
      ensaio: ensaio,
      sala: _sala(tipo: TipoEnsaio.luminosidade),
      database: _FakeExecucaoDatabase(),
      projetoService: _FakeExecucaoProjetoService(),
    ));
    await tester.pump();

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    await navigator.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('Sair do ensaio?'), findsNothing);

    await tester.enterText(find.byType(TextField).first, '550');
    await tester.pump();
    await navigator.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('Sair do ensaio?'), findsOneWidget);

    await tester.tap(find.text('Continuar editando'));
    await tester.pumpAndSettle();
    expect(find.text('Sair do ensaio?'), findsNothing);
    expect(find.text('550'), findsOneWidget);
  });

  testWidgets('usa capturador fake e exibe foto como anexada', (tester) async {
    var capturas = 0;
    final database = _FakeExecucaoDatabase();
    final projetoService = _FakeExecucaoProjetoService();
    final ensaio = EnsaioModel(
      tipo: TipoEnsaio.visualizacaoFluxo,
      nome: 'Visualização do Fluxo de Ar',
      ferramentasNecessarias: const ['Máquina de Fumaça'],
    );

    await tester.pumpWidget(_app(
      ensaio: ensaio,
      sala: _sala(),
      database: database,
      projetoService: projetoService,
      capturadorFoto: (_) async {
        capturas++;
        return 'foto-fake.jpg';
      },
    ));
    await tester.pump();

    expect(find.text('Anexar Foto de Evidência'), findsOneWidget);
    await tester.ensureVisible(find.text('Anexar Foto de Evidência'));
    await tester.tap(find.text('Anexar Foto de Evidência'));
    await tester.pumpAndSettle();

    expect(capturas, 1);
    expect(find.text('Foto Anexada ✓'), findsOneWidget);
  });

  testWidgets('mantém leituras separadas para repouso e operação', (tester) async {
    final database = _FakeExecucaoDatabase();
    final projetoService = _FakeExecucaoProjetoService();
    final ensaio = EnsaioModel(
      tipo: TipoEnsaio.contagemParticulas,
      nome: 'Contagem de Partículas',
      ferramentasNecessarias: const ['Contador de Partículas'],
    );

    await tester.pumpWidget(_app(
      ensaio: ensaio,
      sala: _sala(tipo: TipoEnsaio.contagemParticulas),
      database: database,
      projetoService: projetoService,
      capturadorFoto: (_) async => 'foto-fake.jpg',
    ));
    await tester.pump();

    await tester.enterText(find.bySemanticsLabel('Repouso — Ponto 1 — 0,5µm'), '10');
    await tester.enterText(find.bySemanticsLabel('Repouso — 5µm'), '1');
    // Os dois estados ficam na mesma tela, sem seletor.
    expect(find.text('Estado da medição'), findsNothing);
    await tester.enterText(find.bySemanticsLabel('Operação — Ponto 1 — 0,5µm'), '20');
    await tester.enterText(find.bySemanticsLabel('Operação — 5µm'), '2');

    final conformidadeDropdown = find.text('Selecione');
    await tester.ensureVisible(conformidadeDropdown);
    await tester.tap(conformidadeDropdown);
    await tester.pump();
    await tester.tap(find.text('Conforme').last);
    await tester.pump();
    await tester.ensureVisible(find.text('Anexar Foto de Evidência'));
    await tester.tap(find.text('Anexar Foto de Evidência'));
    await tester.pumpAndSettle();
    final concluir = find.text('Concluir Ensaio');
    await tester.ensureVisible(concluir);
    await tester.tap(concluir);
    await tester.pumpAndSettle();
    final pontos = database.pontos;
    expect(pontos, hasLength(2));
    expect(pontos.map((ponto) => ponto['estado']).toSet(), {'repouso', 'operacao'});
    expect(pontos.map((ponto) => ponto['id'].toString()).every((id) => id.contains('-')), isTrue);
    expect(projetoService.resultados, hasLength(1));
  });

  testWidgets('visualização da Pesagem fica conforme com as duas verificações conformes', (tester) async {
    final database = _FakeExecucaoDatabase();
    final projetoService = _FakeExecucaoProjetoService();
    await tester.pumpWidget(_app(
      ensaio: _ensaioVisualizacao(),
      sala: _sala(tipo: TipoEnsaio.visualizacaoFluxo),
      database: database,
      projetoService: projetoService,
      tipoProjeto: EnsaioModel.tipoPesagem,
      capturadorFoto: (_) async => 'foto-fake.jpg',
    ));
    await tester.pump();

    await _escolherOpcao(tester, _dropdownComRotulo(_verificacaoPesagem1), 'Conforme');
    await _escolherOpcao(tester, _dropdownComRotulo(_verificacaoPesagem2), 'Conforme');
    await tester.enterText(_campoComRotulo('Tempo de dissipação (segundos)'), '30');
    await tester.ensureVisible(find.text('Anexar Foto de Evidência'));
    await tester.tap(find.text('Anexar Foto de Evidência'));
    await tester.pumpAndSettle();
    final concluir = find.text('Concluir Ensaio');
    await tester.ensureVisible(concluir);
    await tester.tap(concluir);
    await tester.pumpAndSettle();

    final resultado = projetoService.resultados.single;
    expect(resultado.conforme, isTrue);
    expect(resultado.dados['verificacoesVisualizacao'], [true, true]);
  });

  testWidgets('visualização da Pesagem reprova quando uma verificação não é conforme', (tester) async {
    final database = _FakeExecucaoDatabase();
    final projetoService = _FakeExecucaoProjetoService();
    await tester.pumpWidget(_app(
      ensaio: _ensaioVisualizacao(),
      sala: _sala(tipo: TipoEnsaio.visualizacaoFluxo),
      database: database,
      projetoService: projetoService,
      tipoProjeto: EnsaioModel.tipoPesagem,
      capturadorFoto: (_) async => 'foto-fake.jpg',
    ));
    await tester.pump();

    await _escolherOpcao(tester, _dropdownComRotulo(_verificacaoPesagem1), 'Conforme');
    await _escolherOpcao(tester, _dropdownComRotulo(_verificacaoPesagem2), 'Não conforme');
    await tester.enterText(_campoComRotulo('Tempo de dissipação (segundos)'), '30');
    await tester.ensureVisible(find.text('Anexar Foto de Evidência'));
    await tester.tap(find.text('Anexar Foto de Evidência'));
    await tester.pumpAndSettle();
    final concluir = find.text('Concluir Ensaio');
    await tester.ensureVisible(concluir);
    await tester.tap(concluir);
    await tester.pumpAndSettle();

    expect(projetoService.resultados.single.conforme, isFalse);
  });

  testWidgets('visualização do Fluxo Laminar registra as verificações do fluxo e o tempo de dissipação', (tester) async {
    final database = _FakeExecucaoDatabase();
    final projetoService = _FakeExecucaoProjetoService();
    await tester.pumpWidget(_app(
      ensaio: _ensaioVisualizacao(),
      sala: _sala(tipo: TipoEnsaio.visualizacaoFluxo),
      database: database,
      projetoService: projetoService,
      tipoProjeto: EnsaioModel.tipoFluxoLaminar,
      capturadorFoto: (_) async => 'foto-fake.jpg',
    ));
    await tester.pump();

    await _escolherOpcao(tester, _dropdownComRotulo('1 - O sentido do fluxo de ar é para o interior do fluxo'), 'Conforme');
    await _escolherOpcao(tester, _dropdownComRotulo('2 - Não houve escape de ar do interior do fluxo'), 'Conforme');
    await tester.enterText(_campoComRotulo('Tempo de dissipação (segundos)'), '12');
    await tester.ensureVisible(find.text('Anexar Foto de Evidência'));
    await tester.tap(find.text('Anexar Foto de Evidência'));
    await tester.pumpAndSettle();
    final concluir = find.text('Concluir Ensaio');
    await tester.ensureVisible(concluir);
    await tester.tap(concluir);
    await tester.pumpAndSettle();

    final resultado = projetoService.resultados.single;
    expect(resultado.conforme, isTrue);
    expect(resultado.dados['verificacoesVisualizacao'], [true, true]);
    expect(resultado.dados['tempoDissipacao'], '12');
  });

  testWidgets('visualização do Fluxo Laminar horizontal pede só a dinâmica do fluxo', (tester) async {
    final database = _FakeExecucaoDatabase();
    final projetoService = _FakeExecucaoProjetoService();
    final sala = SalaModel(
      id: 'S1',
      nome: 'FLH 001',
      area: 0,
      volume: 0,
      grau: GrauSala.d,
      configEnsaios: const {
        'equipamento': {'tipoFluxo': 'horizontal'},
        'visualizacaoFluxo': {'pontos': '1'},
      },
    );
    await tester.pumpWidget(_app(
      ensaio: _ensaioVisualizacao(),
      sala: sala,
      database: database,
      projetoService: projetoService,
      tipoProjeto: EnsaioModel.tipoFluxoLaminar,
      capturadorFoto: (_) async => 'foto-fake.jpg',
    ));
    await tester.pump();

    expect(_dropdownComRotulo('2 - Não houve escape de ar do interior do fluxo'), findsNothing);
    expect(_campoComRotulo('Tempo de dissipação (segundos)'), findsNothing);
    await _escolherOpcao(
        tester, _dropdownComRotulo('Dinâmica do fluxo de ar: o ar flui no sentido laminar, sem turbulências'), 'Conforme');
    await tester.ensureVisible(find.text('Anexar Foto de Evidência'));
    await tester.tap(find.text('Anexar Foto de Evidência'));
    await tester.pumpAndSettle();
    final concluir = find.text('Concluir Ensaio');
    await tester.ensureVisible(concluir);
    await tester.tap(concluir);
    await tester.pumpAndSettle();

    final resultado = projetoService.resultados.single;
    expect(resultado.conforme, isTrue);
    expect(resultado.dados['verificacoesVisualizacao'], [true]);
  });

  testWidgets('velocidade do Fluxo Laminar avalia cada filtro com o critério da elaboração', (tester) async {
    final database = _FakeExecucaoDatabase();
    final projetoService = _FakeExecucaoProjetoService();
    final sala = SalaModel(
      id: 'S1',
      nome: 'FUV 03',
      area: 0,
      volume: 0,
      grau: GrauSala.d,
      configEnsaios: const {
        'velocidadeFluxo': {'pontos': '2', 'velocidadeMin': '0,40', 'velocidadeMax': '0,50', 'desvioMax': '10'},
      },
    );
    await tester.pumpWidget(_app(
      ensaio: _ensaioVelocidade(),
      sala: sala,
      database: database,
      projetoService: projetoService,
      tipoProjeto: EnsaioModel.tipoFluxoLaminar,
      rotulos: const ['F1 — Ponto 1', 'F1 — Ponto 2', 'F2 — Ponto 1', 'F2 — Ponto 2'],
      filtroIds: const ['F1', 'F1', 'F2', 'F2'],
    ));
    await tester.pump();

    expect(find.text('Critério configurado: média 0,4 a 0,5 m/s; DPR ≤ 10%'), findsOneWidget);
    // O filtro 1 atende (0,45), o filtro 2 não (0,38): o ensaio reprova.
    for (final (rotulo, valor) in const [
      ('F1 — Ponto 1', '0.45'),
      ('F1 — Ponto 2', '0.45'),
      ('F2 — Ponto 1', '0.38'),
      ('F2 — Ponto 2', '0.38'),
    ]) {
      await tester.enterText(find.bySemanticsLabel(rotulo), valor);
    }
    final concluir = find.text('Concluir Ensaio');
    await tester.ensureVisible(concluir);
    await tester.tap(concluir);
    await tester.pumpAndSettle();

    final resultado = projetoService.resultados.single;
    expect(resultado.conforme, isFalse);
    expect(resultado.dados['criterio'], 'média 0,4 a 0,5 m/s; DPR ≤ 10%');
  });

  testWidgets('paralelismo do Fluxo Laminar também calcula o ângulo por L e X', (tester) async {
    final database = _FakeExecucaoDatabase();
    final projetoService = _FakeExecucaoProjetoService();
    await tester.pumpWidget(_app(
      ensaio: EnsaioModel(
        tipo: TipoEnsaio.paralelismoFluxo,
        nome: 'Paralelismo do Fluxo de Ar',
        ferramentasNecessarias: const ['Máquina de Fumaça'],
      ),
      sala: _sala(tipo: TipoEnsaio.paralelismoFluxo),
      database: database,
      projetoService: projetoService,
      tipoProjeto: EnsaioModel.tipoFluxoLaminar,
      capturadorFoto: (_) async => 'foto-fake.jpg',
    ));
    await tester.pump();

    await tester.enterText(find.bySemanticsLabel('L (mm) — Ponto 1'), '900');
    await tester.enterText(find.bySemanticsLabel('X (mm) — Ponto 1'), '100');
    await tester.pump();
    await tester.ensureVisible(find.text('Anexar Foto de Evidência'));
    await tester.tap(find.text('Anexar Foto de Evidência'));
    await tester.pumpAndSettle();
    final concluir = find.text('Concluir Ensaio');
    await tester.ensureVisible(concluir);
    await tester.tap(concluir);
    await tester.pumpAndSettle();

    expect(database.pontos.single['valor05um'], '6.34');
    expect(projetoService.resultados.single.conforme, isTrue);
  });

  testWidgets('temperatura e umidade gravam os dois valores de cada ponto', (tester) async {
    final database = _FakeExecucaoDatabase();
    final projetoService = _FakeExecucaoProjetoService();
    await tester.pumpWidget(_app(
      ensaio: EnsaioModel(
        tipo: TipoEnsaio.temperaturaUmidade,
        nome: 'Uniformidade de Temperatura e Umidade',
        ferramentasNecessarias: const ['Termohigrômetro'],
      ),
      sala: _sala(tipo: TipoEnsaio.temperaturaUmidade),
      database: database,
      projetoService: projetoService,
      tipoProjeto: EnsaioModel.tipoHvac,
    ));
    await tester.pump();

    await tester.enterText(_campoComRotulo('Ponto 1 — Temperatura (°C)'), '18.2');
    await tester.enterText(_campoComRotulo('Umidade (%UR)'), '69.1');
    await _escolherOpcao(tester, _dropdownComRotulo('Conformidade'), 'Conforme');
    final concluir = find.text('Concluir Ensaio');
    await tester.ensureVisible(concluir);
    await tester.tap(concluir);
    await tester.pumpAndSettle();

    expect(database.pontos.single['valor05um'], '18.2');
    expect(database.pontos.single['valor5um'], '69.1');
  });

  testWidgets('análise do Ar Climatizado aceita "<10" e reprova pela Relação I/E calculada', (tester) async {
    final database = _FakeExecucaoDatabase();
    final projetoService = _FakeExecucaoProjetoService();
    final sala = SalaModel(
      id: 'S1',
      nome: 'Bloco A',
      area: 0,
      volume: 0,
      grau: GrauSala.d,
      configEnsaios: const {
        'equipamento': {
          'pontosAmostragem': [
            {'ponto': 'Sala 1', 'amostra': '16305-1'},
            {'ponto': 'Portaria', 'amostra': '16306-17', 'externo': true},
          ],
        },
        'microbiologiaAr': {
          'parametros': [
            {'chave': 'fungos'},
            {'chave': 'relacaoIE'},
          ],
        },
      },
    );
    await tester.pumpWidget(_app(
      ensaio: EnsaioModel(
        tipo: TipoEnsaio.microbiologiaAr,
        nome: 'Contagem de Fungos, Bactérias e Relação I/E',
        ferramentasNecessarias: const ['Amostrador de Ar'],
      ),
      sala: sala,
      database: database,
      projetoService: projetoService,
      tipoProjeto: EnsaioModel.tipoArClimatizado,
      rotulos: NormaCalculoService().rotulosDosPontos(sala, TipoEnsaio.microbiologiaAr),
      filtroIds: const [null, null],
    ));
    await tester.pump();

    await tester.enterText(_campoComRotulo('Sala 1 — Fungos (UFC/m³)'), '30');
    await tester.enterText(_campoComRotulo('Portaria — Fungos (UFC/m³)'), '<10');
    await tester.pump();
    expect(find.text('Sala 1: 3,00'), findsOneWidget);
    final concluir = find.text('Concluir Ensaio');
    await tester.ensureVisible(concluir);
    await tester.tap(concluir);
    await tester.pumpAndSettle();

    expect(database.pontos.map((p) => p['valor05um']), ['30', '<10']);
    expect(projetoService.resultados.single.conforme, isFalse);
  });

  testWidgets('recuperação grava o tempo e reprova acima de 15 minutos', (tester) async {
    final database = _FakeExecucaoDatabase();
    final projetoService = _FakeExecucaoProjetoService();
    final sala = _sala(tipo: TipoEnsaio.recuperacaoParticulas);
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: ExecucaoEnsaioPage(
        projetoId: 'P1',
        execucaoId: 'E1',
        tecnicoEmail: 'tecnico@teste.local',
        dataInicio: DateTime(2026, 10, 7),
        sala: sala,
        ensaio: EnsaioModel(
          tipo: TipoEnsaio.recuperacaoParticulas,
          nome: 'Recuperação de Partículas',
          ferramentasNecessarias: const ['Contador de Partículas'],
        ),
        dominio: 'teste.local',
        tipoProjeto: EnsaioModel.tipoHvac,
        rotulos: const ['Inicial', 'Gerada', 'Final'],
        filtroIds: const [null, null, null],
        dbHelper: database,
        projetoService: projetoService,
        ferramentasJaEscaneadas: {'Contador de Partículas': [_instrumento('Contador de Partículas')]},
        capturadorFoto: (_) async => 'foto-fake.jpg',
        enviarEvidencia: ({required caminhoArquivo, required caminhoStorage}) async =>
            'https://firebasestorage.googleapis.com/v0/b/teste/o/$caminhoStorage',
      ),
    ));
    await tester.pump();

    await tester.enterText(_campoComRotulo('Tempo para restabelecer a condição (min)'), '18');
    for (final (rotulo, valor) in const [('Inicial', '209854'), ('Gerada', '42296736'), ('Final', '193523')]) {
      final campo = _campoComRotulo(rotulo);
      await tester.ensureVisible(campo);
      await tester.enterText(campo, valor);
    }
    if (find.text('Anexar Foto de Evidência').evaluate().isNotEmpty) {
      await tester.ensureVisible(find.text('Anexar Foto de Evidência'));
      await tester.tap(find.text('Anexar Foto de Evidência'));
      await tester.pumpAndSettle();
    }
    final concluir = find.text('Concluir Ensaio');
    await tester.ensureVisible(concluir);
    await tester.tap(concluir);
    await tester.pumpAndSettle();

    final resultado = projetoService.resultados.single;
    expect(resultado.dados['tempoRecuperacao'], '18');
    expect(resultado.conforme, isFalse);
  });

  testWidgets('visualização da Capela pergunta pelo interior da capela', (tester) async {
    await tester.pumpWidget(_app(
      ensaio: _ensaioVisualizacao(),
      sala: _sala(tipo: TipoEnsaio.visualizacaoFluxo),
      database: _FakeExecucaoDatabase(),
      projetoService: _FakeExecucaoProjetoService(),
      tipoProjeto: EnsaioModel.tipoCapelaExaustao,
    ));
    await tester.pump();
    expect(_dropdownComRotulo('1 - O sentido do fluxo de ar é para o interior da capela'), findsOneWidget);
  });

  for (final tipoProjeto in [EnsaioModel.tipoPesagem, EnsaioModel.tipoAmostragem]) {
    testWidgets('velocidade da $tipoProjeto usa o critério da média e calcula a vazão do filtro', (tester) async {
      final database = _FakeExecucaoDatabase();
      final projetoService = _FakeExecucaoProjetoService();
      await tester.pumpWidget(_app(
        ensaio: _ensaioVelocidade(),
        sala: _sala(tipo: TipoEnsaio.velocidadeFluxo),
        database: database,
        projetoService: projetoService,
        tipoProjeto: tipoProjeto,
        dimensoesPorPonto: const ['1250 x 730'],
      ));
      await tester.pump();

      await tester.enterText(find.bySemanticsLabel('Ponto 1'), '0.46');
      final concluir = find.text('Concluir Ensaio');
      await tester.ensureVisible(concluir);
      await tester.tap(concluir);
      await tester.pumpAndSettle();

      final resultado = projetoService.resultados.single;
      expect(resultado.conforme, isTrue);
      final vazoes = resultado.dados['vazaoPorFiltro'] as List;
      expect((vazoes.single as Map)['vazaoM3h'] as double, closeTo(1511.1, 0.01));
    });
  }

  testWidgets('paralelismo da Pesagem calcula o ângulo por L e X e reprova acima de 14°', (tester) async {
    final database = _FakeExecucaoDatabase();
    final projetoService = _FakeExecucaoProjetoService();
    await tester.pumpWidget(_app(
      ensaio: EnsaioModel(
        tipo: TipoEnsaio.paralelismoFluxo,
        nome: 'Paralelismo do Fluxo de Ar',
        ferramentasNecessarias: const ['Máquina de Fumaça'],
      ),
      sala: _sala(tipo: TipoEnsaio.paralelismoFluxo),
      database: database,
      projetoService: projetoService,
      tipoProjeto: EnsaioModel.tipoPesagem,
      capturadorFoto: (_) async => 'foto-fake.jpg',
    ));
    await tester.pump();

    await tester.enterText(find.bySemanticsLabel('L (mm) — Ponto 1'), '900');
    await tester.enterText(find.bySemanticsLabel('X (mm) — Ponto 1'), '225');
    await tester.pump();
    await tester.ensureVisible(find.text('Anexar Foto de Evidência'));
    await tester.tap(find.text('Anexar Foto de Evidência'));
    await tester.pumpAndSettle();
    final concluir = find.text('Concluir Ensaio');
    await tester.ensureVisible(concluir);
    await tester.tap(concluir);
    await tester.pumpAndSettle();

    final resultado = projetoService.resultados.single;
    expect(database.pontos.single['valor05um'], '14.04');
    expect(resultado.conforme, isFalse);
    expect(resultado.dados['paralelismo'], [
      {'numeroPonto': 1, 'distanciaL': '900', 'distanciaX': '225'},
    ]);
  });

  testWidgets('ruído da Pesagem registra repouso e operação em pontos separados', (tester) async {
    final database = _FakeExecucaoDatabase();
    final projetoService = _FakeExecucaoProjetoService();
    await tester.pumpWidget(_app(
      ensaio: EnsaioModel(
        tipo: TipoEnsaio.nivelRuido,
        nome: 'Nível de Ruído',
        ferramentasNecessarias: const ['Decibelímetro'],
      ),
      sala: _sala(tipo: TipoEnsaio.nivelRuido),
      database: database,
      projetoService: projetoService,
      tipoProjeto: EnsaioModel.tipoPesagem,
    ));
    await tester.pump();

    await tester.enterText(find.bySemanticsLabel('Repouso — Ponto 1 (dB)'), '70');
    await tester.enterText(find.bySemanticsLabel('Operação — Ponto 1 (dB)'), '72');
    final concluir = find.text('Concluir Ensaio');
    await tester.ensureVisible(concluir);
    await tester.tap(concluir);
    await tester.pumpAndSettle();

    expect(database.pontos.map((ponto) => ponto['estado']).toList(), ['repouso', 'operacao']);
    expect(database.pontos.map((ponto) => ponto['valor05um']).toList(), ['70', '72']);
    expect(projetoService.resultados.single.conforme, isTrue);
  });

  testWidgets('valor lido pela câmera fica marcado como ocr no histórico', (tester) async {
    final database = _FakeExecucaoDatabase();
    final projetoService = _FakeExecucaoProjetoService();
    await tester.pumpWidget(_app(
      ensaio: _ensaioVelocidade(),
      sala: _sala(tipo: TipoEnsaio.velocidadeFluxo),
      database: database,
      projetoService: projetoService,
      capturadorOcr: (context, nomeFerramenta, maxLeituras) async =>
          const ResultadoCapturaOcr(valores: ['0.46'], digitadosManualmente: [false]),
    ));
    await tester.pump();

    await tester.tap(find.byIcon(Icons.document_scanner_outlined));
    await tester.pumpAndSettle();
    await _concluirComConformidade(tester);

    expect(database.pontos.single['valor05um'], '0.46');
    final leituras = projetoService.historicos.single.detalhes['leituras'] as List;
    expect(leituras.single['origem05um'], 'ocr');
  });

  testWidgets('câmera aceita só os pontos definidos na elaboração, a partir do campo tocado', (tester) async {
    final limites = <int>[];
    await tester.pumpWidget(_app(
      ensaio: EnsaioModel(
        tipo: TipoEnsaio.nivelRuido,
        nome: 'Nível de Ruído',
        ferramentasNecessarias: const ['Decibelímetro'],
      ),
      sala: SalaModel(
        id: 'S1',
        nome: 'Sala 1',
        area: 10,
        volume: 30,
        grau: GrauSala.d,
        configEnsaios: const {'nivelRuido': {'pontos': '3', 'estado': 'repouso'}},
      ),
      database: _FakeExecucaoDatabase(),
      projetoService: _FakeExecucaoProjetoService(),
      rotulos: const ['Ponto 1', 'Ponto 2', 'Ponto 3'],
      filtroIds: const [null, null, null],
      capturadorOcr: (context, nomeFerramenta, maxLeituras) async {
        limites.add(maxLeituras);
        return null;
      },
    ));
    await tester.pump();

    final camera = find.byIcon(Icons.document_scanner_outlined);
    expect(camera, findsNWidgets(3));
    await tester.tap(camera.first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(camera.last);
    await tester.tap(camera.last);
    await tester.pumpAndSettle();

    expect(limites, [3, 1]);
  });

  testWidgets('critério "Informativo" da elaboração já marca o teste como informativo', (tester) async {
    final projetoService = _FakeExecucaoProjetoService();
    await tester.pumpWidget(_app(
      ensaio: EnsaioModel(tipo: TipoEnsaio.luminosidade, nome: 'Luminosidade', ferramentasNecessarias: const ['Luxímetro']),
      sala: SalaModel(
        id: 'S1',
        nome: 'Sala 1',
        area: 10,
        volume: 30,
        grau: GrauSala.d,
        configEnsaios: const {'luminosidade': {'pontos': '1', 'criterio': ' informativo '}},
      ),
      database: _FakeExecucaoDatabase(),
      projetoService: projetoService,
    ));
    await tester.pump();

    await tester.enterText(find.bySemanticsLabel('Ponto 1 (lux)'), '420');
    final concluir = find.text('Concluir Ensaio');
    await tester.ensureVisible(concluir);
    await tester.tap(concluir);
    await tester.pumpAndSettle();

    final resultado = projetoService.resultados.single;
    expect(resultado.conforme, isNull);
    expect(resultado.dados['informativo'], isTrue);
  });

  testWidgets('Informativo grava o teste sem conformidade, mesmo com critério calculado', (tester) async {
    final database = _FakeExecucaoDatabase();
    final projetoService = _FakeExecucaoProjetoService();
    await tester.pumpWidget(_app(
      ensaio: _ensaioVelocidade(),
      sala: _sala(tipo: TipoEnsaio.velocidadeFluxo),
      database: database,
      projetoService: projetoService,
      tipoProjeto: EnsaioModel.tipoPesagem,
      dimensoesPorPonto: const ['1250 x 730'],
    ));
    await tester.pump();

    await tester.enterText(find.bySemanticsLabel('Ponto 1'), '0.46');
    final conformidade = find.text('Selecione');
    await tester.ensureVisible(conformidade);
    await tester.tap(conformidade);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Informativo').last);
    await tester.pumpAndSettle();
    final concluir = find.text('Concluir Ensaio');
    await tester.ensureVisible(concluir);
    await tester.tap(concluir);
    await tester.pumpAndSettle();

    final resultado = projetoService.resultados.single;
    expect(resultado.conforme, isNull);
    expect(resultado.dados['informativo'], isTrue);
  });

  testWidgets('Admin/Supervisor encerra incompleto só confirmando, sem código do autenticador', (tester) async {
    final database = _FakeExecucaoDatabase();
    final projetoService = _FakeExecucaoProjetoService();
    await tester.pumpWidget(_app(
      ensaio: _ensaioVelocidade(),
      sala: _sala(tipo: TipoEnsaio.velocidadeFluxo),
      database: database,
      projetoService: projetoService,
      usuarioPrivilegiado: true,
    ));
    await tester.pump();

    final encerrar = find.text('Encerrar Incompleto');
    await tester.ensureVisible(encerrar);
    await tester.tap(encerrar);
    await tester.pumpAndSettle();

    expect(find.textContaining('código do autenticador do Supervisor/Admin para encerrar'), findsNothing);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Encerrar'));
    await tester.pumpAndSettle();

    expect(projetoService.resultados, hasLength(1));
  });

  testWidgets('tela de execução cabe no tablet em pé e deitado', (tester) async {
    for (final tamanho in const [Size(800, 1280), Size(1280, 800)]) {
      tester.view.physicalSize = tamanho;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(_app(
        ensaio: _ensaioVelocidade(),
        sala: _sala(tipo: TipoEnsaio.velocidadeFluxo),
        database: _FakeExecucaoDatabase(),
        projetoService: _FakeExecucaoProjetoService(),
        usuarioPrivilegiado: true,
      ));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$tamanho');
      expect(find.text('Concluir Ensaio'), findsOneWidget);
    }
    tester.view.reset();
  });

  testWidgets('valor digitado à mão fica marcado como manual no histórico', (tester) async {
    final database = _FakeExecucaoDatabase();
    final projetoService = _FakeExecucaoProjetoService();
    await tester.pumpWidget(_app(
      ensaio: _ensaioVelocidade(),
      sala: _sala(tipo: TipoEnsaio.velocidadeFluxo),
      database: database,
      projetoService: projetoService,
    ));
    await tester.pump();

    await tester.enterText(find.bySemanticsLabel('Ponto 1'), '0.5');
    await _concluirComConformidade(tester);

    expect(database.pontos.single['valor05um'], '0.5');
    final leituras = projetoService.historicos.single.detalhes['leituras'] as List;
    expect(leituras.single['origem05um'], 'manual');
    expect(projetoService.historicos.single.campo, 'leituras_ensaio');
  });
}

EnsaioModel _ensaioVelocidade() => EnsaioModel(
      tipo: TipoEnsaio.velocidadeFluxo,
      nome: 'Velocidade e Uniformidade do Fluxo de Ar',
      ferramentasNecessarias: const ['Anemômetro'],
    );

Future<void> _concluirComConformidade(WidgetTester tester) async {
  final conformidade = find.text('Selecione');
  await tester.ensureVisible(conformidade);
  await tester.tap(conformidade);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Conforme').last);
  await tester.pumpAndSettle();
  final concluir = find.text('Concluir Ensaio');
  await tester.ensureVisible(concluir);
  await tester.tap(concluir);
  await tester.pumpAndSettle();
}
