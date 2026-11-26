// lib/sessao_local.dart
// Guarda se o usuário tocou em "Sair". A sessão do Firebase Auth é mantida mesmo assim, porque
// o login offline em campo depende dela; este marcador só impede de reabrir a tela inicial sozinha.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SessaoLocal {
  static const String _chaveEncerrada = 'sessao_encerrada_pelo_usuario';

  final FlutterSecureStorage _storage;

  const SessaoLocal({FlutterSecureStorage storage = const FlutterSecureStorage()}) : _storage = storage;

  /// Falha ao ler o armazenamento conta como sessão encerrada: o app pede o login em vez de entrar.
  Future<bool> encerradaPeloUsuario() async {
    try {
      return await _storage.read(key: _chaveEncerrada) == '1';
    } catch (_) {
      return true;
    }
  }

  Future<void> marcarEncerrada() => _storage.write(key: _chaveEncerrada, value: '1');

  Future<void> marcarAtiva() => _storage.delete(key: _chaveEncerrada);

  static const String _chaveUltimoEmail = 'ultimo_email_login';

  Future<String> ultimoEmail() async {
    try {
      return await _storage.read(key: _chaveUltimoEmail) ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> salvarUltimoEmail(String email) async {
    try {
      await _storage.write(key: _chaveUltimoEmail, value: email.trim().toLowerCase());
    } catch (_) {
      // Lembrar o e-mail é só conveniência.
    }
  }
}
