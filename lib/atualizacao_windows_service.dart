// lib/atualizacao_windows_service.dart
// Atualização automática do app no Windows (no celular quem atualiza é a Play Store).
// Ao abrir, o app lê o manifesto publicado no Firebase Hosting por scripts/publicar_windows.ps1:
//   {"versao": "1.3.2", "build": 6, "url": "https://.../CelacantoRelatorios-Setup-1.3.2.exe",
//    "sha256": "<hash do instalador>", "notas": "..."}
// Havendo versão mais nova, baixa o instalador, confere o SHA-256, roda o instalador em modo
// silencioso e fecha o app; o instalador reabre o app já atualizado. Os dados locais ficam fora
// da pasta de instalação (ver main.dart), então a troca dos arquivos não mexe neles.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;

class InfoAtualizacao {
  final String versao;
  final int build;
  final Uri url;
  final String sha256;
  final String notas;

  const InfoAtualizacao({
    required this.versao,
    required this.build,
    required this.url,
    required this.sha256,
    this.notas = '',
  });

  /// null quando o manifesto está incompleto (nesse caso não há atualização a fazer).
  static InfoAtualizacao? doJson(Map<String, dynamic> json) {
    final versao = json['versao']?.toString().trim() ?? '';
    final url = Uri.tryParse(json['url']?.toString() ?? '');
    final sha256 = json['sha256']?.toString().trim().toLowerCase() ?? '';
    if (versao.isEmpty || url == null || url.scheme != 'https' || sha256.length != 64) return null;
    return InfoAtualizacao(
      versao: versao,
      build: int.tryParse(json['build']?.toString() ?? '') ?? 0,
      url: url,
      sha256: sha256,
      notas: json['notas']?.toString() ?? '',
    );
  }
}

class AtualizacaoWindowsService {
  static final Uri manifesto = Uri.parse('https://ocrion-eda2a.web.app/atualizacoes/windows/versao.json');
  static const Duration _limiteConsulta = Duration(seconds: 10);

  static bool get suportado => !kIsWeb && Platform.isWindows && kReleaseMode;

  /// Compara "1.3.10" com "1.3.9" número a número; com a mesma versão, vale o build.
  static bool ehMaisNova({
    required String versaoRemota,
    required int buildRemoto,
    required String versaoLocal,
    required int buildLocal,
  }) {
    List<int> partes(String versao) =>
        versao.split('+').first.split('.').map((parte) => int.tryParse(parte.trim()) ?? 0).toList();
    final remota = partes(versaoRemota);
    final local = partes(versaoLocal);
    for (var i = 0; i < 3; i++) {
      final r = i < remota.length ? remota[i] : 0;
      final l = i < local.length ? local[i] : 0;
      if (r != l) return r > l;
    }
    return buildRemoto > buildLocal;
  }

  /// Versão publicada mais nova que a instalada, ou null (sem internet, manifesto inválido ou em dia).
  Future<InfoAtualizacao?> verificar() async {
    final cliente = HttpClient()..connectionTimeout = _limiteConsulta;
    try {
      final requisicao = await cliente.getUrl(manifesto).timeout(_limiteConsulta);
      requisicao.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final resposta = await requisicao.close().timeout(_limiteConsulta);
      if (resposta.statusCode != HttpStatus.ok) return null;
      final corpo = await resposta.transform(utf8.decoder).join().timeout(_limiteConsulta);
      final info = InfoAtualizacao.doJson(Map<String, dynamic>.from(jsonDecode(corpo) as Map));
      if (info == null) return null;
      final instalado = await PackageInfo.fromPlatform();
      final maisNova = ehMaisNova(
        versaoRemota: info.versao,
        buildRemoto: info.build,
        versaoLocal: instalado.version,
        buildLocal: int.tryParse(instalado.buildNumber) ?? 0,
      );
      return maisNova ? info : null;
    } finally {
      cliente.close(force: true);
    }
  }

  /// Baixa o instalador para a pasta temporária e confere o SHA-256 do manifesto.
  Future<File> baixar(InfoAtualizacao info, {void Function(double? fracao)? aoAvancar}) async {
    final cliente = HttpClient()..connectionTimeout = _limiteConsulta;
    try {
      final resposta = await (await cliente.getUrl(info.url)).close();
      if (resposta.statusCode != HttpStatus.ok) {
        throw HttpException('Download do instalador falhou (HTTP ${resposta.statusCode}).', uri: info.url);
      }
      final total = resposta.contentLength;
      final bytes = BytesBuilder(copy: false);
      await for (final parte in resposta) {
        bytes.add(parte);
        aoAvancar?.call(total > 0 ? bytes.length / total : null);
      }
      final conteudo = bytes.takeBytes();
      final hash = await Sha256().hash(conteudo);
      final hex = hash.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      if (hex != info.sha256) {
        throw const FormatException('O instalador baixado não confere com o publicado. Tente novamente.');
      }
      final arquivo = File(p.join(Directory.systemTemp.path, 'CelacantoRelatorios-Setup-${info.versao}.exe'));
      await arquivo.writeAsBytes(conteudo, flush: true);
      return arquivo;
    } finally {
      cliente.close(force: true);
    }
  }

  /// Roda o instalador sem perguntas e fecha o app (o instalador reabre o app no fim).
  Future<Never> instalarEFechar(File instalador) async {
    await Process.start(
      instalador.path,
      const ['/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/CLOSEAPPLICATIONS'],
      mode: ProcessStartMode.detached,
    );
    exit(0);
  }
}
