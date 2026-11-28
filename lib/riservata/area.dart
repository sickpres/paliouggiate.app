import 'package:flutter/material.dart';

import '../api.dart';
import '../screens/sponsor.dart';
import '../widgets/comuni.dart';
import '../widgets/icone_tratto.dart';
import '../widgets/testo_ricco.dart';
import 'gara.dart';
import 'pin.dart';
import 'riservata.dart';

// --dart-define=PROVA_AREA_RISERVATA=n (solo schermate di prova): salta il PIN e apre la voce n del menu (da 1 a 4);
// serve comunque un gettone valido salvato sul dispositivo
const provaAreaRiservata = int.fromEnvironment('PROVA_AREA_RISERVATA');

/// Dal tocco sulla versione (pagina «Documenti»): chiede il PIN e, se e' giusto, apre l'Area riservata. Nelle 24 ore
/// dopo un PIN giusto si entra senza chiederlo di nuovo.
bool _apertura = false; // un tocco alla volta, mentre si controlla il PIN ricordato

Future<void> apriAreaRiservata(BuildContext context) async {
  if (_apertura) return;
  _apertura = true;
  final nav = Navigator.of(context);
  try {
    if (!await Riservata.pinRicordato()) {
      if (!context.mounted || !await chiediPin(context)) return;
    }
  } finally {
    _apertura = false;
  }
  await nav.push(MaterialPageRoute(builder: (_) => const PaginaAreaRiservata()));
  Riservata.annunciaDemo(); // usciti: se le spunte degli sponsor sono cambiate, i loghi dell'app si aggiornano
}

/// Area riservata dello staff, con il suo menu in basso: Riunioni, Compiti, Sponsor, Risultati.
class PaginaAreaRiservata extends StatefulWidget {
  final int scheda;
  const PaginaAreaRiservata({super.key, this.scheda = 0});

  @override
  State<PaginaAreaRiservata> createState() => _PaginaAreaRiservataState();
}

class _PaginaAreaRiservataState extends State<PaginaAreaRiservata> {
  late int _scheda = widget.scheda.clamp(0, 3);
  static const _voci = [
    VoceMenu('gioco_giornata', 'Riunioni'),
    VoceMenu('criteri', 'Compiti'),
    VoceMenu('gioco_sponsor', 'Sponsor'),
    VoceMenu('classifica_menu', 'Risultati'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Area riservata')),
      bottomNavigationBar: MenuInBasso(scelta: _scheda, onScegli: (i) => setState(() => _scheda = i), voci: _voci),
      // ogni voce tiene i suoi dati mentre si passa dalle altre
      body: IndexedStack(index: _scheda, children: const [_Riunioni(), _Compiti(), _Sponsor(), _Risultati()]),
    );
  }
}

String _ora(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
String _giornoAnno(DateTime d) => '${giornoLungo(d)} ${d.year}';

Widget _lista(List<Widget> figli) =>
    ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(top: 10, bottom: 24), children: figli);

// ---------- Riunioni ----------
class _Riunioni extends StatelessWidget {
  const _Riunioni();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return DatiRemoti<List<Incontro>>(
      carica: Riservata.incontri,
      costruisci: (context, lista) => _lista([
        if (lista.isEmpty)
          const Messaggio(icona: Icons.groups_outlined, titolo: 'Nessun incontro', testo: 'Gli incontri dello staff si aggiungono dal portale.'),
        for (final r in lista)
          Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PaginaIncontro(r))),
              title: Text(r.quando == null ? 'Incontro' : _giornoAnno(r.quando!), style: t.textTheme.titleMedium),
              subtitle: Text([
                if (r.quando != null) 'ore ${_ora(r.quando!)}',
                if (r.luogo.isNotEmpty) r.luogo,
                r.verbale.trim().isEmpty ? 'verbale da scrivere' : 'verbale scritto',
              ].join(' · ')),
              trailing: const Icon(Icons.chevron_right),
            ),
          ),
      ]),
    );
  }
}

/// Dettaglio di un incontro: quando e dove, ordine del giorno (con le proposte), partecipanti e verbale.
class PaginaIncontro extends StatelessWidget {
  final Incontro r;
  const PaginaIncontro(this.r, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    Widget blocco(Widget figlio) => Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: figlio);
    Widget vuoto(String testo) => blocco(Text(testo, style: t.textTheme.bodyLarge?.copyWith(color: t.colorScheme.onSurfaceVariant)));
    final persone = [...r.partecipanti, if (r.altriPartecipanti.isNotEmpty) r.altriPartecipanti];
    return Scaffold(
      appBar: AppBar(title: const Text('Incontro')),
      body: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        Card(
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.event_outlined),
              title: Text(r.quando == null ? 'Data da definire' : _giornoAnno(r.quando!)),
              subtitle: r.quando == null ? null : Text('ore ${_ora(r.quando!)}'),
            ),
            if (r.luogo.isNotEmpty) ListTile(leading: const Icon(Icons.place_outlined), title: Text(r.luogo)),
          ]),
        ),
        const Sezione('Ordine del giorno'),
        if (r.ordineGiorno.trim().isEmpty && r.proposte.isEmpty) vuoto('Non ancora scritto.'),
        if (r.ordineGiorno.trim().isNotEmpty) blocco(TestoRicco(r.ordineGiorno)),
        if (r.proposte.isNotEmpty) ...[
          blocco(Text('Proposte da discutere', style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
          const SizedBox(height: 6),
          for (final p in r.proposte)
            blocco(Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 22, child: Text('•', style: t.textTheme.bodyLarge)),
                Expanded(child: Text(p.proponente.isEmpty ? p.testo : '${p.testo} (${p.proponente})', style: t.textTheme.bodyLarge)),
              ]),
            )),
        ],
        Sezione('Partecipanti${persone.isEmpty ? '' : ' (${r.partecipanti.length}${r.altriPartecipanti.isEmpty ? '' : ' e altri'})'}'),
        persone.isEmpty ? vuoto('Non indicati.') : blocco(Text(persone.join(', '), style: t.textTheme.bodyLarge?.copyWith(height: 1.4))),
        const Sezione('Verbale'),
        r.verbale.trim().isEmpty ? vuoto('Non ancora scritto.') : blocco(TestoRicco(r.verbale)),
      ]),
    );
  }
}

// ---------- Compiti ----------
class _Compiti extends StatelessWidget {
  const _Compiti();

  @override
  Widget build(BuildContext context) {
    return DatiRemoti<List<Compito>>(
      carica: Riservata.compiti,
      costruisci: (context, lista) {
        final daFare = lista.where((c) => !c.fatto).toList(), fatti = lista.where((c) => c.fatto).toList();
        return _lista([
          if (lista.isEmpty)
            const Messaggio(icona: Icons.checklist, titolo: 'Nessun compito', testo: 'I compiti dello staff si aggiungono dal portale.'),
          if (daFare.isNotEmpty) Sezione('Da fare (${daFare.length})'),
          for (final c in daFare) _SchedaCompito(c),
          if (fatti.isNotEmpty) Sezione('Fatti (${fatti.length})'),
          for (final c in fatti) _SchedaCompito(c),
        ]);
      },
    );
  }
}

class _SchedaCompito extends StatelessWidget {
  final Compito c;
  const _SchedaCompito(this.c);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final oggi = oggiApp();
    final scaduto = !c.fatto && c.termine != null && c.termine!.isBefore(DateTime(oggi.year, oggi.month, oggi.day));
    final grigio = t.colorScheme.onSurfaceVariant;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(c.fatto ? Icons.check_circle : Icons.radio_button_unchecked,
                color: c.fatto ? Colors.green.shade700 : grigio, semanticLabel: c.fatto ? 'Fatto' : 'Da fare'),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.cosa, style: t.textTheme.titleMedium?.copyWith(height: 1.25)),
              const SizedBox(height: 6),
              Row(children: [
                Icon(Icons.person_outline, size: 18, color: grigio),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(c.responsabile.isEmpty ? 'Nessun responsabile' : c.responsabile,
                      style: t.textTheme.bodyMedium?.copyWith(fontWeight: c.responsabile.isEmpty ? FontWeight.w500 : FontWeight.w800)),
                ),
              ]),
              if (c.termine != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(children: [
                    Icon(Icons.event_outlined, size: 18, color: scaduto ? t.colorScheme.error : grigio),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('Entro il ${dataBreve(c.termine!)}${scaduto ? ' · scaduto' : ''}',
                          style: t.textTheme.bodyMedium?.copyWith(color: scaduto ? t.colorScheme.error : null, fontWeight: scaduto ? FontWeight.w800 : null)),
                    ),
                  ]),
                ),
              if (c.note.isNotEmpty)
                Padding(padding: const EdgeInsets.only(top: 8), child: Text(c.note, style: t.textTheme.bodyMedium?.copyWith(color: grigio))),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ---------- Sponsor ----------
class _SponsorDati {
  final List<SponsorStaff> lista;
  final Set<int> demo;
  _SponsorDati(this.lista, this.demo);
}

class _Sponsor extends StatelessWidget {
  const _Sponsor();

  static Future<_SponsorDati> _carica() async {
    final lista = await Riservata.sponsor();
    return _SponsorDati(lista, await Riservata.demo());
  }

  @override
  Widget build(BuildContext context) {
    return DatiRemoti<_SponsorDati>(carica: _carica, costruisci: (context, d) => _ElencoSponsor(d));
  }
}

class _ElencoSponsor extends StatefulWidget {
  final _SponsorDati d;
  const _ElencoSponsor(this.d);

  @override
  State<_ElencoSponsor> createState() => _ElencoSponsorState();
}

class _ElencoSponsorState extends State<_ElencoSponsor> {
  late Set<int> _demo = {...widget.d.demo};
  final _cerca = TextEditingController();
  bool _soloScelti = false;

  @override
  void dispose() {
    _cerca.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_ElencoSponsor vecchio) {
    super.didUpdateWidget(vecchio);
    if (!identical(vecchio.d, widget.d)) _demo = {...widget.d.demo};
  }

  Future<void> _scegli(SponsorStaff s, bool scelto) async {
    setState(() => scelto ? _demo.add(s.sponsor.id) : _demo.remove(s.sponsor.id));
    await Riservata.impostaDemo(s.sponsor.id, scelto);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final tutti = widget.d.lista;
    final q = _cerca.text.trim().toLowerCase();
    // «selezionato» = con la spunta: scelto su questo telefono oppure già pubblico
    final lista = tutti
        .where((s) => (q.isEmpty || s.sponsor.nome.toLowerCase().contains(q)) && (!_soloScelti || s.pubblico || _demo.contains(s.sponsor.id)))
        .toList();
    return _lista([
      if (tutti.isEmpty)
        const Messaggio(icona: Icons.storefront_outlined, titolo: 'Nessuno sponsor', testo: 'Gli sponsor si aggiungono dal portale.')
      else
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _cerca,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Cerca uno sponsor',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: q.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Cancella la ricerca',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(_cerca.clear),
                    ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              isDense: true,
            ),
          ),
        ),
      if (tutti.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilterChip(
              label: const Text('Solo selezionati'),
              selected: _soloScelti,
              onSelected: (v) => setState(() => _soloScelti = v),
            ),
          ),
        ),
      if (tutti.isNotEmpty && lista.isEmpty)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_soloScelti && q.isEmpty ? 'Nessuno sponsor selezionato' : 'Nessuno sponsor trovato', textAlign: TextAlign.center, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        ),
      for (final s in lista)
        Card(
          clipBehavior: Clip.antiAlias,
          child: Row(children: [
            Expanded(
              child: InkWell(
                onTap: () => apriSponsor(context, s.sponsor),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                  child: Row(children: [
                    // logo su fondo bianco, come nel resto dell'app
                    Container(
                      width: 64,
                      height: 44,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                          color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: t.colorScheme.outlineVariant)),
                      child: s.haLogo
                          ? Image.network(Api.instance.logoSponsor(s.sponsor),
                              headers: Riservata.intestazioniImmagini(s.sponsor),
                              fit: BoxFit.contain,
                              excludeFromSemantics: true,
                              errorBuilder: (_, __, ___) => const Icon(Icons.storefront_outlined, color: Colors.black45))
                          : const Icon(Icons.storefront_outlined, color: Colors.black45),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.sponsor.nome, style: t.textTheme.titleMedium?.copyWith(height: 1.2)),
                        const SizedBox(height: 2),
                        Text(s.pubblico ? 'Pubblico' : 'Non pubblico',
                            style: t.textTheme.bodySmall?.copyWith(
                                color: s.pubblico ? t.colorScheme.onSurfaceVariant : t.colorScheme.tertiary, fontWeight: s.pubblico ? null : FontWeight.w800)),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
            // chi e' gia' pubblico si vede comunque su tutti i telefoni
            Tooltip(
              message: s.pubblico ? 'Già visibile a tutti' : 'Mostra su questo telefono',
              child: Checkbox(
                value: s.pubblico || _demo.contains(s.sponsor.id),
                onChanged: s.pubblico ? null : (v) => _scegli(s, v ?? false),
                semanticLabel: s.pubblico ? '${s.sponsor.nome}: già visibile a tutti' : 'Mostra ${s.sponsor.nome} su questo telefono',
              ),
            ),
            const SizedBox(width: 4),
          ]),
        ),
    ]);
  }
}

// ---------- Risultati ----------
class _Risultati extends StatelessWidget {
  const _Risultati();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return DatiRemoti<List<GaraStaff>>(
      carica: Riservata.gare,
      costruisci: (context, lista) => _lista([
        if (lista.isEmpty) const Messaggio(icona: Icons.emoji_events_outlined, titolo: 'Nessuna gara', testo: 'Le gare dell\'edizione compariranno qui.'),
        for (final g in lista)
          Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PaginaGara(id: g.id, nome: g.nome))),
              leading: IconaGioco(g.tipo, lato: 28, colore: t.colorScheme.primary),
              title: Text(g.nome, style: t.textTheme.titleMedium),
              subtitle: Text([
                g.data == null
                    ? 'Data da definire'
                    : g.dataFine != null && !stessoGiorno(g.data!, g.dataFine!)
                        ? 'dal ${intervallo(g.data, g.dataFine)}'
                        : '${giornoLungo(g.data!)}${g.ora.isEmpty ? '' : ' · ${g.ora}'}',
                if (g.pubblicato) 'pubblicata',
              ].join(' · ')),
              trailing: const Icon(Icons.chevron_right),
            ),
          ),
      ]),
    );
  }
}
