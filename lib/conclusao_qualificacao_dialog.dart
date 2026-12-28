// lib/conclusao_qualificacao_dialog.dart
// Conclusão da qualificação informada pelo supervisor ao aprovar e emitir o relatório.
import 'package:flutter/material.dart';
import 'relatorio/relatorio_documento.dart';

/// Pergunta a conclusão; null se cancelado. Com [comInformativo] (Nitrogênio, como no relatório da
/// cliente) há também "Informativo", que vale sozinho ou junto de Cumpre/Não cumpre.
Future<ConclusaoQualificacao?> perguntarConclusaoQualificacao(BuildContext context, {bool comInformativo = false}) =>
    showDialog<ConclusaoQualificacao>(
      context: context,
      builder: (_) => _ConclusaoQualificacaoDialog(comInformativo: comInformativo),
    );

class _ConclusaoQualificacaoDialog extends StatefulWidget {
  final bool comInformativo;
  const _ConclusaoQualificacaoDialog({required this.comInformativo});

  @override
  State<_ConclusaoQualificacaoDialog> createState() => _ConclusaoQualificacaoDialogState();
}

class _ConclusaoQualificacaoDialogState extends State<_ConclusaoQualificacaoDialog> {
  final _comentarios = TextEditingController();
  bool? _cumpre;
  bool _informativo = false;

  @override
  void dispose() {
    _comentarios.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Conclusão da qualificação'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('O sistema está qualificado em seu desempenho?'),
            if (widget.comInformativo)
              CheckboxListTile(
                value: _informativo,
                onChanged: (v) => setState(() => _informativo = v ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Informativo'),
                subtitle: const Text('Se marcado, Cumpre/Não cumpre é opcional.'),
              ),
            // Tocar de novo na opção marcada a desmarca (necessário para voltar a "só Informativo").
            RadioGroup<bool>(
              groupValue: _cumpre,
              onChanged: (v) => setState(() => _cumpre = v),
              child: Column(
                children: [
                  RadioListTile<bool>(value: true, toggleable: widget.comInformativo, title: const Text('Cumpre')),
                  RadioListTile<bool>(value: false, toggleable: widget.comInformativo, title: const Text('Não cumpre')),
                ],
              ),
            ),
            TextField(
              controller: _comentarios,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Comentários (opcional)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: _cumpre == null && !_informativo
                ? null
                : () => Navigator.of(context).pop(ConclusaoQualificacao(
                      cumpre: _cumpre,
                      informativo: _informativo,
                      comentarios: _comentarios.text.trim(),
                    )),
            child: const Text('Emitir relatório'),
          ),
        ],
      );
}
