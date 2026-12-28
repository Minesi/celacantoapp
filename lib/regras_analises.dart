// lib/regras_analises.dart
// Ensaios por análise (Nitrogênio, Ar Comprimido e Ar Climatizado): a elaboração define os pontos de
// amostragem (nome e nº da amostra, em configEnsaios['equipamento']['pontosAmostragem']) e, em cada ensaio,
// os parâmetros analisados com o critério de cada um (configEnsaios[<ensaio>]['parametros']). Em campo há um
// valor por ponto × parâmetro, na ordem de [RegrasAnalises.celulas].
// Espelho no backend: functions/regras_analises.js (mudar os dois juntos).
import 'ensaio_model.dart';
import 'sala_model.dart';

class ParametroAnalise {
  final String chave;
  final String nome;
  final String unidade;
  // Limites como digitados na elaboração ('' = sem limite daquele lado).
  final String minimo;
  final String maximo;
  final bool maximoEstrito; // "< 1,5" em vez de "≤"
  final bool qualitativo; // resultado em texto (Odor, Cor, Ausente...)
  final String esperado; // qualitativo: resultado exigido ('' = sem critério)
  final bool informativo;
  final bool calculado; // Relação I/E: calculada, não digitada em campo
  final bool noPontoExterno; // também medido no ponto externo de referência (Ar Climatizado)
  final bool referenciaNoExterno; // no ponto externo é só referência da I/E: critério "N/A", sem julgamento
  final bool naoAplicavel; // este ponto não tem critério para o parâmetro ("N/A")

  const ParametroAnalise({
    required this.chave,
    required this.nome,
    this.unidade = '',
    this.minimo = '',
    this.maximo = '',
    this.maximoEstrito = false,
    this.qualitativo = false,
    this.esperado = '',
    this.informativo = false,
    this.calculado = false,
    this.noPontoExterno = false,
    this.referenciaNoExterno = false,
    this.naoAplicavel = false,
  });

  /// Parâmetro como avaliado em [ponto]: no externo, o de referência fica sem critério.
  ParametroAnalise noPonto(PontoAmostragem ponto) =>
      ponto.externo && referenciaNoExterno ? comConfiguracao(const {}, naoAplicavel: true) : this;

  /// Critério escolhido na elaboração sobre o padrão do catálogo.
  ParametroAnalise comConfiguracao(Map<String, dynamic> config, {bool naoAplicavel = false}) => ParametroAnalise(
        chave: chave,
        nome: nome,
        unidade: unidade,
        minimo: config['minimo']?.toString().trim() ?? minimo,
        maximo: config['maximo']?.toString().trim() ?? maximo,
        maximoEstrito: maximoEstrito,
        qualitativo: qualitativo,
        esperado: config['esperado']?.toString().trim() ?? esperado,
        informativo: config['informativo'] is bool ? config['informativo'] as bool : informativo,
        calculado: calculado,
        noPontoExterno: noPontoExterno,
        referenciaNoExterno: referenciaNoExterno,
        naoAplicavel: naoAplicavel,
      );

  Map<String, dynamic> toConfiguracao() => {
        'chave': chave,
        if (qualitativo) 'esperado': esperado else ...{'minimo': minimo, 'maximo': maximo},
        'informativo': informativo,
      };

  bool get semCriterio =>
      naoAplicavel || informativo || (qualitativo ? esperado.isEmpty : minimo.isEmpty && maximo.isEmpty);

  String get rotulo => unidade.isEmpty ? nome : '$nome ($unidade)';

  /// Critério impresso: "Informativo", "Ausente", "19,5 a 23,5 %", "≤ 0,1 mg/m³", "< 1,5".
  String get textoCriterio {
    if (naoAplicavel) return 'N/A';
    if (semCriterio) return 'Informativo';
    if (qualitativo) return esperado;
    final sufixo = unidade.isEmpty ? '' : ' $unidade';
    final min = _limite(minimo);
    final max = _limite(maximo);
    if (minimo.isNotEmpty && maximo.isNotEmpty) return '$min a $max$sufixo';
    if (maximo.isNotEmpty) return '${maximoEstrito ? '<' : '≤'} $max$sufixo';
    return '≥ $min$sufixo';
  }

  static String _limite(String valor) => valor.replaceAll('.', ',');

  /// Conformidade de um resultado; null = sem critério ou valor não numérico.
  bool? conforme(String valor) {
    if (semCriterio) return null;
    final texto = valor.trim();
    if (texto.isEmpty) return null;
    if (qualitativo) return RegrasAnalises.normalizar(texto) == RegrasAnalises.normalizar(esperado);
    final numero = RegrasAnalises.numero(texto);
    if (numero == null) return null;
    final min = RegrasAnalises.numero(minimo);
    final max = RegrasAnalises.numero(maximo);
    if (min != null && numero < min) return false;
    if (max != null && (maximoEstrito ? numero >= max : numero > max)) return false;
    return true;
  }
}

class PontoAmostragem {
  final String ponto;
  final String amostra;
  final bool externo;

  const PontoAmostragem({required this.ponto, this.amostra = '', this.externo = false});

  factory PontoAmostragem.fromMap(Map<String, dynamic> m) => PontoAmostragem(
        ponto: m['ponto']?.toString().trim() ?? '',
        amostra: m['amostra']?.toString().trim() ?? '',
        externo: m['externo'] == true,
      );
}

/// Valor que o técnico registra em campo: um parâmetro em um ponto de amostragem.
class CelulaAnalise {
  final int indicePonto;
  final PontoAmostragem ponto;
  final ParametroAnalise parametro;

  const CelulaAnalise({required this.indicePonto, required this.ponto, required this.parametro});

  String get rotulo => '${ponto.ponto} — ${parametro.rotulo}';
}

class RegrasAnalises {
  const RegrasAnalises._();

  static const String chavePontos = 'pontosAmostragem';
  static const String chaveRelacaoIE = 'relacaoIE';
  static const String chaveFungos = 'fungos';

  static const ParametroAnalise _fungosClimatizado = ParametroAnalise(
      chave: chaveFungos, nome: 'Fungos', unidade: 'UFC/m³', maximo: '750', noPontoExterno: true, referenciaNoExterno: true);

  /// Parâmetros de cada ensaio, na ordem do relatório do cliente, com o critério padrão.
  static const Map<TipoEnsaio, List<ParametroAnalise>> padroes = {
    // Nitrogênio (CCR-OUT26-002): todos informativos.
    TipoEnsaio.particulasViaveis: [
      ParametroAnalise(chave: 'bacterias', nome: 'Bactérias', unidade: 'UFC/m³', informativo: true),
      ParametroAnalise(chave: chaveFungos, nome: 'Fungos', unidade: 'UFC/m³', informativo: true),
    ],
    TipoEnsaio.gasesNitrogenio: [
      ParametroAnalise(chave: 'oxigenio', nome: 'Oxigênio', unidade: 'ppm', informativo: true),
      ParametroAnalise(chave: 'monoxidoCarbono', nome: 'Monóxido de Carbono', unidade: 'ppm', informativo: true),
      ParametroAnalise(chave: 'dioxidoCarbono', nome: 'Dióxido de Carbono', unidade: 'ppm', informativo: true),
      ParametroAnalise(chave: 'pureza', nome: 'Pureza de Nitrogênio', unidade: '%', informativo: true),
      ParametroAnalise(chave: 'odor', nome: 'Odor', qualitativo: true, informativo: true),
      ParametroAnalise(chave: 'cor', nome: 'Cor', qualitativo: true, informativo: true),
    ],
    // Ar Comprimido (CCR-OUT26-108): ISO 8573-2 e ISO 8573-6.
    TipoEnsaio.teorOleo: [
      ParametroAnalise(chave: 'oleo', nome: 'Teor de Óleo', unidade: 'mg/m³', maximo: '0,1'),
    ],
    TipoEnsaio.contaminantesGasosos: [
      ParametroAnalise(chave: 'oxigenio', nome: 'Oxigênio', unidade: '%', minimo: '19,5', maximo: '23,5'),
      ParametroAnalise(chave: 'hidrocarbonetos', nome: 'Hidrocarbonetos', unidade: 'ppm', maximo: '3'),
      ParametroAnalise(chave: 'dioxidoEnxofre', nome: 'Dióxido de Enxofre', unidade: 'ppm', maximo: '1'),
      ParametroAnalise(chave: 'monoxidoNitrogenio', nome: 'Monóxido de Nitrogênio', unidade: 'ppm', maximo: '2'),
      ParametroAnalise(chave: 'dioxidoNitrogenio', nome: 'Dióxido de Nitrogênio', unidade: 'ppm', maximo: '2'),
      ParametroAnalise(chave: 'enxofreTotal', nome: 'Enxofre Total', unidade: 'ppm', maximo: '1'),
      ParametroAnalise(chave: 'sulfetoHidrogenio', nome: 'Sulfeto de Hidrogênio', unidade: 'ppm', maximo: '5'),
      ParametroAnalise(chave: 'monoxidoCarbono', nome: 'Monóxido de Carbono', unidade: 'ppm', maximo: '500'),
      ParametroAnalise(chave: 'dioxidoCarbono', nome: 'Dióxido de Carbono', unidade: 'ppm', maximo: '500'),
    ],
    // Ar Climatizado (CCR-NOV26-057): ABNT NBR 17037:2023.
    TipoEnsaio.microbiologiaAr: [
      _fungosClimatizado,
      ParametroAnalise(
          chave: chaveRelacaoIE, nome: 'Relação Interno/Externo (I/E)', maximo: '1,5', maximoEstrito: true, calculado: true),
      ParametroAnalise(chave: 'bacterias', nome: 'Bactérias Mesófilas', unidade: 'UFC/m³', maximo: '500'),
      ParametroAnalise(
          chave: 'fungosPatogenicos', nome: 'Fungos Patogênicos e Toxigênicos', qualitativo: true, informativo: true),
    ],
    TipoEnsaio.dioxidoCarbono: [
      ParametroAnalise(chave: 'co2', nome: 'Dióxido de Carbono (CO₂)', unidade: 'ppm', maximo: '700', noPontoExterno: true),
    ],
    TipoEnsaio.parametrosFisicosAr: [
      ParametroAnalise(chave: 'temperatura', nome: 'Temperatura do Ar', unidade: '°C', minimo: '21', maximo: '26'),
      ParametroAnalise(chave: 'umidade', nome: 'Umidade Relativa do Ar', unidade: '%', minimo: '35', maximo: '65'),
      ParametroAnalise(chave: 'velocidade', nome: 'Velocidade do Ar', unidade: 'm/s', maximo: '0,20'),
    ],
    TipoEnsaio.materialParticulado: [
      ParametroAnalise(chave: 'pm10', nome: 'Particulado PM10', unidade: 'µg/m³', maximo: '50'),
      ParametroAnalise(chave: 'pm25', nome: 'Particulado PM2,5', unidade: 'µg/m³', maximo: '25'),
    ],
  };

  static bool ehAnalise(TipoEnsaio tipo) => padroes.containsKey(tipo);

  /// Tipos de projeto cujos ensaios são análises por ponto de amostragem.
  static bool usaPontosAmostragem(String? tipoProjeto) =>
      tipoProjeto == EnsaioModel.tipoNitrogenio ||
      tipoProjeto == EnsaioModel.tipoArComprimido ||
      tipoProjeto == EnsaioModel.tipoArClimatizado;

  /// Só o Ar Climatizado tem ponto externo de referência (Relação I/E).
  static bool temPontoExterno(String? tipoProjeto) => tipoProjeto == EnsaioModel.tipoArClimatizado;

  static List<PontoAmostragem> pontos(SalaModel sala) {
    final lista = sala.configEnsaios['equipamento']?[chavePontos];
    return lista is List
        ? [
            for (final item in lista)
              if (item is Map) PontoAmostragem.fromMap(Map<String, dynamic>.from(item)),
          ]
        : const [];
  }

  /// Parâmetros escolhidos na elaboração (todos do catálogo quando não há escolha gravada).
  static List<ParametroAnalise> parametros(SalaModel sala, TipoEnsaio tipo) {
    final catalogo = padroes[tipo] ?? const <ParametroAnalise>[];
    final escolhidos = sala.configEnsaios[tipo.name]?['parametros'];
    if (escolhidos is! List) return catalogo;
    final porChave = {
      for (final item in escolhidos)
        if (item is Map) item['chave']?.toString() ?? '': Map<String, dynamic>.from(item),
    };
    return [
      for (final parametro in catalogo)
        if (porChave.containsKey(parametro.chave)) parametro.comConfiguracao(porChave[parametro.chave]!),
    ];
  }

  /// Valores digitados em campo, ponto a ponto (o ponto externo só mede os parâmetros marcados para ele).
  static List<CelulaAnalise> celulas(SalaModel sala, TipoEnsaio tipo) {
    final params = parametros(sala, tipo).where((p) => !p.calculado).toList();
    return [
      for (final (indice, ponto) in pontos(sala).indexed)
        for (final parametro in params)
          if (!ponto.externo || parametro.noPontoExterno)
            CelulaAnalise(indicePonto: indice, ponto: ponto, parametro: parametro.noPonto(ponto)),
    ];
  }

  static String normalizar(String texto) => texto.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  /// Número de um resultado de laboratório: "<1" = 1, "≤ 0,58 ppm" = 0,58, "99,99%" = 99,99.
  static double? numero(String? valor) {
    final achado = RegExp(r'-?\d+(?:[.,]\d+)?').firstMatch(valor ?? '');
    return achado == null ? null : double.tryParse(achado.group(0)!.replaceAll(',', '.'));
  }

  /// Fungos do ponto ÷ fungos do ponto externo, cortado em duas casas como no relatório da cliente
  /// (14 ÷ 32 = 0,43); null sem os dois valores ou com externo zero.
  static double? relacaoIE(String? fungosPonto, String? fungosExterno) {
    final interno = numero(fungosPonto);
    final externo = numero(fungosExterno);
    if (interno == null || externo == null || externo == 0) return null;
    return (interno / externo * 100 + 1e-9).floorToDouble() / 100;
  }

  /// Relação I/E de cada ponto interno (índice do ponto → valor), a partir dos valores de campo.
  static Map<int, double?> relacoesIE(SalaModel sala, TipoEnsaio tipo, List<String> valores) {
    final params = parametros(sala, tipo);
    if (!params.any((p) => p.chave == chaveRelacaoIE)) return const {};
    final fungos = <int, String>{};
    for (final (i, celula) in celulas(sala, tipo).indexed) {
      if (celula.parametro.chave == chaveFungos && i < valores.length) fungos[celula.indicePonto] = valores[i];
    }
    final pontosDaSala = pontos(sala);
    final externo = pontosDaSala.indexWhere((p) => p.externo);
    return {
      for (final (i, ponto) in pontosDaSala.indexed)
        if (!ponto.externo) i: externo < 0 ? null : relacaoIE(fungos[i], fungos[externo]),
    };
  }

  /// Resultados não numéricos em parâmetros quantitativos.
  static List<String> errosDosValores(SalaModel sala, TipoEnsaio tipo, List<String> valores) => [
        for (final (i, celula) in celulas(sala, tipo).indexed)
          if (i < valores.length && valores[i].trim().isNotEmpty && !celula.parametro.qualitativo && numero(valores[i]) == null)
            '${celula.rotulo}: informe um número (ex.: 17,5 ou <1).',
      ];

  /// Conformidade do ensaio: não conforme se algum resultado (ou a I/E) não atende; null se nada é julgado.
  static bool? conformeDoEnsaio(SalaModel sala, TipoEnsaio tipo, List<String> valores) {
    final julgados = <bool>[
      for (final (i, celula) in celulas(sala, tipo).indexed)
        if (i < valores.length) ?celula.parametro.conforme(valores[i]),
    ];
    final ie = parametros(sala, tipo).where((p) => p.chave == chaveRelacaoIE).firstOrNull;
    if (ie != null) {
      for (final valor in relacoesIE(sala, tipo, valores).values) {
        if (valor != null) julgados.add(ie.conforme(valor.toString()) ?? true);
      }
    }
    if (julgados.isEmpty) return null;
    return !julgados.contains(false);
  }

  /// Todos os parâmetros escolhidos são informativos (o ensaio já vem marcado como Informativo em campo).
  static bool todosInformativos(SalaModel sala, TipoEnsaio tipo) {
    final params = parametros(sala, tipo);
    return params.isNotEmpty && params.every((p) => p.semCriterio);
  }
}
