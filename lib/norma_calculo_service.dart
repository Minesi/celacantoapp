// lib/norma_calculo_service.dart
// Motor de cálculo configurável para regras de norma técnica (contagem de partículas, trocas de ar).
// Nenhum valor da norma é fixado aqui: a tabela real e a fórmula para áreas acima do limite ainda
// não foram enviadas pelo cliente ("dever de casa" da reunião de requisitos) e devem ser injetadas
// via configuração assim que estiverem disponíveis.
import 'criterios_contagem.dart';
import 'ensaio_model.dart';
import 'filtro_model.dart';
import 'regras_analises.dart';
import 'sala_model.dart';

class FaixaPontosContagem {
  final double areaMaximaM2; // Limite superior (inclusive) desta faixa
  final int pontosExigidos;

  const FaixaPontosContagem({required this.areaMaximaM2, required this.pontosExigidos});
}

class NormaCalculoService {
  /// Tabela de referência (área -> nº de pontos exigidos), ordenada por área crescente.
  final List<FaixaPontosContagem> tabelaPontosContagem;

  /// Fórmula usada para áreas acima do limite coberto pela tabela.
  final int Function(double areaM2)? formulaAcimaDoLimite;

  NormaCalculoService({this.tabelaPontosContagem = const [], this.formulaAcimaDoLimite});

  /// Nº de pontos de leitura de contagem de partículas exigidos para uma sala.
  /// Retorna null quando a tabela/fórmula ainda não foi configurada.
  int? calcularPontosContagemParticulas(double areaM2) {
    for (final faixa in tabelaPontosContagem) {
      if (areaM2 <= faixa.areaMaximaM2) {
        return faixa.pontosExigidos;
      }
    }
    return formulaAcimaDoLimite?.call(areaM2);
  }

  /// Aberturas do visor da Capela (abertura %, área m², mínimo e máximo em m/s), da elaboração.
  static List<Map<String, dynamic>> aberturasDoVisor(SalaModel sala) =>
      _listaDeMapas(sala.configEnsaios[TipoEnsaio.velocidadeFluxo.name]?['aberturas']);

  /// Pares de salas do HVAC (sala de maior pressão = esta; `menor`, `minimo`, `maximo` em Pa).
  /// A visualização do fluxo usa os mesmos pares.
  static List<Map<String, dynamic>> paresDePressao(SalaModel sala) =>
      _listaDeMapas(sala.configEnsaios[TipoEnsaio.pressao.name]?['pares']);

  /// Capela de Exaustão: ambientes do diferencial de pressão (`maior` → `menor`, `minimo`/`maximo` em Pa),
  /// digitados na elaboração. Ficam fora de `pares` para não mudar a visualização do fluxo da capela.
  static List<Map<String, dynamic>> ambientesDePressao(SalaModel sala) =>
      _listaDeMapas(sala.configEnsaios[TipoEnsaio.pressao.name]?['ambientes']);

  static List<Map<String, dynamic>> _listaDeMapas(dynamic valor) => valor is List
      ? [
          for (final item in valor)
            if (item is Map) Map<String, dynamic>.from(item),
        ]
      : const [];

  static bool ensaioPorFiltro(TipoEnsaio tipo) =>
      tipo == TipoEnsaio.avaliacaoFiltragem ||
      tipo == TipoEnsaio.velocidadeFluxo ||
      tipo == TipoEnsaio.estanqueidade ||
      tipo == TipoEnsaio.pressao ||
      tipo == TipoEnsaio.integridadeFiltros ||
      tipo == TipoEnsaio.vazaoInsuflacao ||
      tipo == TipoEnsaio.perdaCargaFiltros;

  /// Nº de pontos que o técnico precisa registrar para um ensaio numa sala.
  /// HVAC: ensaios por filtro exigem 1 ponto por unidade de filtro (saída) da sala.
  /// Demais tipos (equipamento sem filtros cadastrados): a quantidade definida na elaboração.
  int pontosExigidos(SalaModel sala, TipoEnsaio tipo) {
    final minimoUm = sala.totalFiltros > 0 ? sala.totalFiltros : 1;
    final configuracao = sala.configEnsaios[tipo.name] ?? const <String, dynamic>{};
    final pontosConfigurados = int.tryParse(configuracao['pontos']?.toString() ?? '') ?? 0;
    if (RegrasAnalises.ehAnalise(tipo)) return RegrasAnalises.celulas(sala, tipo).length;
    switch (tipo) {
      case TipoEnsaio.recuperacaoParticulas:
      case TipoEnsaio.quedaEnergia:
        return 3; // inicial / gerada / final
      case TipoEnsaio.inducaoContaminacao:
        return 1;
      case TipoEnsaio.visualizacaoFluxo:
      case TipoEnsaio.pressao:
        // HVAC: um ponto por par de salas definido na elaboração.
        final pares = paresDePressao(sala).length;
        if (pares > 0) return pares;
        if (tipo == TipoEnsaio.visualizacaoFluxo) return 1;
        final ambientes = ambientesDePressao(sala).length;
        if (ambientes > 0) return ambientes;
      case TipoEnsaio.temperaturaUmidade:
        return pontosConfigurados > 0 ? pontosConfigurados : 1;
      case TipoEnsaio.velocidadeFluxo:
        // Capela: os pontos se repetem em cada abertura do visor.
        final aberturas = aberturasDoVisor(sala).length;
        if (aberturas > 0) return (pontosConfigurados > 0 ? pontosConfigurados : 1) * aberturas;
      default:
        break;
    }
    if (sala.totalFiltros == 0) return pontosConfigurados > 0 ? pontosConfigurados : 1;
    switch (tipo) {
      case TipoEnsaio.velocidadeFluxo:
        return sala.totalFiltros * (pontosConfigurados > 0 ? pontosConfigurados : 1);
      case TipoEnsaio.contagemParticulas:
        if (pontosConfigurados > 0) return pontosConfigurados;
        return calcularPontosContagemParticulas(sala.area) ?? minimoUm;
      case TipoEnsaio.nivelRuido:
      case TipoEnsaio.luminosidade:
      case TipoEnsaio.paralelismoFluxo:
        return pontosConfigurados > 0 ? pontosConfigurados : 1;
      default:
        return minimoUm;
    }
  }

  /// Pontos a registrar em campo: Contagem e Ruído repetem os pontos em cada estado escolhido.
  int pontosExigidosParaExecucao(SalaModel sala, TipoEnsaio tipo) =>
      pontosExigidos(sala, tipo) * EstadosMedicao.daSala(sala, tipo).length;

  /// Filtro correspondente a cada ponto (null quando o ensaio não é por filtro).
  List<FiltroModel?> filtrosDosPontos(SalaModel sala, TipoEnsaio tipo) {
    final total = pontosExigidos(sala, tipo);
    final unidades = sala.unidadesDeFiltro;
    if (!ensaioPorFiltro(tipo) || unidades.isEmpty || paresDePressao(sala).isNotEmpty && tipo == TipoEnsaio.pressao) {
      return List.filled(total, null);
    }
    if (tipo == TipoEnsaio.velocidadeFluxo) {
      final pontosPorFiltro = int.tryParse(sala.configEnsaios[tipo.name]?['pontos']?.toString() ?? '') ?? 1;
      return [
        for (final filtro in unidades)
          for (var ponto = 0; ponto < pontosPorFiltro; ponto++) filtro,
      ];
    }
    return unidades;
  }

  List<String> rotulosDosPontos(SalaModel sala, TipoEnsaio tipo) {
    final total = pontosExigidos(sala, tipo);
    if (tipo == TipoEnsaio.recuperacaoParticulas || tipo == TipoEnsaio.quedaEnergia) {
      return const ['Inicial', 'Gerada', 'Final'];
    }
    if (tipo == TipoEnsaio.inducaoContaminacao) return const ['Penetração no lado limpo (%)'];
    if (RegrasAnalises.ehAnalise(tipo)) return [for (final celula in RegrasAnalises.celulas(sala, tipo)) celula.rotulo];
    final pares = paresDePressao(sala);
    if ((tipo == TipoEnsaio.pressao || tipo == TipoEnsaio.visualizacaoFluxo) && pares.isNotEmpty) {
      return [for (final par in pares) '${sala.nome} → ${par['menor'] ?? '-'}'];
    }
    final ambientes = ambientesDePressao(sala);
    if (tipo == TipoEnsaio.pressao && ambientes.isNotEmpty) {
      return [for (final par in ambientes) '${par['maior'] ?? '-'} → ${par['menor'] ?? '-'}'];
    }
    if (tipo == TipoEnsaio.visualizacaoFluxo) return const ['Sentido do fluxo'];
    final aberturas = aberturasDoVisor(sala);
    if (tipo == TipoEnsaio.velocidadeFluxo && aberturas.isNotEmpty) {
      final porAbertura = total ~/ aberturas.length;
      return List.generate(
        total,
        (i) => 'Abertura ${aberturas[i ~/ porAbertura]['abertura'] ?? '-'}% — Ponto ${i % porAbertura + 1}',
      );
    }
    final filtros = filtrosDosPontos(sala, tipo);
    return List.generate(total, (i) {
      final filtro = filtros[i];
      if (filtro == null) return 'Ponto ${i + 1}';
      if (tipo == TipoEnsaio.velocidadeFluxo) {
        final pontosPorFiltro = int.tryParse(sala.configEnsaios[tipo.name]?['pontos']?.toString() ?? '') ?? 1;
        final numeroFiltro = (i ~/ pontosPorFiltro) + 1;
        final indiceFiltro = (i % pontosPorFiltro) + 1;
        return 'F$numeroFiltro (${filtro.tipo.name.toUpperCase()}) — Ponto $indiceFiltro';
      }
      return 'Filtro ${i + 1} (${filtro.tipo.name.toUpperCase()})';
    });
  }

  /// Nº de trocas de ar por hora = soma das vazões medidas (m³/h) / volume da sala (m³).
  double calcularNumeroTrocasDeAr({required List<double> vazoesPorDifusor, required double volumeSalaM3}) {
    if (volumeSalaM3 <= 0) return 0;
    final somaVazoes = vazoesPorDifusor.fold<double>(0, (soma, v) => soma + v);
    return somaVazoes / volumeSalaM3;
  }
}
