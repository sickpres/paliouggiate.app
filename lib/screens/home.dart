import 'package:flutter/material.dart';

import '../tema.dart';
import '../widgets/icone_tratto.dart';
import 'calendario.dart';
import 'classifica.dart';
import 'documenti.dart';
import 'giochi.dart';
import 'oggi.dart';
import 'pallavolo.dart';
import 'rioni.dart';
import '../riservata/area.dart';
import '../riservata/riservata.dart';
import 'sponsor.dart';

// solo per le schermate di prova nel simulatore: --dart-define=PROVA_PALLAVOLO=true
const _provaPallavolo = bool.fromEnvironment('PROVA_PALLAVOLO');
// --dart-define=PROVA_DOCUMENTI=true apre «Documenti»
const _provaDocumenti = bool.fromEnvironment('PROVA_DOCUMENTI');
// --dart-define=PROVA_RIONI=true apre la pagina «Rioni»
const _provaRioni = bool.fromEnvironment('PROVA_RIONI');

const _schedaPallavolo = 4;

// scheda scelta nel menu in basso: la cambiano anche le altre pagine (es. «Calendario delle partite» del gioco)
// --dart-define=PROVA_SCHEDA=n apre direttamente la scheda n (schermate di prova)
final schedaHome = ValueNotifier<int>(_provaPallavolo ? _schedaPallavolo : const int.fromEnvironment('PROVA_SCHEDA'));

/// Porta alla scheda Pallavolo, chiudendo le pagine aperte sopra il menu.
void apriPallavolo(BuildContext context) {
  Navigator.of(context).popUntil((r) => r.isFirst);
  schedaHome.value = _schedaPallavolo;
}

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  static const _pagine = [PaginaOggi(), PaginaCalendario(), PaginaClassifica(), PaginaGiochi(), PaginaPallavolo()];

  @override
  void initState() {
    super.initState();
    if (_provaRioni) {
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PaginaRioni())));
    }
    if (provaSponsor > 0) {
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PaginaSponsor(id: provaSponsor, nome: 'Sponsor'))));
    }
    if (provaAreaRiservata > 0) {
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PaginaAreaRiservata(scheda: provaAreaRiservata - 1))));
    }
    if (_provaDocumenti) {
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PaginaDocumenti())));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: schedaHome,
      builder: (context, scheda, _) => Scaffold(
        // quando nell'Area riservata cambia la scelta degli sponsor da mostrare su questo telefono, le pagine con i
        // loghi (Calendario, Giochi, Pallavolo) si ricaricano
        body: ValueListenableBuilder<int>(
          valueListenable: Riservata.demoCambiata,
          builder: (context, v, _) => IndexedStack(index: scheda, children: [
            for (var i = 0; i < _pagine.length; i++)
              if (i == 1 || i >= 3) KeyedSubtree(key: ValueKey('$i-$v'), child: _pagine[i]) else _pagine[i],
          ]),
        ),
        // sulla Home il menu prende il blu notte della foto, sulle altre schede resta bianco
        bottomNavigationBar: Theme(
          data: scheda == 0 ? temaHome : Theme.of(context),
          child: MenuInBasso(
            scelta: scheda,
            onScegli: (i) => schedaHome.value = i,
            voci: const [
              VoceMenu('home', 'Home'),
              VoceMenu('calendario_menu', 'Calendario'),
              VoceMenu('classifica_menu', 'Classifica'),
              VoceMenu('giochi_menu', 'Giochi'),
              VoceMenu('gioco_pallavolo', 'Pallavolo'),
            ],
          ),
        ),
      ),
    );
  }
}
