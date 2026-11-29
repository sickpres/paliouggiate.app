import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api.dart';
import '../models.dart';

/// «Area riservata» dello staff (server/riservata.js del portale): incontri, compiti, sponsor e risultati.
///
/// Il PIN lo verifica il portale, che risponde con un gettone valido 30 giorni: resta su questo telefono e accompagna
/// ogni richiesta (header X-Area-Riservata). Inserito il PIN, il telefono lo ricorda per 24 ore: in quel tempo l'Area
/// riservata si apre senza chiederlo (se nel frattempo il PIN e' stato cambiato dal portale, lo si richiede). Il
/// gettone salvato serve anche a mostrare, fuori da li', gli sponsor scelti per la dimostrazione.
///
/// Sponsor «demo»: gli id spuntati nell'elenco degli sponsor restano solo su questo telefono (mai sul portale). Quelli
/// non ancora pubblici compaiono tra i loghi di Calendario, Giochi e Pallavolo soltanto qui, per mostrarli in negozio.
class Riservata {
  Riservata._();

  static const _kGettone = 'area_riservata_gettone';
  static const _kDemo = 'area_riservata_demo';
  static const _kEntrato = 'area_riservata_entrato'; // quando e' stato inserito il PIN (millisecondi)
  static const _durataPin = Duration(hours: 24);

  static String _gettone = '';
  static int _entrato = 0;
  static Set<int> _demo = {};
  static Future<void>? _lettura;

  static Future<void> _pronta() => _lettura ??= () async {
        final p = await SharedPreferences.getInstance();
        _gettone = p.getString(_kGettone) ?? '';
        _entrato = p.getInt(_kEntrato) ?? 0;
        _demo = {for (final x in p.getStringList(_kDemo) ?? const <String>[]) int.tryParse(x) ?? 0}..remove(0);
      }();

  static Future<void> _salvaGettone(String g) async {
    _gettone = g;
    final p = await SharedPreferences.getInstance();
    g.isEmpty ? await p.remove(_kGettone) : await p.setString(_kGettone, g);
  }

  static Map<String, String> get _intestazioni => {'X-Area-Riservata': _gettone};

  /// Intestazioni per le immagini (logo, foto) di uno sponsor: il gettone solo per quelli dell'Area riservata.
  static Map<String, String>? intestazioniImmagini(Sponsor s) => s.riservato ? _intestazioni : null;

  /// Verifica il PIN sul portale. Lancia [ApiException] con il messaggio da mostrare (PIN errato, troppi tentativi...).
  static Future<void> entra(String pin) async {
    await _pronta();
    final r = await Api.instance.chiama('POST', 'riservata/accesso', corpo: {'pin': pin});
    await _salvaGettone(r is Map ? '${r['gettone'] ?? ''}' : '');
    _entrato = DateTime.now().millisecondsSinceEpoch;
    await (await SharedPreferences.getInstance()).setInt(_kEntrato, _entrato);
  }

  /// true se il PIN e' stato inserito su questo telefono da meno di 24 ore e il portale riconosce ancora il gettone
  /// (cioe' il PIN non e' cambiato): l'Area riservata si apre senza chiederlo. Senza rete si entra lo stesso: saranno
  /// le pagine a dire che i dati non si possono caricare.
  static Future<bool> pinRicordato() async {
    await _pronta();
    final passati = DateTime.now().millisecondsSinceEpoch - _entrato;
    if (_gettone.isEmpty || passati < 0 || passati >= _durataPin.inMilliseconds) return false;
    try {
      await _chiama('GET', 'stato');
      return true;
    } on ApiException catch (e) {
      return e.status == 0;
    } catch (_) {
      return false;
    }
  }

  static Future<dynamic> _chiama(String metodo, String path, {Object? corpo}) async {
    await _pronta();
    try {
      return await Api.instance.chiama(metodo, 'riservata/$path', intestazioni: _intestazioni, corpo: corpo);
    } on ApiException catch (e) {
      // gettone scaduto o PIN cambiato: non serve piu'
      if (e.status == 401 && _gettone.isNotEmpty) await _salvaGettone('');
      rethrow;
    }
  }

  static List<Map<String, dynamic>> _lista(dynamic d) => [for (final x in (d as List? ?? const [])) Map<String, dynamic>.from(x as Map)];

  static Future<List<Incontro>> incontri() async => _lista(await _chiama('GET', 'riunioni')).map(Incontro.fromJson).toList();
  static Future<List<Compito>> compiti() async => _lista(await _chiama('GET', 'compiti')).map(Compito.fromJson).toList();
  static Future<List<SponsorStaff>> sponsor() async => _lista(await _chiama('GET', 'sponsor')).map(SponsorStaff.fromJson).toList();
  static Future<SchedaSponsor> schedaSponsor(int id) async =>
      SchedaSponsor.fromJson(Map<String, dynamic>.from(await _chiama('GET', 'sponsor/$id') as Map), riservato: true);
  static Future<List<GaraStaff>> gare() async => _lista(await _chiama('GET', 'gare')).map(GaraStaff.fromJson).toList();
  static Future<SchedaGara> gara(int id) async => SchedaGara.fromJson(Map<String, dynamic>.from(await _chiama('GET', 'gare/$id') as Map));

  /// Risultato di un rione (tempo, punti, posto): [valore] come lo scrive chi lo inserisce, oppure [stato]
  /// «assente», «squalificato» o «cancella». Risponde con la scheda aggiornata.
  static Future<SchedaGara> salvaRisultato(int gara, int rione, {String? valore, String? stato}) async => SchedaGara.fromJson(
      Map<String, dynamic>.from(await _chiama('PUT', 'gare/$gara/risultati', corpo: {'rione_id': rione, if (stato != null) 'stato': stato else 'valore': valore}) as Map));

  /// Risultato di una partita; entrambi null = partita ancora da giocare.
  static Future<SchedaGara> salvaPartita(int gara, int partita, int? a, int? b) async => SchedaGara.fromJson(
      Map<String, dynamic>.from(await _chiama('PUT', 'gare/$gara/partite/$partita', corpo: {'punti_a': a, 'punti_b': b}) as Map));

  // ---------- sponsor per la dimostrazione: solo su questo telefono ----------
  /// Cambia quando si esce dall'Area riservata dopo aver toccato le spunte: la Home ricarica le pagine con i loghi.
  static final demoCambiata = ValueNotifier<int>(0);
  static bool _demoDaAnnunciare = false;

  static void annunciaDemo() {
    if (!_demoDaAnnunciare) return;
    _demoDaAnnunciare = false;
    demoCambiata.value++;
  }

  static Future<Set<int>> demo() async {
    await _pronta();
    return {..._demo};
  }

  static Future<void> impostaDemo(int id, bool scelto) async {
    await _pronta();
    _demoDaAnnunciare = true;
    scelto ? _demo.add(id) : _demo.remove(id);
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_kDemo, [for (final x in _demo) '$x']);
  }

  /// La fila dei loghi per questo telefono: sponsor pubblici e sponsor scelti qui per la dimostrazione, estratti insieme
  /// dal portale in proporzione alle somme versate (una nuova estrazione a ogni richiesta). null = niente scelta,
  /// niente gettone, niente rete o portale non aggiornato: si usa la fila di tutti.
  static Future<List<Sponsor>?> vetrinaDemo() async {
    try {
      await _pronta();
      if (_demo.isEmpty || _gettone.isEmpty) return null;
      final ids = _demo.toList()..sort();
      final fila = _lista(await _chiama('GET', 'sponsor/vetrina/${ids.take(200).join('-')}')).map((j) => Sponsor.fromJson(j, riservato: true)).toList();
      return fila.isEmpty ? null : fila;
    } catch (_) {
      return null;
    }
  }

  /// Gli sponsor scelti su questo telefono e non ancora pubblici, da aggiungere ai loghi dell'app. Niente scelta,
  /// niente gettone valido o niente rete: nessuno (e l'app resta quella di tutti).
  static Future<List<Sponsor>> sponsorDemo() async {
    try {
      await _pronta();
      if (_demo.isEmpty || _gettone.isEmpty) return const [];
      return [
        for (final s in await sponsor())
          if (_demo.contains(s.sponsor.id) && !s.pubblico) s.sponsor,
      ];
    } catch (_) {
      return const [];
    }
  }
}

String _s(dynamic v) => v == null ? '' : v.toString();
int _i(dynamic v) => v is int ? v : int.tryParse(_s(v)) ?? 0;
int? _n(dynamic v) => v == null ? null : (v is int ? v : int.tryParse(_s(v)));

/// Incontro dello staff con tutto il suo contenuto.
class Incontro {
  final int id;
  final DateTime? quando; // ora locale del telefono
  final String luogo;
  final String ordineGiorno; // testo formattato del pannello
  final String verbale;
  final List<String> partecipanti;
  final String altriPartecipanti;
  final List<({String testo, String proponente})> proposte; // proposte messe all'ordine del giorno
  Incontro({required this.id, this.quando, this.luogo = '', this.ordineGiorno = '', this.verbale = '', this.partecipanti = const [], this.altriPartecipanti = '', this.proposte = const []});

  factory Incontro.fromJson(Map<String, dynamic> j) => Incontro(
        id: _i(j['id']),
        quando: DateTime.tryParse(_s(j['quando']))?.toLocal(),
        luogo: _s(j['luogo']),
        ordineGiorno: _s(j['ordine_giorno']),
        verbale: _s(j['verbale']),
        partecipanti: [for (final x in (j['partecipanti'] as List? ?? const [])) _s(x)],
        altriPartecipanti: _s(j['altri_partecipanti']).trim(),
        proposte: [
          for (final x in (j['proposte'] as List? ?? const []))
            if (x is Map) (testo: _s(x['testo']), proponente: _s(x['proponente'])),
        ],
      );
}

/// Compito dello staff (nel portale: «Compiti»).
class Compito {
  final int id;
  final String cosa;
  final String note;
  final String responsabile; // vuoto = nessuno
  final DateTime? incarico;
  final DateTime? termine;
  final bool fatto;
  Compito({required this.id, required this.cosa, this.note = '', this.responsabile = '', this.incarico, this.termine, this.fatto = false});

  factory Compito.fromJson(Map<String, dynamic> j) => Compito(
        id: _i(j['id']),
        cosa: _s(j['cosa']),
        note: _s(j['note']).trim(),
        responsabile: _s(j['responsabile']),
        incarico: DateTime.tryParse(_s(j['incarico'])),
        termine: DateTime.tryParse(_s(j['termine'])),
        fatto: j['fatto'] == true,
      );
}

/// Sponsor nell'elenco dello staff: anche quelli non ancora pubblici.
class SponsorStaff {
  final Sponsor sponsor;
  final String citta;
  final bool pubblico; // gia' visibile a tutti nell'app
  final bool haLogo;
  SponsorStaff(this.sponsor, {this.citta = '', this.pubblico = false, this.haLogo = false});

  factory SponsorStaff.fromJson(Map<String, dynamic> j) =>
      SponsorStaff(Sponsor.fromJson(j, riservato: true), citta: _s(j['citta']), pubblico: j['pubblico'] == true, haLogo: j['ha_logo'] == true);
}

/// Gara nell'elenco «Risultati».
class GaraStaff {
  final int id;
  final String nome;
  final String tipo;
  final bool pubblicato;
  final DateTime? data; // primo appuntamento
  final DateTime? dataFine;
  final String ora;
  GaraStaff({required this.id, required this.nome, required this.tipo, this.pubblicato = false, this.data, this.dataFine, this.ora = ''});

  factory GaraStaff.fromJson(Map<String, dynamic> j) => GaraStaff(
        id: _i(j['id']),
        nome: _s(j['nome']),
        tipo: _s(j['tipo']),
        pubblicato: j['pubblicato'] == true,
        data: DateTime.tryParse(_s(j['data'])),
        dataFine: DateTime.tryParse(_s(j['data_fine'])),
        ora: _s(j['ora']),
      );
}

class RioneGara {
  final int id;
  final String nome;
  final String colore;
  RioneGara(this.id, this.nome, this.colore);
}

/// Risultato di un rione in una gara a tempo, a punti o a ordine d'arrivo.
class RisultatoGara {
  final int rioneId;
  final String stato; // mancante | valido | assente | squalificato
  final String testo; // il valore come si scrive: «1:23.45», «12», «3»
  RisultatoGara(this.rioneId, this.stato, this.testo);
}

class PartitaGara {
  final int id;
  final int rioneA;
  final int rioneB;
  final int? puntiA;
  final int? puntiB;
  final DateTime? data;
  final String ora;
  final int? campo;
  PartitaGara({required this.id, required this.rioneA, required this.rioneB, this.puntiA, this.puntiB, this.data, this.ora = '', this.campo});

  bool get giocata => puntiA != null && puntiB != null;
}

class RigaClassificaGara {
  final String nome;
  final String colore;
  final int posizione;
  final int punti;
  final String dettaglio;
  RigaClassificaGara(this.nome, this.colore, this.posizione, this.punti, this.dettaglio);
}

/// Scheda di una gara per inserire i risultati (GET /api/riservata/gare/:id).
class SchedaGara {
  final int id;
  final String nome;
  final String tipo;
  final String misura; // tempo | punti | ordine | sfide
  final String etichetta; // per le sfide: cosa si conta (set vinti, gol...)
  final bool pareggi;
  final int maxRisultato;
  final bool pubblicato;
  final bool completo;
  final int mancanti;
  final bool modificabile; // false = edizione chiusa
  final String luogo;
  final List<({DateTime? data, String ora, String luogo})> appuntamenti;
  final List<RioneGara> rioni;
  final List<RisultatoGara> risultati;
  final List<PartitaGara> partite;
  final List<RigaClassificaGara> classifica;
  SchedaGara({
    required this.id,
    required this.nome,
    required this.tipo,
    required this.misura,
    this.etichetta = '',
    this.pareggi = false,
    this.maxRisultato = 99999,
    this.pubblicato = false,
    this.completo = false,
    this.mancanti = 0,
    this.modificabile = true,
    this.luogo = '',
    this.appuntamenti = const [],
    this.rioni = const [],
    this.risultati = const [],
    this.partite = const [],
    this.classifica = const [],
  });

  bool get sfide => misura == 'sfide';
  RioneGara? rione(int id) {
    for (final r in rioni) {
      if (r.id == id) return r;
    }
    return null;
  }

  static List<Map<String, dynamic>> _righe(dynamic d) => [
        for (final x in (d as List? ?? const []))
          if (x is Map) Map<String, dynamic>.from(x),
      ];

  factory SchedaGara.fromJson(Map<String, dynamic> j) => SchedaGara(
        id: _i(j['id']),
        nome: _s(j['nome']),
        tipo: _s(j['tipo']),
        misura: _s(j['misura']),
        etichetta: _s(j['etichetta']),
        pareggi: j['pareggi'] == true,
        maxRisultato: _n(j['max_risultato']) ?? 99999,
        pubblicato: j['pubblicato'] == true,
        completo: j['completo'] == true,
        mancanti: _i(j['mancanti']),
        modificabile: j['modificabile'] != false,
        luogo: _s(j['luogo']),
        appuntamenti: [for (final x in _righe(j['appuntamenti'])) (data: DateTime.tryParse(_s(x['data'])), ora: _s(x['ora']), luogo: _s(x['luogo']))],
        rioni: [for (final x in _righe(j['rioni'])) RioneGara(_i(x['id']), _s(x['nome']), _s(x['colore']))],
        risultati: [for (final x in _righe(j['risultati'])) RisultatoGara(_i(x['rione_id']), _s(x['stato']), _s(x['testo']))],
        partite: [
          for (final x in _righe(j['partite']))
            PartitaGara(
                id: _i(x['id']),
                rioneA: _i(x['rione_a']),
                rioneB: _i(x['rione_b']),
                puntiA: _n(x['punti_a']),
                puntiB: _n(x['punti_b']),
                data: DateTime.tryParse(_s(x['data'])),
                ora: _s(x['ora']),
                campo: _n(x['campo'])),
        ],
        classifica: [for (final x in _righe(j['classifica'])) RigaClassificaGara(_s(x['nome']), _s(x['colore']), _i(x['posizione']), _i(x['punti']), _s(x['dettaglio']))],
      );
}
