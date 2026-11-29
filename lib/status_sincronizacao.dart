// lib/status_sincronizacao.dart
// Faixa da tela inicial com a situação da conexão e dos projetos que ainda não subiram para a nuvem.
import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'app_theme.dart';

import 'database_helper.dart';

class StatusSincronizacao extends StatefulWidget {
  const StatusSincronizacao({super.key});

  @override
  State<StatusSincronizacao> createState() => _StatusSincronizacaoState();
}

class _StatusSincronizacaoState extends State<StatusSincronizacao> {
  bool _online = true;
  int _pendentes = 0;
  StreamSubscription<List<ConnectivityResult>>? _assinatura;
  Timer? _atualizacao;

  @override
  void initState() {
    super.initState();
    _atualizar();
    _assinatura = Connectivity().onConnectivityChanged.listen((resultados) {
      _definirConexao(resultados);
      _contarPendentes();
    });
    _atualizacao = Timer.periodic(const Duration(seconds: 30), (_) => _contarPendentes());
  }

  @override
  void dispose() {
    _assinatura?.cancel();
    _atualizacao?.cancel();
    super.dispose();
  }

  void _definirConexao(List<ConnectivityResult> resultados) {
    final online = resultados.any((resultado) => resultado != ConnectivityResult.none);
    if (mounted && online != _online) setState(() => _online = online);
  }

  Future<void> _atualizar() async {
    try {
      _definirConexao(await Connectivity().checkConnectivity());
    } catch (_) {
      // Sem leitura de conexão, a faixa assume que está online.
    }
    await _contarPendentes();
  }

  Future<void> _contarPendentes() async {
    try {
      final pendentes = (await DatabaseHelper().getProjetosPendentes()).length;
      if (mounted && pendentes != _pendentes) setState(() => _pendentes = pendentes);
    } catch (_) {
      // Contagem indisponível: mantém o último valor.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_online && _pendentes == 0) return const SizedBox.shrink();
    final offline = !_online;
    final texto = [
      if (offline) 'Sem internet — você pode continuar trabalhando; os dados sobem quando a conexão voltar.',
      if (_pendentes > 0) '$_pendentes projeto${_pendentes == 1 ? '' : 's'} aguardando envio.',
    ].join(' ');
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: offline ? Colors.orange[50] : Colors.blue[50],
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              offline ? Icons.cloud_off_outlined : Icons.cloud_upload_outlined,
              size: 18,
              color: offline ? Colors.orange[800] : AppCores.azul,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(texto, style: const TextStyle(fontSize: 12))),
          ],
        ),
      ),
    );
  }
}
