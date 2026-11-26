// lib/criterios_contagem.dart
// Estados de medição (repouso/operação) e limites da Contagem de Partículas por classificação.
// Graus A–D: IN 35/2019 (ANVISA). ISO 5–8: ISO 14644-1 (mesmo limite nos dois estados).
// Os limites só preenchem a elaboração; o usuário pode digitar outros valores.
// Espelho no backend: functions/criterios_contagem.js.
import 'ensaio_model.dart';
import 'sala_model.dart';

class EstadosMedicao {
  const EstadosMedicao._();

  static const String repouso = 'repouso';
  static const String operacao = 'operacao';
  static const String ambos = 'ambos';

  /// Ruído do equipamento sem separação por estado (ex.: Capela de Exaustão).
  static const String unico = 'unico';

  /// Escolhas da elaboração (valor gravado em configEnsaios[tipo]['estado']).
  static const Map<String, String> opcoes = {
    repouso: 'Repouso',
    operacao: 'Operação',
    ambos: 'Repouso e Operação',
  };

  /// Ensaios medidos por estado: Contagem de Partículas e Nível de Ruído.
  static bool aplicavel(TipoEnsaio tipo) => tipo == TipoEnsaio.contagemParticulas || tipo == TipoEnsaio.nivelRuido;

  /// Como [aplicavel], mas respeita o ruído marcado como [unico] na elaboração.
  static bool aplicavelNaSala(SalaModel sala, TipoEnsaio tipo) =>
      aplicavel(tipo) && sala.configEnsaios[tipo.name]?['estado']?.toString() != unico;

  static String rotulo(String estado) => estado == operacao ? 'Operação' : 'Repouso';

  /// Estados que o técnico mede, na ordem do relatório; sem escolha registrada, mede os dois.
  static List<String> doConfig(Map<String, dynamic>? config) => switch (config?['estado']?.toString()) {
        repouso => const [repouso],
        operacao => const [operacao],
        _ => const [repouso, operacao],
      };

  static List<String> daSala(SalaModel sala, TipoEnsaio tipo) =>
      aplicavelNaSala(sala, tipo) ? doConfig(sala.configEnsaios[tipo.name]) : const [repouso];
}

class ClassificacaoContagem {
  const ClassificacaoContagem._();

  static const List<String> opcoes = ['Grau A', 'Grau B', 'Grau C', 'Grau D', 'ISO 5', 'ISO 6', 'ISO 7', 'ISO 8'];

  // (0,5 µm, 5 µm) em partículas/m³; null = não definido pela norma.
  static const Map<String, Map<String, (int?, int?)>> _limites = {
    'Grau A': {EstadosMedicao.repouso: (3520, 20), EstadosMedicao.operacao: (3520, 20)},
    'Grau B': {EstadosMedicao.repouso: (3520, 29), EstadosMedicao.operacao: (352000, 2930)},
    'Grau C': {EstadosMedicao.repouso: (352000, 2930), EstadosMedicao.operacao: (3520000, 29300)},
    'Grau D': {EstadosMedicao.repouso: (3520000, 29300), EstadosMedicao.operacao: (null, null)},
    'ISO 5': {EstadosMedicao.repouso: (3520, null), EstadosMedicao.operacao: (3520, null)},
    'ISO 6': {EstadosMedicao.repouso: (35200, 293), EstadosMedicao.operacao: (35200, 293)},
    'ISO 7': {EstadosMedicao.repouso: (352000, 2930), EstadosMedicao.operacao: (352000, 2930)},
    'ISO 8': {EstadosMedicao.repouso: (3520000, 29300), EstadosMedicao.operacao: (3520000, 29300)},
  };

  /// Limites da norma para a classificação no estado; vazio se a classificação não for conhecida.
  static Map<String, int> limites(String? classe, String estado) {
    final par = _limites[classe]?[estado];
    if (par == null) return const {};
    return {'criterioMax': ?par.$1, 'criterioMax5um': ?par.$2};
  }

  /// Classificação escolhida para o estado; sem escolha, o grau da sala (HVAC).
  static String? doEstado(SalaModel sala, String estado) {
    final escolhida = sala.configEnsaios[TipoEnsaio.contagemParticulas.name]?['classe_$estado']?.toString() ?? '';
    if (escolhida.isNotEmpty) return escolhida;
    return sala.filtros.isEmpty && sala.handlingUnitId.isEmpty ? null : 'Grau ${sala.grau.name.toUpperCase()}';
  }

  /// Limites usados na validação: digitados na elaboração para o estado, senão os da classificação.
  static Map<String, dynamic> criteriosDoEstado(SalaModel sala, String estado) {
    final config = sala.configEnsaios[TipoEnsaio.contagemParticulas.name] ?? const <String, dynamic>{};
    final padrao = limites(doEstado(sala, estado), estado);
    dynamic escolher(String campo) {
      final digitado = config['${campo}_$estado']?.toString().trim() ?? '';
      return digitado.isNotEmpty ? digitado : padrao[campo];
    }

    return {'criterioMax': ?escolher('criterioMax'), 'criterioMax5um': ?escolher('criterioMax5um')};
  }
}
