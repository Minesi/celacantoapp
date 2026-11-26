import 'package:celacantoapp/sessao_local.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('sessão só é considerada encerrada depois de "Sair" e volta a ficar ativa no login', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const sessao = SessaoLocal();

    expect(await sessao.encerradaPeloUsuario(), isFalse);

    await sessao.marcarEncerrada();
    expect(await sessao.encerradaPeloUsuario(), isTrue);

    await sessao.marcarAtiva();
    expect(await sessao.encerradaPeloUsuario(), isFalse);
  });
}
