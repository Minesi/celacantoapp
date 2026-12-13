// lib/sincronizacao_projeto.dart
// Decide o que um projeto pendente no aparelho precisa enviar para o documento que já existe na nuvem.
// Só os campos de campo que mudaram vão no envio: as regras do Firestore recusam o técnico que toca em
// qualquer outro campo (salas, máquinas etc.), mesmo que o valor seja o mesmo em outro formato.
import 'projeto_model.dart';

class AlteracoesProjeto {
  /// Campos a gravar com merge (sem o histórico).
  final Map<String, dynamic> campos;

  /// Entradas do histórico local que a nuvem ainda não tem (vão por arrayUnion).
  final List<Map<String, dynamic>> historicoNovo;

  const AlteracoesProjeto({required this.campos, required this.historicoNovo});

  bool get vazio => campos.isEmpty && historicoNovo.isEmpty;
}

class SincronizacaoProjeto {
  const SincronizacaoProjeto._();

  /// Campos de resultado de campo que o técnico pode alterar (espelho de firestore.rules).
  static const List<String> camposDeCampo = [
    'ferramentasEscaneadas',
    'leiturasOcr',
    'pontosLeitura',
    'resultadosEnsaios',
    'paralelismo',
  ];

  static int ordemDoStatus(Object? status) {
    final indice = StatusRelatorio.values.indexWhere((s) => s.name == status?.toString());
    return indice < 0 ? 0 : indice;
  }

  /// Relatório aprovado é definitivo: o que ficou pendente no aparelho não é mais enviado.
  static bool nuvemAprovada(Object? statusNuvem) => statusNuvem?.toString() == StatusRelatorio.aprovado.name;

  /// A nuvem já passou da etapa de campo (aprovação em andamento ou concluída).
  static bool nuvemJaAvancou(Object? statusNuvem) =>
      ordemDoStatus(statusNuvem) >= StatusRelatorio.aprovadoElaborador.index;

  static AlteracoesProjeto alteracoes({
    required Map<String, dynamic> local,
    required Map<String, dynamic> nuvem,
  }) {
    final campos = <String, dynamic>{};
    for (final campo in camposDeCampo) {
      final valorLocal = local[campo];
      if (valorLocal == null) continue;
      if (!iguais(valorLocal, nuvem[campo])) campos[campo] = valorLocal;
    }
    // O status só avança (não há devolução); um aparelho atrasado nunca faz o relatório voltar.
    if (ordemDoStatus(local['status']) > ordemDoStatus(nuvem['status'])) {
      campos['status'] = local['status'];
    }
    return AlteracoesProjeto(
      campos: campos,
      historicoNovo: historicoAusente(local['history'], nuvem['history']),
    );
  }

  static List<Map<String, dynamic>> historicoAusente(Object? local, Object? nuvem) {
    final daNuvem = nuvem is List ? nuvem : const [];
    return [
      if (local is List)
        for (final entrada in local)
          if (entrada is Map && !daNuvem.any((existente) => iguais(entrada, existente)))
            Map<String, dynamic>.from(entrada),
    ];
  }

  /// Igualdade profunda entre o que veio do SQLite (JSON) e do Firestore: 1 e 1.0 contam como iguais.
  static bool iguais(Object? a, Object? b) {
    if (a is num && b is num) return a == b;
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final chave in a.keys) {
        if (!b.containsKey(chave) || !iguais(a[chave], b[chave])) return false;
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!iguais(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }
}
