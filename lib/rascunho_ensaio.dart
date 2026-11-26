// lib/rascunho_ensaio.dart
// Rascunho local das leituras de um ensaio em andamento (um arquivo JSON por projeto/sala/ensaio),
// para não perder os valores digitados se o técnico voltar sem querer ou o Android encerrar o app.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

class RascunhoEnsaio {
  const RascunhoEnsaio._();

  static String chave(String projetoId, String salaId, String ensaioTipo) =>
      '$projetoId|$salaId|$ensaioTipo'.replaceAll(RegExp(r'[^A-Za-z0-9_.|-]'), '_').replaceAll('|', '__');

  static Future<File> _arquivo(String chave) async {
    final base = await getApplicationSupportDirectory();
    final pasta = Directory('${base.path}${Platform.pathSeparator}rascunhos_ensaio');
    if (!await pasta.exists()) await pasta.create(recursive: true);
    return File('${pasta.path}${Platform.pathSeparator}$chave.json');
  }

  /// Falhas de armazenamento nunca atrapalham o preenchimento: o rascunho é só uma proteção extra.
  static Future<void> salvar(String chave, Map<String, dynamic> dados) async {
    try {
      await (await _arquivo(chave)).writeAsString(jsonEncode(dados), flush: true);
    } catch (e) {
      debugPrint('Rascunho do ensaio não salvo: $e');
    }
  }

  static Future<Map<String, dynamic>?> ler(String chave) async {
    try {
      final arquivo = await _arquivo(chave);
      if (!await arquivo.exists()) return null;
      final dados = jsonDecode(await arquivo.readAsString());
      return dados is Map ? Map<String, dynamic>.from(dados) : null;
    } catch (e) {
      debugPrint('Rascunho do ensaio não lido: $e');
      return null;
    }
  }

  static Future<void> apagar(String chave) async {
    try {
      final arquivo = await _arquivo(chave);
      if (await arquivo.exists()) await arquivo.delete();
    } catch (e) {
      debugPrint('Rascunho do ensaio não removido: $e');
    }
  }
}
