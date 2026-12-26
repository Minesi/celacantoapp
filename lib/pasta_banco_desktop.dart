// lib/pasta_banco_desktop.dart
// No computador o sqflite (ffi) grava o banco em "<pasta de onde o app abriu>\.dart_tool\...", que no
// app instalado é a pasta do programa (C:\Program Files\...). O banco passa para a pasta de dados do
// usuário, fora da instalação: a atualização automática troca os arquivos do programa sem tocar nos
// dados, e o banco não depende de permissão de escrita em Program Files.
import 'dart:io';

import 'package:path/path.dart' as p;

class PastaBancoDesktop {
  const PastaBancoDesktop._();

  /// Arquivos do banco do SQLite (o principal e os auxiliares do modo WAL/journal).
  static const List<String> _sufixos = ['', '-wal', '-shm', '-journal'];

  static final String _subpastaAntiga = p.join('.dart_tool', 'sqflite_common_ffi', 'databases');

  /// Onde o banco pode estar antes da mudança, na ordem de busca: relativo à pasta de onde o app abriu
  /// (padrão do sqflite_common_ffi) e na instalação antiga em Program Files (até a 1.3.1 o instalador
  /// exigia administrador e instalava lá; desde a 1.3.2 instala na pasta do usuário), incluindo a cópia
  /// que o Windows redireciona para VirtualStore.
  static List<String> pastasAntigas([Map<String, String>? ambiente]) {
    final env = ambiente ?? Platform.environment;
    const instalacaoAntiga = 'Celacanto Relatorios';
    return [
      p.absolute(_subpastaAntiga),
      if (env['ProgramFiles'] case final programFiles?) p.join(programFiles, instalacaoAntiga, _subpastaAntiga),
      if (env['LOCALAPPDATA'] case final local?)
        p.join(local, 'VirtualStore', 'Program Files', instalacaoAntiga, _subpastaAntiga),
    ];
  }

  /// Copia o banco da pasta antiga para a nova na primeira abertura depois da mudança. Não copia se a
  /// pasta nova já tiver o banco (ele é o mais recente) e não apaga o antigo (fica como cópia de segurança).
  /// Retorna true quando copiou.
  static Future<bool> migrar({
    required String pastaAntiga,
    required String pastaNova,
    required String nomeDoArquivo,
  }) async {
    final antigo = File(p.join(pastaAntiga, nomeDoArquivo));
    final novo = File(p.join(pastaNova, nomeDoArquivo));
    await Directory(pastaNova).create(recursive: true);
    if (p.equals(pastaAntiga, pastaNova) || await novo.exists() || !await antigo.exists()) return false;
    for (final sufixo in _sufixos) {
      final origem = File('${antigo.path}$sufixo');
      if (await origem.exists()) await origem.copy('${novo.path}$sufixo');
    }
    return true;
  }
}
