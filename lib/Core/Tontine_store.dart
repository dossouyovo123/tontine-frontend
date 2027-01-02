import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:io';
// ============================================================
// CONSTANTES MÉTIER
// ============================================================

const int kMontantHebdo       = 10000; // fallback uniquement
const int kSeuilAbandonnement = 50000;
const int kSeuilEligibilite   = 12;
const int kTotalSemaines      = 52;
const int kSanctionRetard     = 300;
const int kSanctionAbsence    = 500;
const int kSanctionLivret     = 2000;

// ── Catégories tontine ────────────────────────────────────────
const Map<String, String> kCategorieLibelles = {
  'petits':  'Petits montants',
  'moyens':  'Moyens montants',
  'grands':  'Grands montants',
  'premium': 'Premium',
};

const Map<String, Color> kCategorieColors = {
  'petits':  Color(0xFF1F7A4D),
  'moyens':  Color(0xFF12305A),
  'grands':  Color(0xFFB7791F),
  'premium': Color(0xFF6A1B9A),
};

// ============================================================
// MODÈLE TONTINE
// ============================================================

class TontineModel {
  final int    id;
  final String nom;
  final String categorie;
  final int    montant;
  final String? description;
  final bool   isActive;

  const TontineModel({
    required this.id,
    required this.nom,
    required this.categorie,
    required this.montant,
    this.description,
    this.isActive = true,
  });

  factory TontineModel.fromJson(Map<String, dynamic> j) => TontineModel(
    id:          j['id'] as int,
    nom:         j['nom'] as String,
    categorie:   j['categorie'] as String,
    montant:     j['montant'] as int,
    description: j['description'] as String?,
    isActive:    j['is_active'] == true || j['is_active'] == 1,
  );

  String get categorieLibelle => kCategorieLibelles[categorie] ?? categorie;
  Color  get categorieColor   => kCategorieColors[categorie]   ?? Colors.blue;

  /// Libellé montant avec badge si 10500 pour éviter confusion avec 10000
  bool get necessiteBadge => montant == 10500;
}

// ============================================================
// SERVICE API
// ============================================================

class ApiService {
  // En local : flutter run --dart-define=API_URL=http://127.0.0.1:8000/api/v1
  static const String baseUrl =
      String.fromEnvironment('API_URL', defaultValue: 'https://tontineapp.com/api/v1');
  static final ApiService _i = ApiService._();
  ApiService._();
  factory ApiService() => _i;

  String? _token;

  // Rôle de l'admin connecté, renvoyé par /login.
  String role = 'secondaire';
  // L'accueil écoute ce nom : il change aussi quand l'admin modifie son profil.
  final ValueNotifier<String> nomAdminListenable = ValueNotifier('');
  String get nomAdmin => nomAdminListenable.value;
  set nomAdmin(String v) => nomAdminListenable.value = v;
  bool get estPrincipal => role == 'principal';

  Future<String?> getToken() async {
    if (_token != null) return _token;
    final p = await SharedPreferences.getInstance();
    return _token = p.getString('api_token');
  }

  /// Appelé quand le serveur refuse le jeton (1 h sans activité) : l'app revient à la connexion.
  VoidCallback? onSessionExpiree;

  /// Au lancement : reprend la session enregistrée si le serveur l'accepte encore.
  /// Renvoie '/main', '/changer-mot-de-passe' ou '/login'.
  Future<String> reprendreSession() async {
    if (await getToken() == null) return '/login';
    final p = await SharedPreferences.getInstance();
    try {
      final me = await req('GET', '/me', sansExpiration: true).timeout(const Duration(seconds: 8)) as Map;
      role = (me['role'] as String?) ?? 'secondaire';
      nomAdmin = (me['nom'] as String?) ?? '';
      await p.setString('admin_role', role);
      await p.setString('admin_nom', nomAdmin);
      return me['must_change_password'] == true ? '/changer-mot-de-passe' : '/main';
    } on ApiException catch (e) {
      if (e.isUnauthorized) await clearToken();
      return e.isUnauthorized ? '/login' : '/main';
    } catch (_) {
      // Hors ligne : on garde la session, le serveur tranchera au prochain appel.
      role = p.getString('admin_role') ?? 'secondaire';
      nomAdmin = p.getString('admin_nom') ?? '';
      return '/main';
    }
  }

  Future<void> saveToken(String t) async {
    _token = t;
    (await SharedPreferences.getInstance()).setString('api_token', t);
  }

  Future<void> clearToken() async {
    _token = null;
    (await SharedPreferences.getInstance()).remove('api_token');
  }

  Future<Map<String, String>> _h({bool auth = true}) async {
    final h = {'Content-Type': 'application/json', 'Accept': 'application/json'};
    if (auth) {
      final t = await getToken();
      if (t != null) h['Authorization'] = 'Bearer $t';
    }
    return h;
  }

  Future<dynamic> req(String method, String path,
      {Map<String, dynamic>? body, bool auth = true, bool sansExpiration = false}) async {
    final uri     = Uri.parse('$baseUrl$path');
    final headers = await _h(auth: auth);
    late http.Response r;

    switch (method) {
      case 'GET':    r = await http.get(uri,    headers: headers); break;
      case 'POST':   r = await http.post(uri,   headers: headers, body: body != null ? jsonEncode(body) : null); break;
      case 'PUT':    r = await http.put(uri,    headers: headers, body: body != null ? jsonEncode(body) : null); break;
      case 'DELETE': r = await http.delete(uri, headers: headers); break;
      default:       throw Exception('Méthode HTTP non supportée : $method');
    }

    final data = jsonDecode(utf8.decode(r.bodyBytes));
    if (r.statusCode >= 200 && r.statusCode < 300) return data;
    if (r.statusCode == 401 && auth && !sansExpiration && headers.containsKey('Authorization')) {
      await clearToken();
      onSessionExpiree?.call();
    }
    throw ApiException(r.statusCode, data['message'] ?? 'Erreur', data['errors'],
        data is Map<String, dynamic> ? data : null);
  }
// ── Bénéfices ─────────────────────────────────────────────────
  Future<Map<String, dynamic>> getBenefices({int? annee}) async =>
      (await req('GET',
          annee != null ? '/benefices?annee=$annee' : '/benefices'))
      as Map<String, dynamic>;

  Future<Map<String, dynamic>> calculerBenefices({int? annee}) async =>
      (await req('POST', '/benefices/calculer',
          body: annee != null ? {'annee': annee} : {}))
      as Map<String, dynamic>;

  Future<void> supprimerBenefice(int id) async =>
      req('DELETE', '/benefices/$id');

// ── Dépenses ──────────────────────────────────────────────────
  Future<Map<String, dynamic>> getDepenses() async =>
      (await req('GET', '/depenses')) as Map<String, dynamic>;

  /// Crée une dépense — multipart pour l'image
  Future<Map<String, dynamic>> creerDepense({
    required String motif,
    required int    montant,
    required String dateDepense,
    String?  notes,
    File?    imageFile,
  }) async {
    final token = await getToken();
    final uri   = Uri.parse('$baseUrl/depenses');
    final mReq  = http.MultipartRequest('POST', uri);

    mReq.headers['Accept']        = 'application/json';
    mReq.headers['Authorization'] = 'Bearer $token';
    mReq.fields['motif']          = motif;
    mReq.fields['montant']        = montant.toString();
    mReq.fields['date_depense']   = dateDepense;
    if (notes != null) mReq.fields['notes'] = notes;

    if (imageFile != null) {
      mReq.files.add(await http.MultipartFile.fromPath('image', imageFile.path));
    }

    final streamed = await mReq.send();
    final res      = await http.Response.fromStream(streamed);
    final data     = jsonDecode(utf8.decode(res.bodyBytes));

    if (res.statusCode >= 200 && res.statusCode < 300) {
      return data as Map<String, dynamic>;
    }
    throw ApiException(res.statusCode, data['message'] ?? 'Erreur', data['errors']);
  }

  /// Modifie une dépense — multipart pour l'image
  Future<Map<String, dynamic>> modifierDepense({
    required int    id,
    required String motif,
    required int    montant,
    String? notes,
    File?   imageFile,
    bool    supprimerImage = false,
  }) async {
    final token = await getToken();
    final uri   = Uri.parse('$baseUrl/depenses/$id/update');
    final mReq  = http.MultipartRequest('POST', uri);

    mReq.headers['Accept']        = 'application/json';
    mReq.headers['Authorization'] = 'Bearer $token';
    mReq.fields['motif']          = motif;
    mReq.fields['montant']        = montant.toString();
    if (notes != null) mReq.fields['notes'] = notes;
    if (supprimerImage) mReq.fields['supprimer_image'] = '1';

    if (imageFile != null) {
      mReq.files.add(await http.MultipartFile.fromPath('image', imageFile.path));
    }

    final streamed = await mReq.send();
    final res      = await http.Response.fromStream(streamed);
    final data     = jsonDecode(utf8.decode(res.bodyBytes));

    if (res.statusCode >= 200 && res.statusCode < 300) {
      return data as Map<String, dynamic>;
    }
    throw ApiException(res.statusCode, data['message'] ?? 'Erreur', data['errors']);
  }

  Future<void> supprimerDepense(int id) async =>
      req('DELETE', '/depenses/$id');
  // ── Auth ──────────────────────────────────────────────────
  Future<Map<String, dynamic>> login(String email, String password) async {
    final r = await req('POST', '/login',
        body: {'email': email, 'password': password}, auth: false);
    await saveToken(r['token']);
    role = (r['admin']?['role'] as String?) ?? 'secondaire';
    nomAdmin = (r['admin']?['nom'] as String?) ?? '';
    final p = await SharedPreferences.getInstance();
    await p.setString('admin_role', role);
    await p.setString('admin_nom', nomAdmin);
    return r as Map<String, dynamic>;
  }

  // ── Administrateurs (principal) ──────────────────────────
  Future<List<dynamic>> getAdmins() async => (await req('GET', '/admins')) as List<dynamic>;

  Future<void> creerAdmin(Map<String, dynamic> data) async => req('POST', '/admins', body: data);

  Future<void> desactiverAdmin(int id) async => req('POST', '/admins/$id/desactiver');

  Future<void> reactiverAdmin(int id) async => req('POST', '/admins/$id/reactiver');

  // ── Journal d'audit (principal) ──────────────────────────
  Future<Map<String, dynamic>> getAudit({int page = 1, int? adminId, String? type, String? du, String? au}) async {
    final q = <String, String>{
      'page': '$page',
      if (adminId != null) 'admin_id': '$adminId',
      if (type != null) 'type': type,
      if (du != null) 'du': du,
      if (au != null) 'au': au,
    };
    return (await req('GET', '/audit?${Uri(queryParameters: q).query}')) as Map<String, dynamic>;
  }

  // ── Caisse du jour (date au format AAAA-MM-JJ) ───────────
  Future<Map<String, dynamic>> getPointSamedi(int annee, int semaine) async =>
      (await req('GET', '/cotisations/point/$semaine?annee=$annee')) as Map<String, dynamic>;

  Future<Map<String, dynamic>> getCaisse(String date) async =>
      (await req('GET', '/caisse?date=$date')) as Map<String, dynamic>;

  Future<void> changerMotDePasse(String password, String confirmation) async =>
      req('PUT', '/me', body: {'password': password, 'password_confirmation': confirmation});

  Future<void> logout() async {
    try { await req('POST', '/logout', sansExpiration: true); } catch (_) {}
    role = 'secondaire';
    nomAdmin = '';
    await clearToken();
    final p = await SharedPreferences.getInstance();
    await p.remove('admin_role');
    await p.remove('admin_nom');
  }

  // ── Reset password ────────────────────────────────────────
  Future<Map<String, dynamic>> forgotPassword(String email) async =>
      (await req('POST', '/forgot-password', body: {'email': email}, auth: false))
      as Map<String, dynamic>;

  Future<Map<String, dynamic>> verifyOtp(String email, String otp) async =>
      (await req('POST', '/verify-otp', body: {'email': email, 'otp': otp}, auth: false))
      as Map<String, dynamic>;

  Future<Map<String, dynamic>> resetPassword({
    required String email,
    required String resetToken,
    required String password,
    required String passwordConfirmation,
  }) async =>
      (await req('POST', '/reset-password', body: {
        'email': email, 'reset_token': resetToken,
        'password': password, 'password_confirmation': passwordConfirmation,
      }, auth: false)) as Map<String, dynamic>;

  // ── Dashboard ─────────────────────────────────────────────
  Future<Map<String, dynamic>> getDashboard()          async => (await req('GET', '/dashboard'))           as Map<String, dynamic>;
  Future<Map<String, dynamic>> getStatsCotisations()   async => (await req('GET', '/stats/cotisations'))   as Map<String, dynamic>;
  Future<Map<String, dynamic>> getStatsSanctions()     async => (await req('GET', '/stats/sanctions'))     as Map<String, dynamic>;
  Future<Map<String, dynamic>> getStatsMembres()       async => (await req('GET', '/stats/membres'))       as Map<String, dynamic>;

  // ── Tontines ← NOUVEAU ────────────────────────────────────
  Future<Map<String, dynamic>> getTontines() async =>
      (await req('GET', '/tontines')) as Map<String, dynamic>;

  // ── Membres ───────────────────────────────────────────────
  /// Les listes du back sont paginées : on enchaîne les pages pour ne rien perdre.
  static Future<Map<String, dynamic>> lireToutesLesPages(
      Future<Map<String, dynamic>> Function(int page) lirePage) async {
    final data = <dynamic>[];
    var page = 1;
    while (true) {
      final r = await lirePage(page);
      data.addAll((r['data'] as List?) ?? const []);
      final derniere = (r['last_page'] as num?)?.toInt() ?? 1;
      if (page >= derniere) break;
      page++;
    }
    return {'data': data, 'total': data.length};
  }

  Future<Map<String, dynamic>> _toutesLesPages(String chemin) {
    final sep = chemin.contains('?') ? '&' : '?';
    return lireToutesLesPages((page) async =>
        (await req('GET', '$chemin${sep}per_page=200&page=$page')) as Map<String, dynamic>);
  }

  /// Sans [annee] : les membres de l'année en cours ; avec : le registre de cette année.
  Future<Map<String, dynamic>> getMembres({String? filter, String? search, int? annee}) {
    var p = '/membres';
    final q = [
      if (annee != null) 'annee=$annee',
      if (filter != null) 'filter=$filter',
      if (search != null) 'search=${Uri.encodeComponent(search)}',
    ];
    if (q.isNotEmpty) p += '?${q.join('&')}';
    return _toutesLesPages(p);
  }

  Future<Map<String, dynamic>> getMembre(int id) async =>
      (await req('GET', '/membres/$id')) as Map<String, dynamic>;

  Future<Map<String, dynamic>> creerMembre(Map<String, dynamic> data) async =>
      (await req('POST', '/membres', body: data)) as Map<String, dynamic>;

  Future<Map<String, dynamic>> reinscrireMembre(int id, Map<String, dynamic> data) async =>
      (await req('POST', '/membres/$id/reinscrire', body: data)) as Map<String, dynamic>;

  Future<Map<String, dynamic>> modifierMembre(int id, Map<String, dynamic> data) async =>
      (await req('PUT', '/membres/$id', body: data)) as Map<String, dynamic>;

  Future<void> supprimerMembre(int id) async => req('DELETE', '/membres/$id');

  Future<Map<String, dynamic>> abandonnerMembre(int id) async =>
      (await req('POST', '/membres/$id/abandonner')) as Map<String, dynamic>;

  Future<Map<String, dynamic>> reactiver(int id) async =>
      (await req('POST', '/membres/$id/reactiver')) as Map<String, dynamic>;

  Future<Map<String, dynamic>> getHistoriqueMembre(int id) async =>
      (await req('GET', '/membres/$id/historique')) as Map<String, dynamic>;

  Future<List<int>> exportPdfMembre(int id) async {
    final t = await getToken();
    final r = await http.get(Uri.parse('$baseUrl/membres/$id/pdf'),
        headers: {'Authorization': 'Bearer $t'});
    if (r.statusCode == 200) return r.bodyBytes;
    throw ApiException(r.statusCode, 'Erreur PDF');
  }

  // ── Cotisations ───────────────────────────────────────────
  // L'année vient du téléphone, comme la semaine : le serveur ne doit pas deviner l'autre.
  Future<Map<String, dynamic>> getCotisationsSemaine([int? semaine]) async =>
      (await req('GET', '${semaine != null ? '/cotisations/semaine/$semaine' : '/cotisations/semaine'}'
          '?annee=${DateTime.now().year}')) as Map<String, dynamic>;

  /// Sans [montant], le serveur encaisse le reste dû de la semaine.
  Future<Map<String, dynamic>> encaisser({required int membreId, required int numSemaine, int? annee, int? montant}) async =>
      (await req('POST', '/cotisations/encaisser', body: {
        'membre_id': membreId, 'num_semaine': numSemaine,
        'annee': annee ?? DateTime.now().year,
        if (montant != null) 'montant': montant,
      })) as Map<String, dynamic>;

  /// Annule le dernier versement de la semaine ; renvoie le nouvel état (impaye, partiel ou paye).
  Future<Map<String, dynamic>> annulerCotisation(int id, {String? motif}) async =>
      (await req('PUT', '/cotisations/$id/annuler', body: motif != null ? {'motif': motif} : null))
          as Map<String, dynamic>;

  Future<Map<String, dynamic>> getCotisationsMembre(int membreId) async =>
      (await req('GET', '/membres/$membreId/cotisations')) as Map<String, dynamic>;

  // ── Sanctions ─────────────────────────────────────────────
  Future<Map<String, dynamic>> getSanctions({String? statut, int? membreId}) async {
    final q = [
      if (statut   != null) 'statut=$statut',
      if (membreId != null) 'membre_id=$membreId',
    ];
    return _toutesLesPages(q.isEmpty ? '/sanctions' : '/sanctions?${q.join('&')}');
  }

  Future<Map<String, dynamic>> creerSanction({required int membreId, required String motif, String? notes, String? dateSanction}) async =>
      (await req('POST', '/sanctions', body: {
        'membre_id': membreId, 'motif': motif,
        if (notes        != null) 'notes':         notes,
        if (dateSanction != null) 'date_sanction': dateSanction,
      })) as Map<String, dynamic>;

  Future<Map<String, dynamic>> marquerSanctionPayee(int id) async =>
      (await req('POST', '/sanctions/$id/marquer-paye')) as Map<String, dynamic>;

  Future<void> supprimerSanction(int id) async => req('DELETE', '/sanctions/$id');

  // ── Distributions ─────────────────────────────────────────
  Future<Map<String, dynamic>> getDistributions({int? membreId, int? annee}) {
    final params = <String>[
      if (membreId != null) 'membre_id=$membreId',
      if (annee != null) 'annee=$annee',
    ];
    final chemin = params.isEmpty ? '/distributions' : '/distributions?${params.join('&')}';
    return _toutesLesPages(chemin);
  }

  Future<Map<String, dynamic>> creerDistribution({
    required int membreId,
    required int montant,
    required String date,
    required String signature,
    required String membreNpi,
    required String temoinNom,
    required String temoinNpi,
    required String temoinSignature,
    String? temoin2Nom,
    String? temoin2Npi,
    String? temoin2Signature,
    required String cipMembre,
    required String cipTemoin,
    String? cipTemoin2,
    String? note,
  }) async =>
      (await req('POST', '/distributions', body: {
        'membre_id': membreId, 'montant': montant, 'date_distribution': date,
        'signature': signature, 'membre_npi': membreNpi,
        'temoin_nom': temoinNom, 'temoin_npi': temoinNpi, 'temoin_signature': temoinSignature,
        // Deuxième témoin facultatif : rien n'est envoyé s'il est absent.
        if (temoin2Npi != null) ...{
          'temoin2_nom': temoin2Nom, 'temoin2_npi': temoin2Npi, 'temoin2_signature': temoin2Signature,
          'cip_temoin2': cipTemoin2,
        },
        'cip_membre': cipMembre, 'cip_temoin': cipTemoin,
        if (note != null) 'note': note,
      })) as Map<String, dynamic>;

  /// Cotisé face aux distributions reçues, pour chaque membre actif, avec les totaux.
  Future<Map<String, dynamic>> getSoldes({int? annee}) async =>
      (await req('GET', annee != null ? '/distributions/soldes?annee=$annee' : '/distributions/soldes'))
          as Map<String, dynamic>;

  Future<Map<String, dynamic>> getDistribution(int id) async =>
      (await req('GET', '/distributions/$id')) as Map<String, dynamic>;

  Future<void> supprimerDistribution(int id) async => req('DELETE', '/distributions/$id');

  // ── Compléments ───────────────────────────────────────────
  Future<Map<String, dynamic>> getComplements({String? statut}) async =>
      (await req('GET', statut != null ? '/complements?statut=$statut' : '/complements'))
      as Map<String, dynamic>;

  Future<Map<String, dynamic>> creerComplement({required int membreId, required int montantMoto, String? description}) async =>
      (await req('POST', '/complements', body: {
        'membre_id': membreId, 'montant_moto_estime': montantMoto,
        if (description != null) 'description_moto': description,
      })) as Map<String, dynamic>;

  Future<Map<String, dynamic>> approuverComplement(int id, {String? notes}) async =>
      (await req('POST', '/complements/$id/approuver', body: notes != null ? {'notes_admin': notes} : null))
      as Map<String, dynamic>;

  Future<Map<String, dynamic>> refuserComplement(int id, {String? notes}) async =>
      (await req('POST', '/complements/$id/refuser', body: notes != null ? {'notes_admin': notes} : null))
      as Map<String, dynamic>;

  Future<Map<String, dynamic>> attribuerMoto(int id) async =>
      (await req('POST', '/complements/$id/attribuer')) as Map<String, dynamic>;
}

// ============================================================
// EXCEPTION API
// ============================================================

class ApiException implements Exception {
  final int     statusCode;
  final String  message;
  final dynamic errors;
  /// Réponse complète, pour les champs en plus des erreurs (ex. membre_existant).
  final Map<String, dynamic>? body;

  ApiException(this.statusCode, this.message, [this.errors, this.body]);

  @override String toString() => message;
  bool get isUnauthorized => statusCode == 401;
  bool get isValidation   => statusCode == 422;

  String? get firstError {
    if (errors == null) return null;
    if (errors is Map && (errors as Map).isNotEmpty) {
      final v = (errors as Map).values.first;
      return v is List ? v.first as String : v.toString();
    }
    return null;
  }
}

// ============================================================
// MODÈLE MEMBRE — MODIFIÉ : tontine intégrée
// ============================================================

class Membre {
  final int    id;
  final int    numRegistre;
  String  nom;
  String  telephone;
  String  adresse;
  String  profession;
  bool    isActive;
  bool    aAbandonne;
  final String dateInscription;

  int  semainesCotisees;
  int  totalCotiseCfa;
  bool estEligibleMoto;
  bool perdArgentSiAbandon;

  // ← NOUVEAU
  final int?          tontineId;
  final TontineModel? tontine;
  final int           montantCotisation; // montant propre au membre (semaine complète)
  /// Montant d'un jour pour un journalier (null sinon) ; la semaine vaut 6 jours.
  final int?          montantJournalier;
  /// 'hebdo' ou 'mensuel' : un salarié paie son mois, au plus tard le 1er samedi du mois suivant.
  final String        frequence;
  /// Année du registre où le membre est inscrit ; chaque année a son registre (numéros repartant de 1).
  final int?          anneeRegistre;
  final bool          peutReinscrire;

  Membre({
    required this.id,
    required this.numRegistre,
    required this.nom,
    required this.telephone,
    this.adresse = '',
    required this.profession,
    this.isActive         = true,
    this.aAbandonne       = false,
    required this.dateInscription,
    this.semainesCotisees    = 0,
    this.totalCotiseCfa      = 0,
    this.estEligibleMoto     = false,
    this.perdArgentSiAbandon = true,
    this.tontineId           = null,    // ← NOUVEAU
    this.tontine             = null,    // ← NOUVEAU
    this.montantCotisation   = kMontantHebdo, // ← NOUVEAU
    this.montantJournalier,
    this.frequence           = 'hebdo',
    this.anneeRegistre,
    this.peutReinscrire      = false,
  });

  bool get estMensuel => frequence == 'mensuel';
  bool get estJournalier => frequence == 'journalier';

  factory Membre.fromJson(Map<String, dynamic> j) {
    TontineModel? tontine;
    if (j['tontine'] != null) {
      tontine = TontineModel.fromJson(j['tontine'] as Map<String, dynamic>);
    }

    return Membre(
      id:              j['id'] as int,
      numRegistre:     j['num_registre'] as int,
      nom:             j['nom'] as String,
      telephone:       j['telephone']  as String? ?? '',
      adresse:         j['adresse']    as String? ?? '',
      profession:      j['profession'] as String? ?? '',
      isActive:        j['is_active']  == true || j['is_active']  == 1,
      aAbandonne:      j['a_abandonne'] == true || j['a_abandonne'] == 1,
      dateInscription: j['date_inscription'] as String? ?? '',
      semainesCotisees:    j['semaines_cotisees']    as int? ?? 0,
      totalCotiseCfa:      j['total_cotise_cfa']     as int? ?? 0,
      estEligibleMoto:     j['est_eligible_moto']    == true,
      perdArgentSiAbandon: j['perd_argent_si_abandon'] == true ||
          (j['total_cotise_cfa'] as int? ?? 0) < kSeuilAbandonnement,
      tontineId:           j['tontine_id'] as int?,
      tontine:             tontine,
      montantCotisation:   j['montant_cotisation'] as int? ??
          tontine?.montant         ??
          kMontantHebdo,
      montantJournalier:   j['montant_journalier'] as int?,
      frequence:           j['frequence'] as String? ?? 'hebdo',
      anneeRegistre:       j['annee_registre'] as int?,
      peutReinscrire:      j['peut_reinscrire'] == true,
    );
  }

  String get statutLabel =>
      aAbandonne ? 'ABANDONNÉ' : (isActive ? 'ACTIF' : 'INACTIF');

  Color get statutColor =>
      aAbandonne ? Colors.red.shade700 : (isActive ? Colors.green : Colors.grey);

  double get progressionAnnuelle =>
      (semainesCotisees / kTotalSemaines).clamp(0.0, 1.0);

  /// Nom court de la tontine pour l'affichage dans les listes
  String get tontineLabel => tontine?.nom ?? 'Tontine non définie';

  /// Couleur de la catégorie
  Color get tontineColor => tontine?.categorieColor ?? Colors.grey;
}

// ============================================================
// STORE GLOBAL — MODIFIÉ
// ============================================================

class TontineStore extends ChangeNotifier {
  static final TontineStore _i = TontineStore._();
  TontineStore._();
  factory TontineStore() => _i;

  Map<int, Map<int, String>> cotisationsParMembre = {};
  Map<int, Map<int, int>>    _cotisationIds       = {};

  List<Membre>       membres   = [];
  List<TontineModel> tontines  = []; // ← NOUVEAU
  bool               isLoading = false;
  String?            errorMsg;

  Map<int, Set<int>> cotisationsSemaines = {};

  /// membreId -> semaine -> « Koffi · 10:32 » : qui a encaissé, pour l'afficher aux autres admins.
  Map<int, Map<int, String>> encaissements = {};

  String? encaissePar(int membreId, int semaine) => encaissements[membreId]?[semaine];

  /// membreId -> semaine -> montant déjà versé quand la semaine est partielle.
  Map<int, Map<int, int>> versesPartiels = {};

  int montantPartiel(int membreId, int semaine) => versesPartiels[membreId]?[semaine] ?? 0;

  /// membreId -> ce qui reste à payer sur le mois en cours, pour les salariés (donné par le serveur).
  Map<int, int> restesDuMois = {};

  /// Reste de la semaine complète (6 jours pour un journalier).
  int resteSemaine(Membre m, int semaine) => m.montantCotisation - montantPartiel(m.id, semaine);

  /// Montant proposé par défaut à l'encaissement : le mois (salarié), un jour (journalier), sinon la semaine.
  int resteAPayer(Membre m, int semaine) {
    final mois = restesDuMois[m.id];
    if (m.estMensuel && mois != null && mois > 0) return mois;
    final reste = resteSemaine(m, semaine);
    if (m.estJournalier && m.montantJournalier != null && m.montantJournalier! < reste) {
      return m.montantJournalier!;
    }
    return reste;
  }

  bool estPartiel(int membreId, int semaine) => statutSemaine(membreId, semaine) == 'partiel';

  /// Applique la réponse du serveur après un versement ou une annulation : statut et totaux du membre.
  /// Applique la réponse d'un encaissement ou d'une annulation. Un versement libre peut toucher
  /// plusieurs semaines : la réponse les liste dans 'repartition'.
  void appliquerVersement(int membreId, int semaine, Map<String, dynamic> res) {
    final morceaux = (res['repartition'] as List?)?.cast<Map<String, dynamic>>() ??
        [{...res, 'num_semaine': semaine}];
    for (final p in morceaux) {
      final s = p['num_semaine'] as int? ?? semaine;
      final statut = p['statut'] as String? ?? 'paye';
      final id = p['id'] as int?;
      if (id != null) saveCotisationId(membreId, s, id);
      cotisationsParMembre.putIfAbsent(membreId, () => {})[s] = statut;
      if (statut == 'partiel') {
        versesPartiels.putIfAbsent(membreId, () => {})[s] = p['montant'] as int? ?? 0;
        final reste = p['reste'] as int?;
        if (reste != null && retardsDe(membreId).containsKey(s)) retards[membreId]![s] = reste;
      } else {
        versesPartiels[membreId]?.remove(s);
      }
      if (statut == 'paye') {
        retards[membreId]?.remove(s);
        cotisationsSemaines.putIfAbsent(membreId, () => {}).add(s);
      } else {
        cotisationsSemaines[membreId]?.remove(s);
        encaissements[membreId]?.remove(s);
      }
    }
    _recalculerAvance(membreId, semaine);
    final infos = res['membre'] as Map<String, dynamic>?;
    if (infos != null) {
      for (final m in membres.where((e) => e.id == membreId)) {
        m.semainesCotisees = infos['semaines_cotisees'] as int? ?? m.semainesCotisees;
        m.totalCotiseCfa   = infos['total_cotise_cfa'] as int? ?? m.totalCotiseCfa;
      }
    }
    notifyListeners();
  }

  /// Dernière semaine payée d'avance d'affilée après la semaine affichée (null si aucune).
  Map<int, int> avances = {};
  int? avanceJusquA(int membreId) => avances[membreId];

  /// membreId -> semaine en retard -> reste dû. Le serveur les paie après la semaine choisie, de la plus récente à la plus ancienne.
  Map<int, Map<int, int>> retards = {};
  Map<int, int> retardsDe(int membreId) => retards[membreId] ?? const {};

  void _recalculerAvance(int membreId, int semaine) {
    var s = semaine;
    while (cotisationsParMembre[membreId]?[s + 1] == 'paye') {
      s++;
    }
    if (s > semaine) {
      avances[membreId] = s;
    } else {
      avances.remove(membreId);
    }
  }

  void reset() {
    membres               = [];
    tontines              = []; // ← NOUVEAU
    cotisationsParMembre  = {};
    _cotisationIds        = {};
    cotisationsSemaines   = {};
    encaissements         = {};
    versesPartiels        = {};
    avances               = {};
    retards                = {};
    restesDuMois          = {};
    isLoading             = false;
    errorMsg              = null;
    notifyListeners();
  }

  // ── Dates (inchangées) ────────────────────────────────────
  DateTime get premierSamediJanvier {
    final a    = DateTime.now().year;
    final jan1 = DateTime(a, 1, 1);
    final j    = (DateTime.saturday - jan1.weekday + 7) % 7;
    return jan1.add(Duration(days: j));
  }

  DateTime dateDuSamedi(int semaine) =>
      premierSamediJanvier.add(Duration(days: (semaine - 1) * 7));

  /// Mois d'un salarié : du 2e samedi du mois au 1er samedi du mois suivant (même règle que le serveur).
  DateTime moisSalarie(int semaine) {
    final veille = dateDuSamedi(semaine - 1);
    return DateTime(veille.year, veille.month);
  }

  int get semaineCourante {
    final debut = premierSamediJanvier;
    final now   = DateTime.now();
    if (now.isBefore(debut)) return 1;
    return ((now.difference(debut).inDays) ~/ 7 + 1).clamp(1, kTotalSemaines);
  }

  // ── Statut ────────────────────────────────────────────────
  String calculerStatut(int membreId) {
    final sem    = semaineCourante;
    final statut = statutSemaine(membreId, sem);
    if (statut == 'paye') return 'Payé';
    if (DateTime.now().weekday > DateTime.saturday) return 'En retard';
    return 'Impayé';
  }

  bool aPayeSemaine(int membreId, int semaine) =>
      cotisationsParMembre[membreId]?[semaine] == 'paye';

  /// Le serveur renvoie 'non_du' pour une semaine d'avant l'inscription du membre.
  bool estDuSemaine(int membreId, int semaine) =>
      cotisationsParMembre[membreId]?[semaine] != 'non_du';

  String statutSemaine(int membreId, int semaine) =>
      cotisationsParMembre[membreId]?[semaine] ?? 'impaye';

  void saveCotisationId(int membreId, int semaine, int cotisationId) {
    _cotisationIds.putIfAbsent(membreId, () => {});
    _cotisationIds[membreId]![semaine] = cotisationId;
  }

  int? getCotisationId(int membreId, int semaine) =>
      _cotisationIds[membreId]?[semaine];

  // ── Chargement tontines ← NOUVEAU ────────────────────────
  Future<void> chargerTontines() async {
    try {
      final res = await ApiService().getTontines();
      final cats = (res['categories'] as List? ?? []);
      tontines = cats
          .expand((cat) => (cat['tontines'] as List? ?? []))
          .map((t) => TontineModel.fromJson(t as Map<String, dynamic>))
          .toList();
      notifyListeners();
    } catch (_) {}
  }

  /// Tontines groupées par catégorie (pour le picker)
  Map<String, List<TontineModel>> get tontinesParCategorie {
    final map = <String, List<TontineModel>>{};
    for (final t in tontines) {
      map.putIfAbsent(t.categorie, () => []).add(t);
    }
    return map;
  }

  // ── Chargement membres ────────────────────────────────────
  bool _chargeEnCours = false;

  Future<void> chargerMembres() async {
    if (_chargeEnCours) return;
    _chargeEnCours = true;
    isLoading = true; errorMsg = null; notifyListeners();
    try {
      // Charge les tontines en parallèle si pas encore chargées
      if (tontines.isEmpty) unawaited(chargerTontines());

      final res  = await ApiService().getMembres();
      final data = (res['data'] as List?) ?? (res['membres'] as List?) ?? [];
      membres = data
          .map((j) => Membre.fromJson(j as Map<String, dynamic>))
          .toList();
    } on ApiException catch (e) {
      errorMsg = e.message;
    } catch (_) {
      errorMsg = 'Erreur réseau';
    }
    _chargeEnCours = false;
    isLoading = false; notifyListeners();
  }

  Future<void> chargerCotisationsSemaine([int? semaine]) async {
    final s = semaine ?? semaineCourante;
    try {
      final res = await ApiService().getCotisationsSemaine(s);
      appliquerSemaine(s, (res['membres'] as List? ?? []));
    } catch (e) {
      debugPrint("Erreur chargement cotisations: $e");
    }
  }

  /// Applique la grille de la semaine [s] renvoyée par le serveur. Un membre qui n'y figure pas
  /// (pas inscrit au registre de cette année) n'a rien à payer cette semaine.
  void appliquerSemaine(int s, List items) {
      final presents = {for (final item in items) item['membre_id'] as int};
      for (final m in membres) {
        if (!presents.contains(m.id)) cotisationsParMembre.putIfAbsent(m.id, () => {})[s] = 'non_du';
      }

      for (final item in items) {
        final mid    = item['membre_id'] as int;
        final statut = item['statut'] as String? ?? 'impaye';
        final cotId  = item['cotisation_id'] as int?;

        final ancien        = cotisationsParMembre[mid]?[s];
        final ancienPartiel = versesPartiels[mid]?[s] ?? 0;
        cotisationsParMembre.putIfAbsent(mid, () => {});
        cotisationsParMembre[mid]![s] = statut;
        if (cotId != null) saveCotisationId(mid, s, cotId);

        final partiels = versesPartiels.putIfAbsent(mid, () => {});
        if (statut == 'partiel') {
          partiels[s] = item['montant_paye'] as int? ?? 0;
        } else {
          partiels.remove(s);
        }

        final resteMois = item['reste_du_mois'] as int?;
        if (resteMois != null) {
          restesDuMois[mid] = resteMois;
        } else {
          restesDuMois.remove(mid);
        }

        final semainesDues = (item['retards'] as List? ?? const []).cast<int>();
        final restes = (item['retards_restes'] as List? ?? const []).cast<int>();
        final mise = membres.where((m) => m.id == mid).firstOrNull?.montantCotisation ?? 0;
        retards[mid] = {
          for (final (i, r) in semainesDues.indexed) r: i < restes.length ? restes[i] : mise,
        };

        final avance = item['avance_jusqu_a'] as int?;
        if (avance != null) {
          avances[mid] = avance;
        } else {
          avances.remove(mid);
        }

        final par = item['encaisse_par'] as String?;
        final a   = item['encaisse_a'] as String?;
        final auteurs = encaissements.putIfAbsent(mid, () => {});
        if (statut == 'paye' && par != null) {
          auteurs[s] = a != null ? '$par · $a' : par;
        } else {
          auteurs.remove(s);
        }

        // Garde les totaux du membre cohérents quand un autre admin a encaissé, complété ou annulé.
        final nouveauPartiel = partiels[s] ?? 0;
        if (ancien != null && (ancien != statut || ancienPartiel != nouveauPartiel)) {
          for (final m in membres.where((e) => e.id == mid)) {
            int argent(String st, int partiel) =>
                st == 'paye' ? m.montantCotisation : (st == 'partiel' ? partiel : 0);
            m.totalCotiseCfa   += argent(statut, nouveauPartiel) - argent(ancien, ancienPartiel);
            m.semainesCotisees += (statut == 'paye' ? 1 : 0) - (ancien == 'paye' ? 1 : 0);
          }
          if (statut == 'paye') {
            cotisationsSemaines.putIfAbsent(mid, () => {}).add(s);
          } else {
            cotisationsSemaines[mid]?.remove(s);
          }
        }
      }
      notifyListeners();
  }

  Future<void> chargerHistoriqueMembre(int membreId) async {
    try {
      final res   = await ApiService().getCotisationsMembre(membreId);
      final items = (res['cotisations'] as List? ?? []);
      cotisationsParMembre[membreId] = {};
      for (final c in items) {
        final sem    = c['num_semaine'] as int;
        final statut = c['statut'] as String? ?? 'impaye';
        final cotId  = c['id'] as int?;
        cotisationsParMembre[membreId]![sem] = statut;
        if (cotId != null) saveCotisationId(membreId, sem, cotId);
      }
      notifyListeners();
    } catch (e) {
      debugPrint("Erreur historique: $e");
    }
  }

  // ── Mutations membres ─────────────────────────────────────
  void ajouterMembre(Membre m)  { membres.add(m);                         notifyListeners(); }
  void supprimerMembre(int id)  { membres.removeWhere((m) => m.id == id); notifyListeners(); }

  void mettreAJourMembre(Membre m) {
    final idx = membres.indexWhere((e) => e.id == m.id);
    if (idx >= 0) membres[idx] = m;
    notifyListeners();
  }

  // ── Mutations cotisations ← MODIFIÉ : utilise montant du membre ──
  void encaisserLocal(int membreId, int semaine) {
    cotisationsParMembre.putIfAbsent(membreId, () => {});
    cotisationsParMembre[membreId]![semaine] = 'paye';
    cotisationsSemaines.putIfAbsent(membreId, () => {}).add(semaine);

    try {
      final m = membres.firstWhere((e) => e.id == membreId);
      m.semainesCotisees++;
      m.totalCotiseCfa += m.montantCotisation; // ← MODIFIÉ
      m.estEligibleMoto = m.semainesCotisees >= kSeuilEligibilite;
    } catch (_) {}

    notifyListeners();
  }

  void annulerLocal(int membreId, int semaine) {
    final etaitPartiel = cotisationsParMembre[membreId]?[semaine] == 'partiel';
    final dejaVerse    = versesPartiels[membreId]?.remove(semaine) ?? 0;
    cotisationsParMembre[membreId]?[semaine] = 'impaye';
    cotisationsSemaines[membreId]?.remove(semaine);

    try {
      final m = membres.firstWhere((e) => e.id == membreId);
      if (etaitPartiel) {
        // Une semaine partielle n'était pas comptée : on ne retire que l'argent versé.
        m.totalCotiseCfa -= dejaVerse;
      } else if (m.semainesCotisees > 0) {
        m.semainesCotisees--;
        m.totalCotiseCfa -= m.montantCotisation; // ← MODIFIÉ
        m.estEligibleMoto = m.semainesCotisees >= kSeuilEligibilite;
      }
    } catch (_) {}

    notifyListeners();
  }
}

// Helper pour appel async non-attendu
void unawaited(Future<void> future) => future.ignore();
/// Après 10 semaines sans cotiser, le serveur met les sanctions impayées de côté ;
/// elles sont annulées quand le membre est marqué abandonné. Une sanction payée compte toujours.
/// Année du registre où l'on inscrit au jour [maintenant] : après le samedi de la semaine 52, c'est déjà l'année suivante.
int anneeRegistre(DateTime maintenant) {
  final annee = maintenant.year;
  final premier = DateTime(annee, 1, 1).add(Duration(days: (DateTime.saturday - DateTime(annee, 1, 1).weekday) % 7));
  final semaine52 = premier.add(const Duration(days: 51 * 7));
  return maintenant.isAfter(DateTime(semaine52.year, semaine52.month, semaine52.day, 23, 59, 59)) ? annee + 1 : annee;
}

bool sanctionComptee(Map s) => s['statut'] == 'paye' || s['etat'] == null;

/// Encaissé et en attente des sanctions datées de [annee] (date « jj/mm/aaaa ») : chaque tontine se règle à part.
({int encaisse, int attente}) totauxSanctions(Iterable<Map> sanctions, int annee) {
  var encaisse = 0, attente = 0;
  for (final s in sanctions) {
    if (!'${s['date_sanction'] ?? ''}'.endsWith('/$annee') || !sanctionComptee(s)) continue;
    final montant = (s['montant'] as num?)?.toInt() ?? 0;
    if (s['statut'] == 'paye') {
      encaisse += montant;
    } else {
      attente += montant;
    }
  }
  return (encaisse: encaisse, attente: attente);
}

String libelleSanction(Map s) {
  if (s['statut'] == 'paye') return 'Payée';
  return switch (s['etat']) {
    'mise_de_cote' => 'Mise de côté',
    'annulee' => 'Annulée (abandon)',
    _ => 'En attente',
  };
}
