import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import 'riservata.dart';

const cifrePin = 6;

/// Popup «Area riservata»: sei caselle per il PIN, solo tastiera numerica. La casella attiva si sposta da sola a ogni
/// cifra (e torna indietro cancellando); alla sesta cifra il PIN parte verso il portale, che lo verifica.
/// Il telefono ricorda il PIN giusto per 24 ore (Riservata.pinRicordato).
/// Risponde true se il PIN e' giusto.
Future<bool> chiediPin(BuildContext context) async =>
    await showDialog<bool>(context: context, builder: (_) => const _DialogoPin()) ?? false;

class _DialogoPin extends StatefulWidget {
  const _DialogoPin();

  @override
  State<_DialogoPin> createState() => _DialogoPinState();
}

class _DialogoPinState extends State<_DialogoPin> {
  // un solo campo di testo, invisibile sopra le caselle: cosi' cancellare, incollare e la tastiera del telefono
  // funzionano come in ogni campo; le caselle mostrano le cifre e quale si sta scrivendo
  final _campo = TextEditingController();
  final _fuoco = FocusNode();
  bool _attesa = false;
  String? _errore;

  @override
  void initState() {
    super.initState();
    _fuoco.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _campo.dispose();
    _fuoco.dispose();
    super.dispose();
  }

  Future<void> _cambia(String v) async {
    setState(() {
      if (v.isNotEmpty) _errore = null;
    });
    if (v.length < cifrePin || _attesa) return;
    setState(() => _attesa = true);
    try {
      await Riservata.entra(v);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      _campo.clear();
      setState(() {
        _attesa = false;
        _errore = e is ApiException ? e.message : 'Verifica non riuscita. Riprova.';
      });
      _fuoco.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final scritte = _campo.text.length;
    return AlertDialog(
      title: const Text('Area riservata'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24), // le sei caselle stanno anche sui telefoni stretti
      contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Inserisci il PIN dello staff', style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 16),
        Stack(alignment: Alignment.center, children: [
          ExcludeSemantics(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < cifrePin; i++)
                _Casella(
                  piena: i < scritte,
                  // la casella in cui finira' la prossima cifra
                  attiva: _fuoco.hasFocus && !_attesa && i == scritte,
                  errore: _errore != null,
                ),
            ]),
          ),
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              child: Semantics(
                label: 'PIN di $cifrePin cifre, $scritte inserite',
                child: TextField(
                  controller: _campo,
                  focusNode: _fuoco,
                  autofocus: true,
                  // sempre attivo: spegnerlo durante la verifica chiuderebbe la tastiera (le cifre in piu' sono ignorate)
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(cifrePin)],
                  maxLines: 1,
                  autocorrect: false,
                  enableSuggestions: false,
                  enableInteractiveSelection: false,
                  showCursor: false,
                  obscureText: true,
                  decoration: const InputDecoration(border: InputBorder.none, counterText: ''),
                  onChanged: _cambia,
                ),
              ),
            ),
          ),
        ]),
        SizedBox(
          height: 44,
          child: Center(
            child: _attesa
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                : _errore != null
                    ? Semantics(
                        liveRegion: true,
                        child: Text(_errore!, textAlign: TextAlign.center, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.error, fontWeight: FontWeight.w700)),
                      )
                    : null,
          ),
        ),
      ]),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Annulla'))],
    );
  }
}

class _Casella extends StatelessWidget {
  final bool piena;
  final bool attiva;
  final bool errore;
  const _Casella({required this.piena, required this.attiva, required this.errore});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: 34,
      height: 50,
      margin: const EdgeInsets.symmetric(horizontal: 3),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: attiva ? c.secondary : errore ? c.error : c.outline, width: attiva || errore ? 2.2 : 1),
      ),
      child: piena ? Container(width: 12, height: 12, decoration: BoxDecoration(color: c.onSurface, shape: BoxShape.circle)) : null,
    );
  }
}
