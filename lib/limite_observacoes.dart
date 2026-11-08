// lib/limite_observacoes.dart
// Observações dos ensaios ocupam 5 linhas fixas no relatório Word (tags {obs_1}..{obs_5});
// o backend quebra o texto com as mesmas constantes (functions/modelo_cliente.js).
import 'package:flutter/services.dart';

class LimiteObservacoes {
  const LimiteObservacoes._();

  static const int linhas = 5;
  static const int caracteresPorLinha = 100;
  static const int caracteresTotais = linhas * caracteresPorLinha;

  /// Nº de linhas que o texto ocupa no relatório (quebras manuais + quebra automática por largura).
  static int linhasOcupadas(String texto) {
    if (texto.isEmpty) return 0;
    return texto.split('\n').fold(0, (soma, paragrafo) {
      if (paragrafo.isEmpty) return soma + 1;
      return soma + ((paragrafo.length + caracteresPorLinha - 1) ~/ caracteresPorLinha);
    });
  }

  static List<TextInputFormatter> get formatadores => [
        LengthLimitingTextInputFormatter(caracteresTotais),
        TextInputFormatter.withFunction(
          (anterior, novo) => linhasOcupadas(novo.text) > linhas ? anterior : novo,
        ),
      ];
}
