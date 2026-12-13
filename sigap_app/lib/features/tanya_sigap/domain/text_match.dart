/// Pencocokan teks ketikan peternak: huruf kecil, singkatan, huruf berulang,
/// imbuhan sederhana, dan salah ketik satu huruf (kurang/lebih) untuk kata panjang.
library;

const _slang = {
  'ga': 'tidak', 'gak': 'tidak', 'gk': 'tidak', 'nga': 'tidak', 'ngak': 'tidak', 'enga': 'tidak',
  'engak': 'tidak', 'ndak': 'tidak', 'nda': 'tidak', 'tak': 'tidak', 'tdk': 'tidak', 'kagak': 'tidak',
  'kaga': 'tidak', 'idak': 'tidak', 'bs': 'bisa', 'bsa': 'bisa', 'sy': 'saya', 'blm': 'belum',
  'udh': 'sudah', 'sdh': 'sudah', 'udah': 'sudah', 'dah': 'sudah', 'yg': 'yang', 'dgn': 'dengan',
  'utk': 'untuk', 'gmn': 'gimana', 'knp': 'kenapa', 'jg': 'juga', 'aj': 'saja', 'aja': 'saja',
  'tau': 'tahu', 'taw': 'tahu', 'gatau': 'tidak tahu', 'gtau': 'tidak tahu', 'gktau': 'tidak tahu',
  'gataw': 'tidak tahu', 'ntah': 'entah',
};

/// Teks -> daftar kata baku. "kejang2" -> kejang kejang; "gaaak" -> tidak; "robohhh" -> roboh.
List<String> tokens(String s) {
  var t = s.toLowerCase();
  t = t.replaceAllMapped(RegExp(r'([a-z]+)2\b'), (m) => '${m[1]} ${m[1]}');
  t = t.replaceAll(RegExp(r'[^a-z0-9]+'), ' ');
  t = t.replaceAllMapped(RegExp(r'([a-z])\1+'), (m) => m[1]!);
  return [
    for (final w in t.split(' '))
      if (w.isNotEmpty) ...(_slang[w] ?? w).split(' '),
  ];
}

/// Kata kunci dibakukan dengan cara yang sama supaya huruf ganda tidak membuat beda.
String canon(String kw) => tokens(kw).join(' ');

const _suffixes = ['nya', 'ku', 'mu', 'lah', 'kan', 'an', 'i', 'in', 'pun'];
const _prefixes = ['meng', 'peng', 'men', 'mem', 'pen', 'pem', 'ber', 'ter', 'per', 'me', 'pe', 'di', 'ke', 'se'];

bool _withSuffix(String w, String kw) {
  if (w == kw) return true;
  if (!w.startsWith(kw)) return false;
  final rest = w.substring(kw.length);
  return _suffixes.contains(rest) || (rest.startsWith('an') && _suffixes.contains(rest.substring(2)));
}

/// Satu huruf kurang atau lebih (bukan ganti huruf: "lumpur" tidak sama dengan "lumpuh").
bool _oneInsDel(String a, String b) {
  if ((a.length - b.length).abs() != 1) return false;
  final (s, l) = a.length < b.length ? (a, b) : (b, a);
  var i = 0, j = 0, skipped = false;
  while (i < s.length && j < l.length) {
    if (s[i] == l[j]) {
      i++;
      j++;
    } else {
      if (skipped) return false;
      skipped = true;
      j++;
    }
  }
  return true;
}

/// Kata [w] cocok dengan kata kunci [kw] (sudah baku), termasuk imbuhan.
bool wordMatches(String w, String kw, {bool fuzzy = false}) {
  if (_withSuffix(w, kw)) return true;
  for (final p in _prefixes) {
    if (w.length > p.length + 2 && w.startsWith(p) && _withSuffix(w.substring(p.length), kw)) return true;
  }
  return fuzzy && kw.length >= 5 && _oneInsDel(w, kw);
}

/// Pola frasa: kata dipisah spasi, "*" = 0 sampai 2 kata apa saja.
bool phraseMatches(List<String> words, String pattern, {bool fuzzy = false}) {
  final pat = pattern.split(' ').map((p) => p == '*' ? p : canon(p)).toList();
  bool at(int i, int k) {
    if (k == pat.length) return true;
    if (pat[k] == '*') {
      for (var skip = 0; skip <= 2 && i + skip <= words.length; skip++) {
        if (at(i + skip, k + 1)) return true;
      }
      return false;
    }
    return i < words.length && wordMatches(words[i], pat[k], fuzzy: fuzzy) && at(i + 1, k + 1);
  }

  for (var i = 0; i < words.length; i++) {
    if (at(i, 0)) return true;
  }
  return false;
}

const stopwords = {
  'yang', 'dan', 'di', 'ke', 'dari', 'ini', 'itu', 'apa', 'apakah', 'saya', 'aku', 'kami', 'kita', 'ternak',
  'untuk', 'buat', 'bisa', 'ada', 'tidak', 'mau', 'sudah', 'belum', 'kalau', 'jika', 'harus', 'dengan',
  'atau', 'juga', 'saja', 'ya', 'pak', 'bu', 'gimana', 'bagaimana', 'kenapa', 'mengapa', 'berapa', 'nya',
  'tolong', 'dong', 'sih', 'kah', 'lagi', 'masih', 'sangat', 'banyak', 'sedikit', 'pada', 'dalam', 'oleh',
  'akan', 'agar', 'supaya', 'karena', 'jadi', 'tapi', 'sama', 'seperti', 'lebih', 'paling', 'hari', 'mana',
  'kapan', 'boleh', 'siapa',
};

/// Akar kata kasar untuk pencarian kartu: buang awalan dan akhiran umum.
String stem(String w) {
  var s = w;
  for (final p in _prefixes) {
    if (s.length - p.length >= 4 && s.startsWith(p)) {
      s = s.substring(p.length);
      break;
    }
  }
  for (final x in _suffixes) {
    if (s.length - x.length >= 4 && s.endsWith(x)) {
      s = s.substring(0, s.length - x.length);
      break;
    }
  }
  return s;
}

Set<String> stems(String text) => {
      for (final w in tokens(text))
        if (w.length >= 3 && !stopwords.contains(w)) stem(w),
    };
