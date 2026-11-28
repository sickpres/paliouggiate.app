import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'models.dart';

// solo per le prove: --dart-define=BASE_URL=http://127.0.0.1:3999 (una copia del portale)
const baseUrl = String.fromEnvironment('BASE_URL', defaultValue: 'https://palio.comune.uggiateconronago.co.it');

class ApiException implements Exception {
  final int status; // 0 = nessuna risposta dal server
  final String message;
  ApiException(this.status, this.message);

  @override
  String toString() => message;
}

/// Client delle API pubbliche del portale: solo lettura, nessun accesso (l'Area riservata e' in riservata/riservata.dart).
class Api {
  Api._();
  static final Api instance = Api._();

  static const _timeout = Duration(seconds: 20);

  final _client = http.Client();

  String url(String path) => '$baseUrl/api/$path';

  Future<dynamic> _get(String path) => chiama('GET', path);

  /// Richiesta al portale con risposta JSON. [intestazioni] e [corpo] (inviato come JSON) servono all'Area riservata.
  Future<dynamic> chiama(String metodo, String path, {Map<String, String> intestazioni = const {}, Object? corpo}) async {
    final http.Response r;
    try {
      final richiesta = http.Request(metodo, Uri.parse(url(path)))..headers.addAll({'Accept': 'application/json', ...intestazioni});
      if (corpo != null) {
        richiesta.headers['Content-Type'] = 'application/json';
        richiesta.body = jsonEncode(corpo);
      }
      r = await http.Response.fromStream(await _client.send(richiesta)).timeout(_timeout);
    } on TimeoutException {
      throw ApiException(0, 'Il server non risponde. Riprova tra poco.');
    } on SocketException {
      throw ApiException(0, 'Connessione assente. Controlla la rete e riprova.');
    } on http.ClientException {
      throw ApiException(0, 'Connessione non riuscita. Riprova tra poco.');
    }
    dynamic data;
    try {
      data = r.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(r.bodyBytes));
    } catch (_) {
      data = null;
    }
    if (r.statusCode >= 400) {
      final msg = data is Map && data['errore'] is String ? data['errore'] as String : 'Errore del server (${r.statusCode})';
      throw ApiException(r.statusCode, msg);
    }
    return data;
  }

  Map<String, dynamic> _mappa(dynamic d) => Map<String, dynamic>.from(d as Map);
  List<Map<String, dynamic>> _lista(dynamic d) => [for (final x in (d as List? ?? const [])) _mappa(x)];

  Future<Edizione> edizione() async => Edizione.fromJson(_mappa(await _get('config')));
  Future<List<Rione>> rioni() async => _lista(await _get('rioni')).map(Rione.fromJson).toList();
  Future<List<Voce>> calendario() async => _lista(await _get('calendario')).map(Voce.fromJson).toList();
  Future<ClassificaDettaglio> classifica() async => ClassificaDettaglio.fromJson(_mappa(await _get('classifica/dettaglio')));
  Future<List<AnnoArchivio>> archivio() async => _lista(await _get('archivio')).map(AnnoArchivio.fromJson).toList();
  Future<List<Gioco>> giochi() async => _lista(await _get('giochi')).map(Gioco.fromJson).toList();
  Future<CalendarioPartite> partite(String tipo) async => CalendarioPartite.fromJson(_mappa(await _get('partite/$tipo')));
  /// null se il portale non ha ancora una telecronaca
  Future<Telecronaca?> telecronaca() async {
    final t = Telecronaca.fromJson(_mappa(await _get('telecronaca')));
    return t.testo.isEmpty ? null : t;
  }

  Future<SchedaGioco> gioco(int id) async => SchedaGioco.fromJson(_mappa(await _get('giochi/$id')));

  /// Video «Ricordi» della Home, caricato dal pannello; null se non c'e'.
  Future<VideoRicordi?> ricordi() async {
    final v = _mappa(await _get('ricordi'))['video'];
    return v is Map ? VideoRicordi.fromJson(Map<String, dynamic>.from(v)) : null;
  }

  Future<List<Documento>> documenti() async => _lista(await _get('documenti')).map(Documento.fromJson).toList();

  Future<List<Sponsor>> sponsor() async => _lista(await _get('sponsor')).map(Sponsor.fromJson).toList();

  /// Fila di sponsor estratti a sorte dal portale, ciascuno in proporzione alla somma versata: nell'ordine in cui
  /// vanno mostrati tra le righe di Calendario, Giochi e Pallavolo. Cambia a ogni richiesta.
  Future<List<Sponsor>> vetrinaSponsor() async => _lista(await _get('sponsor/vetrina')).map(Sponsor.fromJson).toList();
  Future<SchedaSponsor> schedaSponsor(int id) async => SchedaSponsor.fromJson(_mappa(await _get('sponsor/$id')));
  String fotoSponsor(Sponsor s, FotoRione f) => '${url('${s.riservato ? 'riservata/' : ''}sponsor/${s.id}/foto/${f.id}')}?v=${f.v}';

  String fotoPromozione(Sponsor s, Promozione p) =>
      '${url('${s.riservato ? 'riservata/' : ''}sponsor/${s.id}/promozioni/${p.id}/foto')}?v=${p.fotoVersione}';

  String logoRione(Rione r) => '${url('rioni/${r.id}/logo')}?v=${r.logoVersione}';
  String fotoGioco(SchedaGioco g) => '${url('giochi/${g.id}/foto')}?v=${g.fotoVersione}';
  String simboloRione(Rione r) => '${url('rioni/${r.id}/simbolo')}?v=${r.simboloVersione}';
  String fotoRione(Rione r, FotoRione f) => '${url('rioni/${r.id}/foto/${f.id}')}?v=${f.v}';
  // gli sponsor letti dall'Area riservata hanno il logo dietro il gettone (Riservata.intestazioniImmagini)
  String logoSponsor(Sponsor s) => url('${s.riservato ? 'riservata/' : ''}sponsor/${s.id}/logo');
  // scarica=true: il portale manda il file come allegato, cosi' il telefono lo salva invece di mostrarlo
  String fileDocumento(Documento d, {bool scarica = false}) => '${url('documenti/${d.id}/file')}${scarica ? '?scarica=1' : ''}';
}
