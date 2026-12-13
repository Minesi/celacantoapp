// lib/ensaio_model.dart
import 'sala_model.dart';

enum TipoEnsaio {
  avaliacaoFiltragem,
  velocidadeFluxo,
  contagemParticulas,
  estanqueidade, // legado: substituído por integridadeFiltros (Integridade e Estanqueidade)
  pressao,
  integridadeFiltros,
  nivelRuido,
  luminosidade,
  paralelismoFluxo,
  recuperacaoParticulas,
  quedaEnergia,
  vazaoInsuflacao,
  perdaCargaFiltros,
  visualizacaoFluxo,
  inducaoContaminacao, // CSB: penetração do aerossol do lado sujo para o lado limpo
  temperaturaUmidade, // HVAC: temperatura (principal) e umidade (secundária) por ponto
  // Análises por ponto de amostragem × parâmetro (lib/regras_analises.dart).
  particulasViaveis, // Nitrogênio
  gasesNitrogenio, // Nitrogênio: O₂, CO, CO₂, pureza, cor e odor
  teorOleo, // Ar Comprimido
  contaminantesGasosos, // Ar Comprimido
  microbiologiaAr, // Ar Climatizado: fungos, relação I/E, bactérias e fungos patogênicos
  dioxidoCarbono, // Ar Climatizado
  parametrosFisicosAr, // Ar Climatizado: temperatura, umidade e velocidade
  materialParticulado, // Ar Climatizado: PM10 e PM2,5
}

/// Unidade exibida ao lado do campo "Critério" da elaboração (null quando o critério é descritivo).
String? unidadeDoCriterio(TipoEnsaio tipo) => switch (tipo) {
      TipoEnsaio.avaliacaoFiltragem || TipoEnsaio.perdaCargaFiltros || TipoEnsaio.pressao => 'Pa',
      TipoEnsaio.integridadeFiltros || TipoEnsaio.estanqueidade || TipoEnsaio.inducaoContaminacao => '%',
      TipoEnsaio.nivelRuido => 'dB',
      TipoEnsaio.luminosidade => 'lux',
      TipoEnsaio.paralelismoFluxo => '°',
      TipoEnsaio.velocidadeFluxo => 'm/s',
      TipoEnsaio.vazaoInsuflacao => 'trocas/h',
      TipoEnsaio.recuperacaoParticulas => 'min',
      _ => null,
    };

/// Critério escrito como "Informativo" na elaboração: o teste não tem critério de aceitação e a
/// conformidade já vem marcada como Informativo em campo.
bool criterioEhInformativo(Object? criterio) =>
    (criterio?.toString().trim().toLowerCase() ?? '') == 'informativo';

class EnsaioModel {
  final TipoEnsaio tipo;
  final String nome;
  final List<String> ferramentasNecessarias; // Tipos de instrumento exigidos por este ensaio
  final List<GrauSala> aplicavelGraus; // Graus de sala em que este ensaio é exigido
  final List<String> aplicavelTiposProjeto; // Vazio = todos os tipos de projeto
  final bool selecionavel; // false = só mantido para abrir projetos antigos

  EnsaioModel({
    required this.tipo,
    required this.nome,
    this.ferramentasNecessarias = const [],
    this.aplicavelGraus = const [GrauSala.a, GrauSala.b, GrauSala.c, GrauSala.d],
    this.aplicavelTiposProjeto = const [],
    this.selecionavel = true,
  });

  bool aplicavelAoTipoProjeto(String? tipoProjeto) =>
      aplicavelTiposProjeto.isEmpty || aplicavelTiposProjeto.contains(tipoProjeto);

  Map<String, dynamic> toMap() {
    return {
      'tipo': tipo.name,
      'nome': nome,
      'ferramentasNecessarias': ferramentasNecessarias,
      'aplicavelGraus': aplicavelGraus.map((g) => g.name).toList(),
      'aplicavelTiposProjeto': aplicavelTiposProjeto,
    };
  }

  factory EnsaioModel.fromMap(Map<String, dynamic> data) {
    return EnsaioModel(
      tipo: TipoEnsaio.values.firstWhere(
        (t) => t.name == data['tipo'],
        orElse: () => TipoEnsaio.pressao,
      ),
      nome: data['nome']?.toString() ?? '',
      ferramentasNecessarias: List<String>.from(data['ferramentasNecessarias'] ?? const []),
      aplicavelGraus: ((data['aplicavelGraus'] ?? const []) as List)
          .map((g) => GrauSala.values.firstWhere((x) => x.name == g, orElse: () => GrauSala.d))
          .toList(),
      aplicavelTiposProjeto: List<String>.from(data['aplicavelTiposProjeto'] ?? const []),
    );
  }

  static const String tipoFluxoLaminar = 'Fluxo Laminar';
  static const String tipoCabineSegurancaBiologica = 'Cabine de Segurança Biológica';
  // Na elaboração as três cabines ficam num só tipo, "Cabine", com o subtipo escolhido em seguida.
  // O projeto continua gravado com o subtipo (modelo Word, regras e projetos antigos não mudam).
  static const String tipoCabine = 'Cabine';
  static const String tipoCapelaExaustao = 'Capela de Exaustão';
  static const String tipoHvac = 'HVAC';
  // Antes "Pesagem"; o backend reconhece os dois pelo trecho "pesagem".
  static const String tipoPesagem = 'Cabine de Pesagem';
  // Mesmos ensaios e regras da Pesagem; o ruído é medido sem separar repouso/operação.
  static const String tipoAmostragem = 'Cabine de Amostragem';
  // Utilidades: ensaios por análise em pontos de amostragem (lib/regras_analises.dart).
  static const String tipoNitrogenio = 'Nitrogênio';
  static const String tipoArComprimido = 'Ar Comprimido';
  static const String tipoArClimatizado = 'Ar Climatizado';

  /// Pesagem e Amostragem seguem o mesmo modelo de anexos e as mesmas regras de campo.
  static bool usaRegrasDaPesagem(String? tipoProjeto) => tipoProjeto == tipoPesagem || tipoProjeto == tipoAmostragem;

  /// Tipos cujo modelo mede o ruído numa única série, sem repouso/operação.
  static bool ruidoSemEstado(String? tipoProjeto) => tipoProjeto == tipoCapelaExaustao || tipoProjeto == tipoAmostragem;

  static const List<String> tiposDeProjeto = [
    tipoFluxoLaminar,
    tipoCabineSegurancaBiologica,
    tipoCapelaExaustao,
    tipoHvac,
    tipoPesagem,
    tipoAmostragem,
    tipoNitrogenio,
    tipoArComprimido,
    tipoArClimatizado,
  ];

  /// Subtipos do tipo "Cabine" na elaboração, com o rótulo curto exibido.
  static const Map<String, String> subtiposCabine = {
    tipoCabineSegurancaBiologica: 'Segurança Biológica',
    tipoPesagem: 'Pesagem',
    tipoAmostragem: 'Amostragem',
  };

  /// Tipos oferecidos na elaboração: as cabines aparecem agrupadas em "Cabine".
  static const List<String> tiposDaElaboracao = [
    tipoFluxoLaminar,
    tipoCabine,
    tipoCapelaExaustao,
    tipoHvac,
    tipoNitrogenio,
    tipoArComprimido,
    tipoArClimatizado,
  ];

  /// Tipo exibido na elaboração para um tipo de projeto gravado (subtipo de cabine → "Cabine").
  static String? grupoDoTipo(String? tipoProjeto) => subtiposCabine.containsKey(tipoProjeto) ? tipoCabine : tipoProjeto;

  static List<EnsaioModel> catalogoDoTipo(String? tipoProjeto) =>
      catalogoPadrao().where((e) => e.selecionavel && e.aplicavelAoTipoProjeto(tipoProjeto)).toList();

  // Mesma ordem dos testes do relatório de qualificação (numeração TESTE 1..N segue esta lista).
  static List<EnsaioModel> catalogoPadrao() {
    return [
      EnsaioModel(
        tipo: TipoEnsaio.avaliacaoFiltragem,
        nome: 'Avaliação do Sistema de Filtragem',
        ferramentasNecessarias: const ['Manômetro'],
        aplicavelTiposProjeto: const [tipoFluxoLaminar, tipoPesagem, tipoAmostragem, tipoCabineSegurancaBiologica],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.velocidadeFluxo,
        nome: 'Velocidade e Uniformidade do Fluxo de Ar',
        ferramentasNecessarias: const ['Anemômetro'],
        aplicavelTiposProjeto: const [tipoFluxoLaminar, tipoPesagem, tipoAmostragem, tipoCabineSegurancaBiologica, tipoCapelaExaustao],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.vazaoInsuflacao,
        nome: 'Vazão de Insuflação e Nº de Trocas de Ar',
        ferramentasNecessarias: const ['Balômetro'],
        aplicavelTiposProjeto: const [tipoHvac, tipoCapelaExaustao],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.perdaCargaFiltros,
        nome: 'Perda de Carga dos Filtros HEPA',
        ferramentasNecessarias: const ['Manômetro'],
        aplicavelTiposProjeto: const [tipoHvac],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.integridadeFiltros,
        nome: 'Integridade de Filtros',
        ferramentasNecessarias: const ['Fotômetro'],
        aplicavelTiposProjeto: const [tipoFluxoLaminar, tipoPesagem, tipoAmostragem, tipoCabineSegurancaBiologica, tipoHvac],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.nivelRuido,
        nome: 'Nível de Ruído',
        ferramentasNecessarias: const ['Decibelímetro'],
        aplicavelTiposProjeto: const [tipoFluxoLaminar, tipoPesagem, tipoAmostragem, tipoCabineSegurancaBiologica, tipoCapelaExaustao],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.luminosidade,
        nome: 'Luminosidade',
        ferramentasNecessarias: const ['Luxímetro'],
        aplicavelTiposProjeto: const [tipoFluxoLaminar, tipoPesagem, tipoAmostragem, tipoCabineSegurancaBiologica, tipoCapelaExaustao],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.paralelismoFluxo,
        nome: 'Paralelismo do Fluxo de Ar',
        ferramentasNecessarias: const ['Máquina de Fumaça'],
        aplicavelTiposProjeto: const [tipoFluxoLaminar, tipoPesagem, tipoAmostragem],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.pressao,
        nome: 'Diferencial de Pressão entre Salas',
        ferramentasNecessarias: const ['Manômetro'],
        aplicavelTiposProjeto: const [tipoHvac, tipoCapelaExaustao],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.visualizacaoFluxo,
        nome: 'Visualização do Fluxo de Ar',
        ferramentasNecessarias: const ['Máquina de Fumaça'],
        aplicavelTiposProjeto: const [
          tipoFluxoLaminar,
          tipoHvac,
          tipoPesagem,
          tipoAmostragem,
          tipoCabineSegurancaBiologica,
          tipoCapelaExaustao,
        ],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.temperaturaUmidade,
        nome: 'Uniformidade de Temperatura e Umidade',
        ferramentasNecessarias: const ['Termohigrômetro'],
        aplicavelTiposProjeto: const [tipoHvac],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.contagemParticulas,
        nome: 'Contagem de Partículas',
        ferramentasNecessarias: const ['Contador de Partículas'],
        aplicavelTiposProjeto: const [tipoFluxoLaminar, tipoPesagem, tipoAmostragem, tipoCabineSegurancaBiologica, tipoHvac],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.inducaoContaminacao,
        nome: 'Indução de Contaminação',
        ferramentasNecessarias: const ['Fotômetro'],
        aplicavelTiposProjeto: const [tipoFluxoLaminar, tipoCabineSegurancaBiologica],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.recuperacaoParticulas,
        nome: 'Recuperação de Partículas',
        ferramentasNecessarias: const ['Contador de Partículas'],
        // O modelo do cliente aplica a recuperação também em salas grau D.
        aplicavelTiposProjeto: const [tipoHvac],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.quedaEnergia,
        nome: 'Queda de Energia',
        ferramentasNecessarias: const ['Contador de Partículas'],
        aplicavelGraus: const [GrauSala.a, GrauSala.b, GrauSala.c],
        aplicavelTiposProjeto: const [tipoHvac],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.particulasViaveis,
        nome: 'Contagem de Partículas Viáveis',
        ferramentasNecessarias: const ['Amostrador de Ar'],
        aplicavelTiposProjeto: const [tipoNitrogenio],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.gasesNitrogenio,
        nome: 'Oxigênio, Monóxido de Carbono, Dióxido de Carbono, Pureza de Nitrogênio, Cor e Odor',
        ferramentasNecessarias: const ['Cromatógrafo Gasoso'],
        aplicavelTiposProjeto: const [tipoNitrogenio],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.teorOleo,
        nome: 'Verificação do Teor de Óleo',
        ferramentasNecessarias: const ['Cromatógrafo Gasoso'],
        aplicavelTiposProjeto: const [tipoArComprimido],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.contaminantesGasosos,
        nome: 'Contaminantes Gasosos (CO, CO₂, SO₂, O₂, NOx e Enxofre Total)',
        ferramentasNecessarias: const ['Cromatógrafo Gasoso'],
        aplicavelTiposProjeto: const [tipoArComprimido],
      ),
      // Ar Climatizado: o relatório de referência não traz a tabela de instrumentos; as ferramentas abaixo
      // seguem o texto da metodologia e aguardam confirmação da cliente (Material Particulado sem instrumento).
      EnsaioModel(
        tipo: TipoEnsaio.microbiologiaAr,
        nome: 'Contagem de Fungos, Bactérias e Relação I/E',
        ferramentasNecessarias: const ['Amostrador de Ar'],
        aplicavelTiposProjeto: const [tipoArClimatizado],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.dioxidoCarbono,
        nome: 'Concentração de Dióxido de Carbono',
        ferramentasNecessarias: const ['Analisador de CO2'],
        aplicavelTiposProjeto: const [tipoArClimatizado],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.parametrosFisicosAr,
        nome: 'Temperatura, Umidade e Velocidade do Ar',
        ferramentasNecessarias: const ['Termohigrômetro', 'Termo-Anemômetro'],
        aplicavelTiposProjeto: const [tipoArClimatizado],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.materialParticulado,
        nome: 'Material Particulado (PM10 e PM2,5)',
        aplicavelTiposProjeto: const [tipoArClimatizado],
      ),
      EnsaioModel(
        tipo: TipoEnsaio.estanqueidade,
        nome: 'Estanqueidade',
        ferramentasNecessarias: const ['Balômetro'],
        aplicavelTiposProjeto: const [tipoHvac],
        selecionavel: false,
      ),
    ];
  }
}
