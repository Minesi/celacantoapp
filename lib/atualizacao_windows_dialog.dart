// lib/atualizacao_windows_dialog.dart
// Ao abrir o app no Windows: havendo versão nova publicada, mostra o progresso do download e
// instala sozinho (lib/atualizacao_windows_service.dart). Sem internet ou com falha, o app segue
// normalmente e tenta de novo na próxima abertura.
import 'dart:async';

import 'package:flutter/material.dart';

import 'atualizacao_windows_service.dart';

Future<void> verificarAtualizacaoAoAbrir(
  GlobalKey<NavigatorState> navegador, {
  AtualizacaoWindowsService? servico,
}) async {
  final atualizacao = servico ?? AtualizacaoWindowsService();
  final InfoAtualizacao? info;
  try {
    info = await atualizacao.verificar();
  } catch (erro) {
    debugPrint('Verificação de atualização não concluída: $erro');
    return;
  }
  if (info == null) return;
  await WidgetsBinding.instance.endOfFrame;
  final contexto = navegador.currentContext;
  if (contexto == null || !contexto.mounted) return;

  final progresso = ValueNotifier<double?>(null);
  unawaited(showDialog<void>(
    context: contexto,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text('Atualizando para a versão ${info!.versao}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (info.notas.isNotEmpty) ...[Text(info.notas), const SizedBox(height: 12)],
            ValueListenableBuilder<double?>(
              valueListenable: progresso,
              builder: (_, valor, _) => LinearProgressIndicator(value: valor),
            ),
            const SizedBox(height: 8),
            const Text(
              'O aplicativo vai fechar e abrir de novo já atualizado. Seus dados continuam salvos.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    ),
  ));

  try {
    final instalador = await atualizacao.baixar(info, aoAvancar: (fracao) => progresso.value = fracao);
    await atualizacao.instalarEFechar(instalador);
  } catch (erro) {
    debugPrint('Atualização não concluída: $erro');
    navegador.currentState?.pop();
    final aviso = navegador.currentContext;
    if (aviso != null && aviso.mounted) {
      ScaffoldMessenger.maybeOf(aviso)?.showSnackBar(
        const SnackBar(content: Text('Não foi possível atualizar agora. O app tenta de novo na próxima abertura.')),
      );
    }
  }
}
