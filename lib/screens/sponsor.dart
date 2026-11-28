import 'package:flutter/material.dart';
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
/// Sul telefono di chi, nell'Area riservata, ha scelto degli sponsor per la dimostrazione (non ancora pubblici),
/// quelli entrano nella fila alternati agli altri, a partire dal primo posto: solo su quel telefono.
Future<List<Sponsor>> vetrinaSponsor() async {
  final r = await Future.wait([_vetrinaPubblica(), Riservata.sponsorDemo()]);
  final pubblici = r[0], demo = r[1];
  if (demo.isEmpty) return pubblici;
  if (pubblici.isEmpty) return demo;
  return [
    for (var i = 0; i < pubblici.length; i++) ...[demo[i % demo.length], pubblici[i]],
  ];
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

/// Pagina di uno sponsor: foto del negozio, presentazione, promozioni in corso, orari di apertura e recapiti.
class PaginaSponsor extends StatelessWidget {
  final int id;
  final String nome;
  final bool riservato; // dall'Area riservata o scelto per la dimostrazione: anche se non e' ancora pubblico
  const PaginaSponsor({super.key, required this.id, required this.nome, this.riservato = false});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(nome, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: DatiRemoti<SchedaSponsor>(
        carica: () => riservato ? Riservata.schedaSponsor(id) : Api.instance.schedaSponsor(id),
        costruisci: (context, s) => _Contenuto(s),
      ),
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

class _Contenuto extends StatelessWidget {
  final SchedaSponsor s;
  const _Contenuto(this.s);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final sp = s.sponsor;
    final oggi = oggiApp().weekday - 1;
    final vuota = s.foto.isEmpty && s.descrizione.isEmpty && s.promozioni.isEmpty && !s.haOrari && s.indirizzo.isEmpty && s.telefono.isEmpty;
    final numero = s.telefono.replaceAll(RegExp(r'[^0-9+]'), '');

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        if (s.foto.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: _Foto(s)),
        // logo su fondo bianco, come nelle liste
        Card(
          color: Colors.white,
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              height: 96,
              child: Image.network(
                Api.instance.logoSponsor(sp),
                headers: Riservata.intestazioniImmagini(sp),
                fit: BoxFit.contain,
                semanticLabel: 'Logo di ${sp.nome}',
                errorBuilder: (_, __, ___) => Center(child: Icon(Icons.storefront, size: 48, color: t.colorScheme.primary)),
              ),
            ),
          ),
        ),
        if (s.descrizione.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(s.descrizione, style: t.textTheme.bodyLarge?.copyWith(height: 1.4)),
          ),
        if (vuota)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text('${sp.nome} sostiene il Palio dei rioni. Grazie!',
                textAlign: TextAlign.center, style: t.textTheme.bodyLarge?.copyWith(color: t.colorScheme.onSurfaceVariant)),
          ),

        if (s.promozioni.isNotEmpty) ...[
          const Sezione('Promozioni'),
          for (final p in s.promozioni)
            Card(
              color: t.colorScheme.secondaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.local_offer, color: t.colorScheme.onSecondaryContainer),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.titolo, style: t.textTheme.titleMedium?.copyWith(color: t.colorScheme.onSecondaryContainer, fontWeight: FontWeight.w800)),
                      if (p.testo.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(p.testo, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSecondaryContainer)),
                        ),
                      if (p.al != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text('Fino al ${dataBreve(p.al!)}',
                              style: t.textTheme.labelMedium?.copyWith(color: t.colorScheme.onSecondaryContainer, fontWeight: FontWeight.w700)),
                        ),
                    ]),
                  ),
                ]),
              ),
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

        if (s.indirizzo.isNotEmpty || s.telefono.isNotEmpty || sp.sito.isNotEmpty) ...[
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
                  title: Text(sp.sito.replaceFirst(RegExp(r'^https?://(www\.)?'), '').replaceFirst(RegExp(r'/$'), '')),
                  subtitle: const Text('Apri il sito'),
                  onTap: () => _apri(context, Uri.tryParse(sp.sito), 'Impossibile aprire il sito'),
                ),
            ]),
          ),
        ],
      ],
    );
  }
}

/// Foto del negozio: scorrono a carosello, con i pallini sotto se sono piu' d'una.
class _Foto extends StatefulWidget {
  final SchedaSponsor s;
  const _Foto(this.s);

  @override
  State<_Foto> createState() => _FotoState();
}

class _FotoState extends State<_Foto> {
  final _pagine = PageController();
  int _vista = 0;

  @override
  void dispose() {
    _pagine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = widget.s;
    final fondo = ColoredBox(color: t.colorScheme.surfaceContainerHighest);
    return Column(children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: PageView.builder(
            controller: _pagine,
            itemCount: s.foto.length,
            onPageChanged: (i) => setState(() => _vista = i),
            itemBuilder: (context, i) => Image.network(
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
      if (s.foto.length > 1)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < s.foto.length; i++)
              GestureDetector(
                onTap: () => _pagine.animateToPage(i, duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
                child: Semantics(
                  label: 'Foto ${i + 1}',
                  selected: i == _vista,
                  button: true,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                    width: i == _vista ? 10 : 8,
                    height: i == _vista ? 10 : 8,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: i == _vista ? t.colorScheme.secondary : t.colorScheme.outlineVariant),
                  ),
                ),
              ),
          ]),
        ),
    ]);
  }
}
