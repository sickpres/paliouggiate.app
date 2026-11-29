import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../models.dart';
import '../riservata/riservata.dart';
import '../widgets/comuni.dart';

// --dart-define=PROVA_SPONSOR=id apre la pagina di uno sponsor (schermate di prova)
const provaSponsor = int.fromEnvironment('PROVA_SPONSOR');

void apriSponsor(BuildContext context, Sponsor s) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => PaginaSponsor(id: s.id, nome: s.nome, riservato: s.riservato)));

/// La fila degli sponsor da mostrare in una pagina: senza rete o senza sponsor la pagina resta com'e'.
/// A ogni chiamata il portale fa una nuova estrazione, in proporzione alle somme versate: l'ordine cambia sempre.
/// Sul telefono di chi, nell'Area riservata, ha scelto degli sponsor per la dimostrazione (non ancora pubblici),
/// quelli entrano nella stessa estrazione: solo su quel telefono.
Future<List<Sponsor>> vetrinaSponsor() async {
  final conDemo = await Riservata.vetrinaDemo();
  if (conDemo != null) return conDemo;
  // portale non ancora aggiornato: come prima, gli sponsor scelti alternati agli altri, ma in ordine casuale
  final r = await Future.wait([_vetrinaPubblica(), Riservata.sponsorDemo()]);
  final pubblici = r[0], demo = [...r[1]]..shuffle();
  if (demo.isEmpty) return pubblici;
  if (pubblici.isEmpty) return demo;
  return [
    for (var i = 0; i < pubblici.length; i++) ...[demo[i % demo.length], pubblici[i]],
  ];
}

/// Tiene la fila degli sponsor di una pagina e la fa estrarre di nuovo a ogni accesso: quando la pagina torna in
/// vista (cambio di scheda nel menu in basso, ritorno da un'altra pagina). Finche' la nuova fila non arriva, o se non
/// arriva, resta quella di prima. [iniziale] e' la fila caricata insieme ai dati della pagina.
class VetrinaViva extends StatefulWidget {
  final List<Sponsor> iniziale;
  final Widget Function(BuildContext context, List<Sponsor> vetrina) costruisci;
  const VetrinaViva({super.key, required this.iniziale, required this.costruisci});

  @override
  State<VetrinaViva> createState() => _VetrinaVivaState();
}

class _VetrinaVivaState extends State<VetrinaViva> {
  late List<Sponsor> _fila = widget.iniziale;
  bool? _inVista;
  int _giro = 0;

  @override
  void didUpdateWidget(VetrinaViva vecchio) {
    super.didUpdateWidget(vecchio);
    // dati ricaricati (trascina per aggiornare): vale la fila appena arrivata
    if (!identical(vecchio.iniziale, widget.iniziale)) {
      _giro++;
      _fila = widget.iniziale;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // in vista = scheda scelta nell'IndexedStack della Home (Visibility) e pagina non coperta da un'altra (le pagine
    // sotto hanno i ticker spenti)
    final inVista = Visibility.of(context) && TickerMode.valuesOf(context).enabled;
    if (inVista && _inVista == false) _estrai();
    _inVista = inVista;
  }

  Future<void> _estrai() async {
    final giro = ++_giro;
    final nuova = await vetrinaSponsor();
    if (mounted && giro == _giro && nuova.isNotEmpty) setState(() => _fila = nuova);
  }

  @override
  Widget build(BuildContext context) => widget.costruisci(context, _fila);
}

Future<List<Sponsor>> _vetrinaPubblica() async {
  try {
    return await Api.instance.vetrinaSponsor();
  } catch (_) {
    return const [];
  }
}

/// Ogni quante righe di una lista compare il logo di uno sponsor.
const righePerSponsor = 4;

/// Mette un logo della [vetrina] ogni [righePerSponsor] righe di [righe] (contano solo quelle per cui [conta] e' vero:
/// le intestazioni dei giorni no) e uno in fondo se la lista e' corta. I loghi escono nell'ordine estratto dal portale.
List<Widget> conSponsor(List<Widget> righe, List<Sponsor> vetrina, {bool Function(Widget)? conta}) {
  if (vetrina.isEmpty) return righe;
  final out = <Widget>[];
  var contate = 0, usati = 0;
  for (final riga in righe) {
    out.add(riga);
    if (conta != null && !conta(riga)) continue;
    contate++;
    if (contate % righePerSponsor == 0) out.add(FasciaSponsor(vetrina[usati++ % vetrina.length]));
  }
  if (usati == 0 && contate > 0) out.add(FasciaSponsor(vetrina.first));
  return out;
}

/// Logo di uno sponsor tra le righe di una lista: tocco = la sua pagina.
class FasciaSponsor extends StatelessWidget {
  final Sponsor s;
  const FasciaSponsor(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Semantics(
      button: true,
      label: 'Sponsor: ${s.nome}',
      child: Card(
        clipBehavior: Clip.antiAlias,
        // i loghi sono pensati per fondo chiaro anche in tema scuro
        color: Colors.white,
        child: InkWell(
          onTap: () => apriSponsor(context, s),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            child: Row(children: [
              ExcludeSemantics(
                child: Text('SPONSOR',
                    style: t.textTheme.labelSmall?.copyWith(color: Colors.black54, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 56,
                  child: Image.network(
                    Api.instance.logoSponsor(s),
                    headers: Riservata.intestazioniImmagini(s),
                    fit: BoxFit.contain,
                    excludeFromSemantics: true,
                    errorBuilder: (_, __, ___) => Center(
                      child: Text(s.nome,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: t.textTheme.titleSmall?.copyWith(color: Colors.black87, fontWeight: FontWeight.w800)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, color: Colors.black45),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Pagina di uno sponsor: in testa la prima foto del negozio a tutta larghezza (fin sotto la barra di stato), sotto
/// il nome su una riga sola, poi tre schede: Info (presentazione, contatti, orari di apertura), Foto e Promozioni.
class PaginaSponsor extends StatefulWidget {
  final int id;
  final String nome;
  final bool riservato; // dall'Area riservata o scelto per la dimostrazione: anche se non e' ancora pubblico
  const PaginaSponsor({super.key, required this.id, required this.nome, this.riservato = false});

  @override
  State<PaginaSponsor> createState() => _PaginaSponsorState();
}

class _PaginaSponsorState extends State<PaginaSponsor> {
  late Future<SchedaSponsor> _futuro = _carica();

  Future<SchedaSponsor> _carica() => widget.riservato ? Riservata.schedaSponsor(widget.id) : Api.instance.schedaSponsor(widget.id);

  Future<void> _ricarica() async {
    final f = _carica();
    setState(() => _futuro = f);
    try {
      await f;
    } catch (_) {
      // l'errore lo mostra la pagina
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<SchedaSponsor>(
      future: _futuro,
      builder: (context, s) {
        if (s.connectionState == ConnectionState.done && s.hasData) return _Scheda(s.data!, _ricarica);
        return Scaffold(
          appBar: AppBar(title: Text(widget.nome, maxLines: 1, overflow: TextOverflow.ellipsis)),
          body: s.hasError
              ? Messaggio(
                  icona: Icons.cloud_off,
                  titolo: 'Impossibile caricare i dati',
                  testo: s.error is ApiException ? s.error.toString() : 'Dati non leggibili. Riprova più tardi.',
                  azione: FilledButton.tonalIcon(onPressed: _ricarica, icon: const Icon(Icons.refresh), label: const Text('Riprova')),
                )
              : const Center(child: CircularProgressIndicator()),
        );
      },
    );
  }
}

Future<void> _apri(BuildContext context, Uri? uri, String errore) async {
  final avvisi = ScaffoldMessenger.of(context);
  var ok = false;
  try {
    ok = uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    ok = false;
  }
  if (!ok) avvisi.showSnackBar(SnackBar(content: Text(errore)));
}

class _Scheda extends StatelessWidget {
  final SchedaSponsor s;
  final Future<void> Function() ricarica;
  const _Scheda(this.s, this.ricarica);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final sp = s.sponsor;
    Widget scheda(List<Widget> figli) => RefreshIndicator(
          onRefresh: ricarica,
          child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(top: 8, bottom: 32), children: figli),
        );
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        body: Column(children: [
          _Intestazione(s),
          // il nome intero su una riga: se e' lungo il carattere si riduce
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Semantics(header: true, child: Text(sp.nome, maxLines: 1, softWrap: false, style: t.textTheme.headlineSmall)),
              ),
            ),
          ),
          TabBar(
            labelColor: t.colorScheme.secondary,
            unselectedLabelColor: t.colorScheme.onSurfaceVariant,
            indicatorColor: t.colorScheme.secondary,
            dividerColor: t.colorScheme.outlineVariant,
            labelStyle: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            unselectedLabelStyle: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            tabs: const [Tab(text: 'Info'), Tab(text: 'Foto'), Tab(text: 'Promozioni')],
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: TabBarView(children: [scheda(_info(context)), scheda(_foto(context)), scheda(_promozioni(context))]),
            ),
          ),
        ]),
      ),
    );
  }

  // ---------- Info: presentazione, contatti, orari di apertura ----------
  List<Widget> _info(BuildContext context) {
    final t = Theme.of(context);
    final sp = s.sponsor;
    final oggi = oggiApp().weekday - 1;
    final contatti = s.indirizzo.isNotEmpty || s.telefono.isNotEmpty || sp.sito.isNotEmpty;
    final numero = s.telefono.replaceAll(RegExp('[^0-9+]'), '');
    return [
      if (s.descrizione.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Text(s.descrizione, style: t.textTheme.bodyLarge?.copyWith(height: 1.4)),
        ),
      if (s.descrizione.isEmpty && !s.haOrari && !contatti)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
          child: Text('${sp.nome} sostiene il Palio dei rioni. Grazie!',
              textAlign: TextAlign.center, style: t.textTheme.bodyLarge?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        ),
      if (contatti) ...[
        const Sezione('Contatti'),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            if (s.indirizzo.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.place_outlined),
                title: Text(s.indirizzo),
                subtitle: const Text('Apri nelle mappe'),
                onTap: () => _apri(context, Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': '${sp.nome}, ${s.indirizzo}'}),
                    'Impossibile aprire le mappe'),
              ),
            if (s.telefono.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.phone_outlined),
                title: Text(s.telefono),
                subtitle: const Text('Chiama'),
                onTap: numero.isEmpty ? null : () => _apri(context, Uri(scheme: 'tel', path: numero), 'Impossibile avviare la chiamata'),
              ),
            if (sp.sito.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.language),
                title: Text(sp.sito.replaceFirst(RegExp('^https?://(www[.])?'), '').replaceFirst(RegExp('/\$'), '')),
                subtitle: const Text('Apri il sito'),
                onTap: () => _apri(context, Uri.tryParse(sp.sito), 'Impossibile aprire il sito'),
              ),
          ]),
        ),
      ],
      if (s.haOrari) ...[
        const Sezione('Orari di apertura'),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var i = 0; i < s.orari.length && i < giorni.length; i++)
                if (s.orari[i].isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    // il giorno di oggi in grassetto
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(
                        width: 104,
                        child: Text(giorni[i], style: t.textTheme.bodyMedium?.copyWith(fontWeight: i == oggi ? FontWeight.w800 : FontWeight.w500)),
                      ),
                      Expanded(
                        child: Text(s.orari[i],
                            style: t.textTheme.bodyMedium?.copyWith(
                                fontWeight: i == oggi ? FontWeight.w800 : FontWeight.w500, fontFeatures: const [FontFeature.tabularFigures()])),
                      ),
                    ]),
                  ),
              if (s.notaOrari.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 2),
                  child: Text(s.notaOrari, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant, fontStyle: FontStyle.italic)),
                ),
            ]),
          ),
        ),
      ],
    ];
  }

  // ---------- Foto: tutte le foto del negozio, una sotto l'altra ----------
  List<Widget> _foto(BuildContext context) {
    final t = Theme.of(context);
    final fondo = ColoredBox(color: t.colorScheme.surfaceContainerHighest);
    if (s.foto.isEmpty) return const [Messaggio(icona: Icons.photo_library_outlined, titolo: 'Nessuna foto')];
    return [
      for (var i = 0; i < s.foto.length; i++)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Image.network(
                Api.instance.fotoSponsor(s.sponsor, s.foto[i]),
                headers: Riservata.intestazioniImmagini(s.sponsor),
                fit: BoxFit.cover,
                semanticLabel: 'Foto ${i + 1} di ${s.foto.length} di ${s.sponsor.nome}',
                loadingBuilder: (context, figlio, avanzamento) => avanzamento == null ? figlio : fondo,
                errorBuilder: (context, e, st) => fondo,
              ),
            ),
          ),
        ),
    ];
  }

  // ---------- Promozioni in corso ----------
  List<Widget> _promozioni(BuildContext context) {
    final t = Theme.of(context);
    if (s.promozioni.isEmpty) return const [Messaggio(icona: Icons.local_offer_outlined, titolo: 'Nessuna promozione in corso')];
    return [
      // riquadro alto: in testa l'immagine della promozione (se c'e'), sotto titolo, testo e scadenza
      for (final p in s.promozioni)
        Card(
          color: t.colorScheme.secondaryContainer,
          clipBehavior: Clip.antiAlias,
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (p.haFoto)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Image.network(
                  Api.instance.fotoPromozione(s.sponsor, p),
                  headers: Riservata.intestazioniImmagini(s.sponsor),
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  loadingBuilder: (context, figlio, avanzamento) =>
                      avanzamento == null ? figlio : ColoredBox(color: t.colorScheme.surfaceContainerHighest),
                  errorBuilder: (context, e, st) => const SizedBox.shrink(),
                ),
              ),
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: p.haFoto ? 0 : 132),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 22),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.local_offer, size: 28, color: t.colorScheme.onSecondaryContainer),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.titolo, style: t.textTheme.titleLarge?.copyWith(color: t.colorScheme.onSecondaryContainer, height: 1.2)),
                      if (p.testo.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(p.testo, style: t.textTheme.bodyLarge?.copyWith(color: t.colorScheme.onSecondaryContainer, height: 1.35)),
                        ),
                      if (p.al != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text('Fino al ${dataBreve(p.al!)}',
                              style: t.textTheme.labelLarge?.copyWith(color: t.colorScheme.onSecondaryContainer, fontWeight: FontWeight.w800)),
                        ),
                    ]),
                  ),
                ]),
              ),
            ),
          ]),
        ),
    ];
  }
}

/// Testata della pagina: la prima foto del negozio da bordo a bordo, fin sotto la barra di stato, con il tasto per
/// tornare indietro sopra. Senza foto, il logo su fondo bianco.
class _Intestazione extends StatelessWidget {
  final SchedaSponsor s;
  const _Intestazione(this.s);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final sp = s.sponsor;
    final sopra = MediaQuery.paddingOf(context).top;
    final conFoto = s.foto.isNotEmpty;
    final fondo = ColoredBox(color: t.colorScheme.surfaceContainerHighest);
    final logo = Padding(
      padding: EdgeInsets.fromLTRB(24, sopra + 12, 24, 12),
      child: Image.network(
        Api.instance.logoSponsor(sp),
        headers: Riservata.intestazioniImmagini(sp),
        fit: BoxFit.contain,
        semanticLabel: 'Logo di ${sp.nome}',
        errorBuilder: (_, __, ___) => Center(child: Icon(Icons.storefront, size: 56, color: t.colorScheme.primary)),
      ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // sulla foto (scurita in alto) le icone della barra di stato chiare; sul logo, a fondo bianco, scure
      value: conFoto ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(fit: StackFit.expand, children: [
          if (conFoto)
            Image.network(
              Api.instance.fotoSponsor(sp, s.foto.first),
              headers: Riservata.intestazioniImmagini(sp),
              fit: BoxFit.cover,
              semanticLabel: 'Foto di ${sp.nome}',
              loadingBuilder: (context, figlio, avanzamento) => avanzamento == null ? figlio : fondo,
              errorBuilder: (context, e, st) => ColoredBox(color: Colors.white, child: logo),
            )
          else
            ColoredBox(color: Colors.white, child: logo),
          if (conFoto)
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment(0, -0.2), colors: [Color(0x8C000000), Color(0x00000000)]),
              ),
            ),
          Positioned(
            top: sopra + 4,
            left: 8,
            child: Material(
              color: Colors.black45,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: IconButton(
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
