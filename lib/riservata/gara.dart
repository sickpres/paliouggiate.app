import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../widgets/comuni.dart';
import 'riservata.dart';

/// Dettaglio di una gara nell'Area riservata: i risultati rione per rione (tempo, punti, posto d'arrivo) oppure le
/// partite (giochi a sfide), da inserire con un tocco; sotto, la classifica che ne esce. Le regole sono quelle del
/// portale, che controlla ogni valore e risponde con la scheda aggiornata.
class PaginaGara extends StatefulWidget {
  final int id;
  final String nome;
  const PaginaGara({super.key, required this.id, required this.nome});

  @override
  State<PaginaGara> createState() => _PaginaGaraState();
}

class _PaginaGaraState extends State<PaginaGara> {
  late Future<SchedaGara> _futuro = Riservata.gara(widget.id);
  SchedaGara? _gara; // l'ultima scheda arrivata (anche dopo un salvataggio)

  Future<void> _ricarica() async {
    final f = Riservata.gara(widget.id);
    setState(() {
      _futuro = f;
      _gara = null;
    });
    try {
      await f;
    } catch (_) {
      // l'errore lo mostra la pagina
    }
  }

  /// Esegue un salvataggio: la scheda nuova prende il posto della vecchia. Risponde con l'errore da mostrare, o null.
  Future<String?> _salva(Future<SchedaGara> Function() invia, String fatto) async {
    final avvisi = ScaffoldMessenger.of(context);
    try {
      final g = await invia();
      if (!mounted) return null;
      setState(() => _gara = g);
      avvisi
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(fatto), duration: const Duration(seconds: 2)));
      return null;
    } catch (e) {
      return e is ApiException ? e.message : 'Salvataggio non riuscito. Riprova.';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_gara?.nome ?? widget.nome, overflow: TextOverflow.ellipsis)),
      body: FutureBuilder<SchedaGara>(
        future: _futuro,
        builder: (context, s) {
          if (s.hasError) {
            return Messaggio(
              icona: Icons.cloud_off,
              titolo: 'Impossibile caricare la gara',
              testo: s.error is ApiException ? s.error.toString() : null,
              azione: FilledButton.tonalIcon(onPressed: _ricarica, icon: const Icon(Icons.refresh), label: const Text('Riprova')),
            );
          }
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final g = _gara ?? s.data!;
          return RefreshIndicator(
            onRefresh: _ricarica,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(top: 8, bottom: 32),
              children: [
                _Stato(g),
                Sezione(g.sfide ? 'Partite' : 'Risultati'),
                if (g.sfide) ..._partite(context, g) else for (final r in g.rioni) _rigaRisultato(context, g, r),
                const Sezione('Classifica'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(children: [for (final r in g.classifica) _RigaClassifica(r)]),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ---------- tempo, punti, ordine d'arrivo ----------
  Widget _rigaRisultato(BuildContext context, SchedaGara g, RioneGara r) {
    final t = Theme.of(context);
    final x = g.risultati.firstWhere((e) => e.rioneId == r.id, orElse: () => RisultatoGara(r.id, 'mancante', ''));
    final (testo, colore) = switch (x.stato) {
      'valido' => (g.misura == 'ordine' ? '${x.testo}° posto' : g.misura == 'punti' ? '${x.testo} punti' : x.testo, t.colorScheme.onSurface),
      'assente' => ('assente', t.colorScheme.tertiary),
      'squalificato' => ('squalificato', t.colorScheme.tertiary),
      _ => ('da inserire', t.colorScheme.onSurfaceVariant),
    };
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
        enabled: g.modificabile,
        onTap: () => showDialog<void>(context: context, builder: (_) => _DialogoRisultato(g, r, x, _salva)),
        leading: SegnoRione(colore: r.colore, lato: 26),
        title: Text(r.nome, style: t.textTheme.titleMedium),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(testo,
              style: t.textTheme.titleMedium?.copyWith(
                  color: colore, fontWeight: x.stato == 'valido' ? FontWeight.w800 : FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()])),
          if (g.modificabile) Icon(Icons.edit_outlined, size: 20, color: t.colorScheme.onSurfaceVariant) else const SizedBox(width: 8),
        ].expand((w) => [const SizedBox(width: 8), w]).toList()),
      ),
    );
  }

  // ---------- sfide ----------
  List<Widget> _partite(BuildContext context, SchedaGara g) {
    final t = Theme.of(context);
    final out = <Widget>[];
    DateTime? giorno;
    var prima = true;
    for (final m in g.partite) {
      // intestazione a ogni cambio di giorno (le partite arrivano in ordine di data; quelle senza data in fondo)
      if (prima || m.data != giorno) {
        out.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
          child: Text(m.data == null ? 'Senza data' : giornoLungo(m.data!),
              style: t.textTheme.labelLarge?.copyWith(color: t.colorScheme.onSurfaceVariant, fontWeight: FontWeight.w800)),
        ));
        giorno = m.data;
        prima = false;
      }
      final a = g.rione(m.rioneA), b = g.rione(m.rioneB);
      if (a == null || b == null) continue;
      Widget squadra(RioneGara r, bool vince, TextAlign verso) => Expanded(
            child: Text(r.nome,
                textAlign: verso, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.textTheme.titleSmall?.copyWith(fontWeight: vince ? FontWeight.w900 : FontWeight.w600)),
          );
      out.add(Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: g.modificabile ? () => showDialog<void>(context: context, builder: (_) => _DialogoPartita(g, m, a, b, _salva)) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Column(children: [
              if (m.ora.isNotEmpty || m.campo != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text([if (m.ora.isNotEmpty) 'ore ${m.ora}', if (m.campo != null) 'campo ${m.campo}'].join(' · '),
                      style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                ),
              Row(children: [
                SegnoRione(colore: a.colore, lato: 18),
                const SizedBox(width: 8),
                squadra(a, m.giocata && m.puntiA! > m.puntiB!, TextAlign.start),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(m.giocata ? '${m.puntiA} – ${m.puntiB}' : '– : –',
                      style: t.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: m.giocata ? null : t.colorScheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                ),
                squadra(b, m.giocata && m.puntiB! > m.puntiA!, TextAlign.end),
                const SizedBox(width: 8),
                SegnoRione(colore: b.colore, lato: 18),
              ]),
            ]),
          ),
        ),
      ));
    }
    if (g.partite.isEmpty) {
      out.add(Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Text('Nessuna partita.', style: t.textTheme.bodyLarge?.copyWith(color: t.colorScheme.onSurfaceVariant)),
      ));
    }
    return out;
  }
}

typedef _Salva = Future<String?> Function(Future<SchedaGara> Function() invia, String fatto);

/// In testa alla pagina: date e luogo, e a che punto sono i risultati.
class _Stato extends StatelessWidget {
  final SchedaGara g;
  const _Stato(this.g);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final quando = [
      for (final a in g.appuntamenti)
        if (a.data != null) '${giornoLungo(a.data!)}${a.ora.isEmpty ? '' : ' · ${a.ora}'}',
    ];
    final (icona, testo, colore) = !g.modificabile
        ? (Icons.lock_outline, 'Edizione chiusa: i risultati si possono solo consultare.', t.colorScheme.onSurfaceVariant)
        : g.completo
            ? (
                Icons.check_circle_outline,
                g.pubblicato ? 'Risultati completi e pubblicati.' : 'Risultati completi. La pubblicazione si fa dal portale.',
                Colors.green.shade700
              )
            : (
                Icons.pending_outlined,
                g.mancanti > 0 ? (g.mancanti == 1 ? 'Manca 1 risultato.' : 'Mancano ${g.mancanti} risultati.') : 'Nessun risultato inserito.',
                t.colorScheme.secondary
              );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (quando.isNotEmpty || g.luogo.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text([...quando.take(3), if (quando.length > 3) '…', if (g.luogo.isNotEmpty) g.luogo].join('\n'), style: t.textTheme.bodyMedium),
            ),
          Row(children: [
            Icon(icona, color: colore),
            const SizedBox(width: 10),
            Expanded(child: Text(testo, style: t.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700))),
          ]),
        ]),
      ),
    );
  }
}

class _RigaClassifica extends StatelessWidget {
  final RigaClassificaGara r;
  const _RigaClassifica(this.r);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: Row(children: [
        SizedBox(width: 30, child: Text('${r.posizione}°', style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900))),
        SegnoRione(colore: r.colore, lato: 16),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.nome, style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            if (r.dettaglio.isNotEmpty) Text(r.dettaglio, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
          ]),
        ),
        Text('${r.punti}', style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900, fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
    );
  }
}

/// Risultato di un rione: il valore, oppure assente / squalificato, oppure via il risultato.
class _DialogoRisultato extends StatefulWidget {
  final SchedaGara g;
  final RioneGara r;
  final RisultatoGara attuale;
  final _Salva salva;
  const _DialogoRisultato(this.g, this.r, this.attuale, this.salva);

  @override
  State<_DialogoRisultato> createState() => _DialogoRisultatoState();
}

class _DialogoRisultatoState extends State<_DialogoRisultato> {
  late final _valore = TextEditingController(text: widget.attuale.testo);
  bool _attesa = false;
  String? _errore;

  @override
  void dispose() {
    _valore.dispose();
    super.dispose();
  }

  Future<void> _invia({String? stato}) async {
    final g = widget.g, r = widget.r;
    final v = _valore.text.trim();
    if (stato == null && v.isEmpty) {
      setState(() => _errore = 'Scrivi il risultato');
      return;
    }
    setState(() {
      _attesa = true;
      _errore = null;
    });
    final errore = await widget.salva(
        () => Riservata.salvaRisultato(g.id, r.id, valore: v, stato: stato),
        stato == 'cancella' ? 'Risultato di ${r.nome} tolto.' : 'Risultato di ${r.nome} salvato.');
    if (!mounted) return;
    if (errore == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _attesa = false;
        _errore = errore;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    final tempo = g.misura == 'tempo';
    final (etichetta, aiuto) = switch (g.misura) {
      'tempo' => ('Tempo', 'minuti:secondi.centesimi, es. 1:23.45'),
      'ordine' => ('Posto d\'arrivo', 'da 1 a ${g.rioni.length}'),
      _ => ('Punti', null),
    };
    return AlertDialog(
      title: Text(widget.r.nome),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: _valore,
          autofocus: true,
          enabled: !_attesa,
          // il tempo ha i due punti e il punto: tastiera con i segni; punti e posto solo cifre (i punti anche negativi)
          keyboardType: tempo ? TextInputType.datetime : const TextInputType.numberWithOptions(signed: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(tempo ? r'[0-9:.,]' : g.misura == 'punti' ? r'[0-9-]' : r'[0-9]'))],
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _invia(),
          style: Theme.of(context).textTheme.headlineSmall,
          decoration: InputDecoration(labelText: etichetta, helperText: aiuto, errorText: _errore, errorMaxLines: 3, border: const OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 4, children: [
          OutlinedButton(onPressed: _attesa ? null : () => _invia(stato: 'assente'), child: const Text('Assente')),
          OutlinedButton(onPressed: _attesa ? null : () => _invia(stato: 'squalificato'), child: const Text('Squalificato')),
          if (widget.attuale.stato != 'mancante')
            TextButton(onPressed: _attesa ? null : () => _invia(stato: 'cancella'), child: const Text('Togli il risultato')),
        ]),
      ]),
      actions: [
        TextButton(onPressed: _attesa ? null : () => Navigator.of(context).pop(), child: const Text('Annulla')),
        FilledButton(onPressed: _attesa ? null : () => _invia(), child: const Text('Salva')),
      ],
    );
  }
}

/// Risultato di una partita: i due punteggi (set, gol, punti: dipende dal gioco).
class _DialogoPartita extends StatefulWidget {
  final SchedaGara g;
  final PartitaGara m;
  final RioneGara a;
  final RioneGara b;
  final _Salva salva;
  const _DialogoPartita(this.g, this.m, this.a, this.b, this.salva);

  @override
  State<_DialogoPartita> createState() => _DialogoPartitaState();
}

class _DialogoPartitaState extends State<_DialogoPartita> {
  late final _a = TextEditingController(text: widget.m.puntiA?.toString() ?? '');
  late final _b = TextEditingController(text: widget.m.puntiB?.toString() ?? '');
  final _fuocoB = FocusNode();
  bool _attesa = false;
  String? _errore;

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    _fuocoB.dispose();
    super.dispose();
  }

  Future<void> _invia({bool togli = false}) async {
    final a = int.tryParse(_a.text.trim()), b = int.tryParse(_b.text.trim());
    if (!togli && (a == null || b == null)) {
      setState(() => _errore = 'Inserisci entrambi i risultati');
      return;
    }
    setState(() {
      _attesa = true;
      _errore = null;
    });
    final errore = await widget.salva(
        () => Riservata.salvaPartita(widget.g.id, widget.m.id, togli ? null : a, togli ? null : b), togli ? 'Risultato tolto.' : 'Risultato salvato.');
    if (!mounted) return;
    if (errore == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _attesa = false;
        _errore = errore;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    Widget campo(RioneGara r, TextEditingController c, {FocusNode? fuoco, bool ultimo = false}) => Expanded(
          child: Column(children: [
            Text(r.nome, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            TextField(
              controller: c,
              focusNode: fuoco,
              autofocus: !ultimo,
              enabled: !_attesa,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
              textAlign: TextAlign.center,
              textInputAction: ultimo ? TextInputAction.done : TextInputAction.next,
              onSubmitted: (_) => ultimo ? _invia() : _fuocoB.requestFocus(),
              style: t.textTheme.headlineSmall,
              decoration: InputDecoration(border: const OutlineInputBorder(), semanticCounterText: '', hintText: '–', label: null, helperText: null, counterText: '', hintStyle: TextStyle(color: t.colorScheme.outline)),
            ),
          ]),
        );
    return AlertDialog(
      title: Text(widget.g.etichetta.isEmpty ? 'Risultato' : 'Risultato (${widget.g.etichetta})'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          campo(widget.a, _a),
          Padding(padding: const EdgeInsets.fromLTRB(10, 0, 10, 14), child: Text('–', style: t.textTheme.headlineSmall)),
          campo(widget.b, _b, fuoco: _fuocoB, ultimo: true),
        ]),
        if (_errore != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
                liveRegion: true,
                child: Text(_errore!, textAlign: TextAlign.center, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.error, fontWeight: FontWeight.w700))),
          ),
        if (widget.m.giocata)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextButton(onPressed: _attesa ? null : () => _invia(togli: true), child: const Text('Togli il risultato')),
          ),
      ]),
      actions: [
        TextButton(onPressed: _attesa ? null : () => Navigator.of(context).pop(), child: const Text('Annulla')),
        FilledButton(onPressed: _attesa ? null : () => _invia(), child: const Text('Salva')),
      ],
    );
  }
}
