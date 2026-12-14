import '../core/models.dart';

class Language {
  const Language(
    this.id,
    this.label,
    this.native,
    this.artists, {
    this.words = const [],
    this.chart,
  });

  final String id;
  final String label;

  /// The name in its own script, shown next to [label] in the picker.
  final String native;

  /// Well-known artists: seeds for Home until the user has history, and a way to spot the singer
  /// behind a label channel's upload. ponytail: hand-picked; refresh them now and then.
  final List<String> artists;

  /// Words in a title that give the language away ("New Punjabi Song").
  final List<String> words;

  /// YouTube's weekly chart playlist for this language (what is popular right now); null where YouTube has none.
  final String? chart;

  /// How the language is written in search queries.
  String get q => label.toLowerCase();
}

const languages = <Language>[
  Language(
    'hindi',
    'Hindi',
    'हिन्दी',
    [
      'Arijit Singh',
      'Shreya Ghoshal',
      'Atif Aslam',
      'Jubin Nautiyal',
      'Neha Kakkar',
      'Pritam',
      'Sonu Nigam',
      'Vishal Mishra',
      'Kishore Kumar',
      'Lata Mangeshkar',
    ],
    words: ['hindi', 'bollywood'],
    chart: 'PL4fGSI1pDJn5RgLW0Sb_zECecWdH_4zOX',
  ),
  Language(
    'punjabi',
    'Punjabi',
    'ਪੰਜਾਬੀ',
    [
      'Karan Aujla',
      'Diljit Dosanjh',
      'AP Dhillon',
      'Sidhu Moose Wala',
      'Shubh',
      'Guru Randhawa',
      'B Praak',
      'Ammy Virk',
    ],
    words: ['punjabi'],
    chart: 'PL4fGSI1pDJn5JXkyIohg2RstsbL2SnRew',
  ),
  Language('english', 'English', 'English', [
    'Taylor Swift',
    'The Weeknd',
    'Ed Sheeran',
    'Billie Eilish',
    'Dua Lipa',
    'Sabrina Carpenter',
    'Bruno Mars',
    'Drake',
  ], chart: 'PL4fGSI1pDJn49TUu37nJoN2QTeYuRwmNv'),
  Language(
    'tamil',
    'Tamil',
    'தமிழ்',
    [
      'Anirudh Ravichander',
      'A. R. Rahman',
      'Sid Sriram',
      'Yuvan Shankar Raja',
      'Harris Jayaraj',
      'Dhanush',
    ],
    words: ['tamil', 'kollywood'],
    chart: 'PL4fGSI1pDJn4WX22qg1Po7qKOwOb4H6Sk',
  ),
  Language(
    'telugu',
    'Telugu',
    'తెలుగు',
    [
      'Devi Sri Prasad',
      'Thaman S',
      'Anurag Kulkarni',
      'Mangli',
      'Armaan Malik',
    ],
    words: ['telugu', 'tollywood'],
    chart: 'PL4fGSI1pDJn5ALuqpEj_YZ8mEyw9WN8jd',
  ),
  Language(
    'bengali',
    'Bengali',
    'বাংলা',
    ['Anupam Roy', 'Nachiketa', 'Rupam Islam', 'Iman Chakraborty'],
    words: ['bengali', 'bangla'],
  ),
  Language(
    'marathi',
    'Marathi',
    'मराठी',
    ['Ajay-Atul', 'Avadhoot Gupte', 'Adarsh Shinde', 'Anand Shinde'],
    words: ['marathi'],
  ),
  Language(
    'gujarati',
    'Gujarati',
    'ગુજરાતી',
    ['Kinjal Dave', 'Geeta Rabari', 'Jignesh Kaviraj', 'Aishwarya Majmudar'],
    words: ['gujarati', 'garba'],
  ),
  Language(
    'bhojpuri',
    'Bhojpuri',
    'भोजपुरी',
    ['Pawan Singh', 'Khesari Lal Yadav', 'Shilpi Raj', 'Neelkamal Singh'],
    words: ['bhojpuri'],
    chart: 'PL4fGSI1pDJn4ivDqrsepD3tvHsp0KTDRM',
  ),
  Language(
    'haryanvi',
    'Haryanvi',
    'हरियाणवी',
    ['Masoom Sharma', 'Renuka Panwar', 'Diler Kharkiya', 'Sapna Choudhary'],
    words: ['haryanvi'],
    chart: 'PL4fGSI1pDJn4tiNLMZVGGt2Kghgw__2u0',
  ),
  Language(
    'kannada',
    'Kannada',
    'ಕನ್ನಡ',
    ['Vijay Prakash', 'Sanjith Hegde', 'Arjun Janya', 'Rajesh Krishnan'],
    words: ['kannada'],
  ),
  Language(
    'malayalam',
    'Malayalam',
    'മലയാളം',
    ['K. S. Chithra', 'Vineeth Sreenivasan', 'Sushin Shyam', 'Shaan Rahman'],
    words: ['malayalam'],
  ),
  Language(
    'kpop',
    'K-pop',
    '케이팝',
    ['BTS', 'BLACKPINK', 'Stray Kids', 'NewJeans', 'TWICE', 'SEVENTEEN'],
    words: ['kpop', 'k-pop', 'korean'],
  ),
  Language(
    'spanish',
    'Spanish',
    'Español',
    ['Bad Bunny', 'Karol G', 'Shakira', 'Peso Pluma', 'Rosalía'],
    words: ['spanish', 'reggaeton', 'latino', 'español'],
  ),
];

Language? languageById(String id) =>
    languages.where((l) => l.id == id).firstOrNull;

/// The Home shelf for "popular right now": YouTube's weekly chart where there is one (the `chart:` prefix),
/// otherwise a search.
/// [tab] is the language tab's own copy, so each screen's shelf retries on its own after an empty (offline) answer.
String topQuery(Language l, {bool tab = false}) => l.chart == null
    ? 'top ${l.q} songs${tab ? ' this week' : ''}'
    : 'chart:${l.chart}${tab ? '#tab' : ''}';

/// The four stations on a language tab. Each tap picks one of several searches of the same flavour,
/// and the answer is shuffled, so a station never opens with the same songs twice.
List<(String, List<String>)> stationsOf(Language l) => [
  ('${l.label} radio', ['${l.q} songs', 'top ${l.q} hits', 'best of ${l.q} songs', 'latest ${l.q} songs', 'trending ${l.q} songs', '${l.q} hit songs playlist']),
  ('Retro ${l.label}', ['old ${l.q} songs classics', '90s ${l.q} songs', '80s ${l.q} golden hits', 'evergreen ${l.q} songs', 'old is gold ${l.q} songs', '70s ${l.q} classic songs']),
  ('${l.label} romance', ['${l.q} romantic songs', '${l.q} love songs', '${l.q} romantic hits', 'best ${l.q} romantic songs playlist', '${l.q} heart touching love songs', '${l.q} sad love songs']),
  ('${l.label} party', ['${l.q} party songs', '${l.q} dance songs', '${l.q} dj party hits', '${l.q} club songs', '${l.q} wedding dance songs', 'best ${l.q} party playlist']),
];

// Unicode blocks → language. Devanagari is shared by Hindi, Marathi, Bhojpuri…; Hindi is the likeliest.
const _scripts = <(int, int, String)>[
  (0x0900, 0x097F, 'hindi'),
  (0x0980, 0x09FF, 'bengali'),
  (0x0A00, 0x0A7F, 'punjabi'),
  (0x0A80, 0x0AFF, 'gujarati'),
  (0x0B80, 0x0BFF, 'tamil'),
  (0x0C00, 0x0C7F, 'telugu'),
  (0x0C80, 0x0CFF, 'kannada'),
  (0x0D00, 0x0D7F, 'malayalam'),
  (0xAC00, 0xD7AF, 'kpop'),
];

// Channels of record labels and music TV, not singers. Words that real artists also use ("music", "studio",
// "official", "digital") are deliberately not here; ponytail: extend the list of label names when one slips through.
final _label = RegExp(
  r'\b(?:records?|recordings?|entertainments?|films?|movies?|productions?|pictures|network|media|gaana|saavn|lyrics|lyrical|hits|tv)\b'
  r'|\bmusic (?:company|india|group|label|world)\b'
  r'|t-?series|\byrf\b|yash raj|saregama|\bvenus\b|zee music|sony music|times music|desi melodies|lahari|aditya music|think music|\bdivo\b',
  caseSensitive: false,
);
final _suffix = RegExp(r'\s*(?:-\s*topic|vevo)\s*$', caseSensitive: false);
final _official = RegExp(r'\s+official$', caseSensitive: false);
final _several = RegExp(
  r'\s*(?:,|&|\s+x\s+|\bfeat\.?(?=\s)|\bft\.?(?=\s)|\bwith\b)\s*',
  caseSensitive: false,
);
final _bracketed = RegExp(r'\([^)]*\)|\[[^\]]*\]');
final _titleParts = RegExp(
  r'\s[-–—]\s|\||,|&|\(|\)|\[|\]|\bfeat\.?\s|\bft\.?\s|\s+x\s+',
  caseSensitive: false,
);
final _nameWord = RegExp(r"^(?:\p{Lu}|\p{Lo})[\p{L}.'’-]*$", unicode: true);

// Names that contain a separator but are one artist.
const _oneArtist = [
  'tyler, the creator',
  'earth, wind & fire',
  'crosby, stills & nash',
  'simon & garfunkel',
  'hall & oates',
  'vishal & shekhar',
  'salim & sulaiman',
  'sachin & jigar',
  'florence + the machine',
];

// Words that show a title part is not a person ("Full Video", "Latest Song").
const _noise = {
  'video',
  'song',
  'songs',
  'lyrics',
  'lyrical',
  'audio',
  'official',
  'full',
  'hd',
  'latest',
  'new',
  'movie',
  'film',
  'from',
  'teaser',
  'trailer',
  'promo',
  'visualizer',
  'reel',
  'reels',
  'viral',
  'hit',
  'hits',
  'jukebox',
  'remix',
  'mix',
  'presents',
  'music',
  'records',
  'version',
  'track',
  'title',
  'theme',
  'live',
  'cover',
};

final _seedNames = {
  for (final l in languages)
    for (final a in l.artists) a.toLowerCase(): a,
};

String _first(String names) {
  final lower = names.toLowerCase();
  for (final k in _oneArtist) {
    if (lower == k || lower.startsWith('$k '))
      return names.substring(0, k.length);
  }
  return names.split(_several).first.trim();
}

bool _isLabel(String name) => _label.hasMatch(name);

/// "Mohit Chauhan" yes, "Full Video" no: a title part that looks like a person's name.
String? _asName(String part) {
  final name = _first(part.replaceAll(_bracketed, ' ').trim());
  final words = name.split(RegExp(r'\s+'));
  if (words.length < 2 || words.length > 4 || _isLabel(name)) return null;
  for (final w in words) {
    if (!_nameWord.hasMatch(w) ||
        _noise.contains(w.toLowerCase().replaceAll('.', '')))
      return null;
  }
  return name;
}

/// The singer of [t], or null when there is no reliable answer. A song or film name is never returned as an artist.
String? artistOf(Track t) {
  final a = t.artist.replaceAll(_suffix, '').replaceAll(_official, '').trim();
  if (a.isNotEmpty && !_isLabel(a)) return _first(a);
  // A label uploaded it: the singer is a whole part of the title ("Elevated | Shubh", "Karan Aujla - For A Reason")...
  for (final part in t.title.split(_titleParts)) {
    final known = _seedNames[part.trim().toLowerCase()];
    if (known != null) return known;
  }
  // ...or the last "|" part, the usual "Song - Film | Singer" layout.
  final bars = t.title.split('|');
  return bars.length >= 2 ? _asName(bars.last) : null;
}

/// Every name credited on [t]: the channel (unless it is a label) and each part of the title
/// ("Shayad | Kartik | Pritam | Arijit Singh", "Heeriye ft Arijit Singh").
Iterable<String> creditsOf(Track t) sync* {
  final a = t.artist.replaceAll(_suffix, '').replaceAll(_official, '').trim();
  if (a.isNotEmpty && !_isLabel(a)) yield* a.split(_several);
  for (final p in t.title.split(_titleParts)) {
    yield p.trim();
  }
}

/// Best guess of the language of [t]; null when there is nothing to go on.
String? languageOf(Track t) {
  for (final tag in t.tags) {
    if (tag.startsWith('lang:')) return tag.substring(5);
  }
  final a = artistOf(t)?.toLowerCase();
  if (a != null) {
    for (final l in languages) {
      if (l.artists.any((x) => x.toLowerCase() == a)) return l.id;
    }
  }
  final text = '${t.title} ${t.artist}'.toLowerCase();
  for (final l in languages) {
    if (l.words.any(
      (w) =>
          RegExp('(?:^|[^a-z])${RegExp.escape(w)}(?:\$|[^a-z])').hasMatch(text),
    ))
      return l.id;
  }
  for (final r in text.runes) {
    for (final (from, to, id) in _scripts) {
      if (r >= from && r <= to) return id;
    }
  }
  return null;
}
