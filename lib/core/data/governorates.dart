/// Liste normalisée des 24 gouvernorats tunisiens et de leurs principales
/// villes (NFR-01 : villes choisies dans une liste normalisée).
///
/// Chaque gouvernorat possède sa propre image : `assets/images/governorates/<id>.jpg`.
/// Pour remplacer une illustration par une vraie photographie, il suffit de
/// remplacer le fichier portant le même nom.
library;

class Governorate {
  const Governorate({
    required this.id,
    required this.name,
    required this.region,
    required this.tagline,
    required this.cities,
  });

  /// Identifiant stable stocké dans Firestore (ex. `ben_arous`).
  final String id;

  /// Nom affiché (ex. `Ben Arous`).
  final String name;

  /// Région (Grand Tunis, Sahel, Sud…).
  final String region;

  /// Courte description affichée sur l'image.
  final String tagline;

  /// Villes principales, la première étant le chef-lieu.
  final List<String> cities;

  String get imageAsset => 'assets/images/governorates/$id.jpg';

  String get capital => cities.first;

  @override
  bool operator ==(Object other) => other is Governorate && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

const List<Governorate> kGovernorates = [
  Governorate(
    id: 'tunis',
    name: 'Tunis',
    region: 'Grand Tunis',
    tagline: 'Médina, Sidi Bou Saïd et Carthage',
    cities: [
      'Tunis',
      'La Marsa',
      'Carthage',
      'Le Bardo',
      'La Goulette',
      'Sidi Bou Saïd',
      'El Menzah',
    ],
  ),
  Governorate(
    id: 'ariana',
    name: 'Ariana',
    region: 'Grand Tunis',
    tagline: 'La ville des roses',
    cities: [
      'Ariana',
      'La Soukra',
      'Raoued',
      'Ettadhamen',
      'Kalâat el-Andalous',
      'Sidi Thabet',
      'Mnihla',
    ],
  ),
  Governorate(
    id: 'ben_arous',
    name: 'Ben Arous',
    region: 'Grand Tunis',
    tagline: 'Au pied du Boukornine',
    cities: [
      'Ben Arous',
      'Hammam Lif',
      'Radès',
      'Ezzahra',
      'Hammam Chott',
      'Mégrine',
      'El Mourouj',
      'Fouchana',
      'Mornag',
    ],
  ),
  Governorate(
    id: 'manouba',
    name: 'Manouba',
    region: 'Grand Tunis',
    tagline: 'Palais beylicaux et plaines fertiles',
    cities: [
      'Manouba',
      'Den Den',
      'Douar Hicher',
      'Oued Ellil',
      'Tebourba',
      'Djedeida',
      'Mornaguia',
    ],
  ),
  Governorate(
    id: 'nabeul',
    name: 'Nabeul',
    region: 'Cap Bon',
    tagline: 'Poterie, agrumes et plages',
    cities: [
      'Nabeul',
      'Hammamet',
      'Kélibia',
      'Korba',
      'Menzel Temime',
      'Grombalia',
      'Soliman',
      'Dar Chaâbane',
    ],
  ),
  Governorate(
    id: 'zaghouan',
    name: 'Zaghouan',
    region: 'Nord-Est',
    tagline: 'Le temple des eaux',
    cities: ['Zaghouan', 'El Fahs', 'Nadhour', 'Zriba', 'Bir Mcherga'],
  ),
  Governorate(
    id: 'bizerte',
    name: 'Bizerte',
    region: 'Nord',
    tagline: 'Le vieux port et la Méditerranée',
    cities: [
      'Bizerte',
      'Menzel Bourguiba',
      'Mateur',
      'Ras Jebel',
      'Menzel Jemil',
      'Sejnane',
    ],
  ),
  Governorate(
    id: 'beja',
    name: 'Béja',
    region: 'Nord-Ouest',
    tagline: 'Le grenier à blé',
    cities: [
      'Béja',
      'Medjez el-Bab',
      'Testour',
      'Téboursouk',
      'Nefza',
      'Amdoun',
    ],
  ),
  Governorate(
    id: 'jendouba',
    name: 'Jendouba',
    region: 'Nord-Ouest',
    tagline: 'Bulla Regia et forêts de Kroumirie',
    cities: [
      'Jendouba',
      'Tabarka',
      'Aïn Draham',
      'Bou Salem',
      'Ghardimaou',
      'Fernana',
    ],
  ),
  Governorate(
    id: 'le_kef',
    name: 'Le Kef',
    region: 'Nord-Ouest',
    tagline: 'La kasbah sur la montagne',
    cities: [
      'Le Kef',
      'Dahmani',
      'Tajerouine',
      'Sakiet Sidi Youssef',
      'Kalâat Senan',
      'Nebeur',
    ],
  ),
  Governorate(
    id: 'siliana',
    name: 'Siliana',
    region: 'Nord-Ouest',
    tagline: 'Collines, barrages et oliviers',
    cities: ['Siliana', 'Makthar', 'Gaâfour', 'Bou Arada', 'Rouhia', 'El Krib'],
  ),
  Governorate(
    id: 'sousse',
    name: 'Sousse',
    region: 'Sahel',
    tagline: 'Le ribat et la perle du Sahel',
    cities: [
      'Sousse',
      'Hammam Sousse',
      'Msaken',
      'Kalâa Kebira',
      'Akouda',
      'Enfidha',
      'Port El Kantaoui',
    ],
  ),
  Governorate(
    id: 'monastir',
    name: 'Monastir',
    region: 'Sahel',
    tagline: 'Ribat et bord de mer',
    cities: [
      'Monastir',
      'Ksar Hellal',
      'Moknine',
      'Jemmal',
      'Skanès',
      'Téboulba',
      'Sahline',
    ],
  ),
  Governorate(
    id: 'mahdia',
    name: 'Mahdia',
    region: 'Sahel',
    tagline: 'L’amphithéâtre d’El Jem',
    cities: [
      'Mahdia',
      'El Jem',
      'Ksour Essef',
      'Chebba',
      'Bou Merdes',
      'Sidi Alouane',
    ],
  ),
  Governorate(
    id: 'sfax',
    name: 'Sfax',
    region: 'Centre-Est',
    tagline: 'Médina fortifiée et oliveraies',
    cities: [
      'Sfax',
      'Sakiet Ezzit',
      'Sakiet Eddaïer',
      'Mahrès',
      'Jebiniana',
      'El Hencha',
      'Thyna',
      'Kerkennah',
    ],
  ),
  Governorate(
    id: 'kairouan',
    name: 'Kairouan',
    region: 'Centre',
    tagline: 'La Grande Mosquée',
    cities: [
      'Kairouan',
      'Haffouz',
      'Sbikha',
      'Oueslatia',
      'Bou Hajla',
      'Nasrallah',
      'Chebika',
    ],
  ),
  Governorate(
    id: 'kasserine',
    name: 'Kasserine',
    region: 'Centre-Ouest',
    tagline: 'Jebel Chambi et Sbeïtla',
    cities: ['Kasserine', 'Sbeïtla', 'Fériana', 'Thala', 'Foussana', 'Sbiba'],
  ),
  Governorate(
    id: 'sidi_bouzid',
    name: 'Sidi Bouzid',
    region: 'Centre-Ouest',
    tagline: 'Plaines agricoles',
    cities: [
      'Sidi Bouzid',
      'Regueb',
      'Meknassy',
      'Menzel Bouzaiane',
      'Bir El Hafey',
      'Jilma',
      'Mezzouna',
    ],
  ),
  Governorate(
    id: 'gabes',
    name: 'Gabès',
    region: 'Sud-Est',
    tagline: 'Oasis maritime et Matmata',
    cities: ['Gabès', 'El Hamma', 'Mareth', 'Matmata', 'Ghannouch', 'Métouia'],
  ),
  Governorate(
    id: 'medenine',
    name: 'Médenine',
    region: 'Sud-Est',
    tagline: 'Djerba et ksour',
    cities: [
      'Médenine',
      'Djerba Houmt Souk',
      'Djerba Midoun',
      'Zarzis',
      'Ben Gardane',
      'Beni Khedache',
    ],
  ),
  Governorate(
    id: 'tataouine',
    name: 'Tataouine',
    region: 'Sud-Est',
    tagline: 'Ksour et ghorfas',
    cities: ['Tataouine', 'Ghomrassen', 'Remada', 'Bir Lahmar', 'Dehiba'],
  ),
  Governorate(
    id: 'gafsa',
    name: 'Gafsa',
    region: 'Sud-Ouest',
    tagline: 'Canyons et oasis de montagne',
    cities: [
      'Gafsa',
      'Métlaoui',
      'Redeyef',
      'Moularès',
      'El Guettar',
      'El Ksar',
    ],
  ),
  Governorate(
    id: 'tozeur',
    name: 'Tozeur',
    region: 'Sud-Ouest',
    tagline: 'Palmeraies et chott el-Jérid',
    cities: ['Tozeur', 'Nefta', 'Degache', 'Tamerza', 'Hazoua'],
  ),
  Governorate(
    id: 'kebili',
    name: 'Kébili',
    region: 'Sud-Ouest',
    tagline: 'Douz, porte du Sahara',
    cities: ['Kébili', 'Douz', 'Souk Lahad', 'El Faouar', 'Jemna'],
  ),
];

final Map<String, Governorate> _byId = {
  for (final g in kGovernorates) g.id: g,
};

/// Retourne le gouvernorat correspondant à [id] ou `null`.
Governorate? governorateById(String? id) => id == null ? null : _byId[id];

/// Nom lisible du gouvernorat, ou l'identifiant brut à défaut.
String governorateName(String id) => _byId[id]?.name ?? id;

/// Chemin de l'image du gouvernorat (identique pour tous les écrans).
String governorateImage(String id) => 'assets/images/governorates/$id.jpg';

/// Vérifie qu'une ville appartient bien au gouvernorat (liste normalisée).
bool isValidCity(String governorateId, String city) =>
    _byId[governorateId]?.cities.contains(city) ?? false;
