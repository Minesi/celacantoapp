import 'package:celacantoapp/limite_observacoes.dart';
import 'package:flutter_test/flutter_test.dart';

TextEditingValue _aplicar(String anterior, String novo) {
  var valor = TextEditingValue(text: novo);
  for (final formatador in LimiteObservacoes.formatadores) {
    valor = formatador.formatEditUpdate(TextEditingValue(text: anterior), valor);
  }
  return valor;
}

void main() {
  test('conta quebras manuais e linhas longas', () {
    expect(LimiteObservacoes.linhasOcupadas(''), 0);
    expect(LimiteObservacoes.linhasOcupadas('a\nb\nc'), 3);
    expect(LimiteObservacoes.linhasOcupadas('x' * 150), 2);
  });

  test('bloqueia a sexta linha e mantém o texto anterior', () {
    const cinco = '1\n2\n3\n4\n5';
    expect(_aplicar('', cinco).text, cinco);
    expect(_aplicar(cinco, '$cinco\n6').text, cinco);
  });

  test('limita o total de caracteres', () {
    expect(_aplicar('', 'x' * 700).text.length, LimiteObservacoes.caracteresTotais);
  });
}
