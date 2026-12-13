/// Foto gunung dari Wikimedia Commons. Lisensi CC mewajibkan nama pembuat ditampilkan,
/// jadi setiap foto baru harus ikut masuk ke [kreditFoto] dan assets/foto/KREDIT.md.
const fotoSplash = 'assets/foto/splash.jpg';
const fotoOnboarding = 'assets/foto/onboarding.jpg';

/// Hanya gunung yang fotonya benar-benar gunung itu. Yang lain memakai gambar bentuk.
const _fotoGunung = {
  'Agung': 'assets/foto/agung.jpg',
  'Anak Krakatau': 'assets/foto/anak_krakatau.jpg',
  'Bromo': 'assets/foto/bromo.jpg',
  'Kelud': 'assets/foto/kelud.jpg',
  'Merapi': 'assets/foto/merapi.jpg',
  'Rinjani': 'assets/foto/rinjani.jpg',
  'Semeru': 'assets/foto/semeru.jpg',
  'Sinabung': 'assets/foto/sinabung.jpg',
};

String? fotoGunung(String? nama) => _fotoGunung[nama];

/// (judul, pembuat, lisensi)
const kreditFoto = [
  ('Merapi Volcano during sunrise 2019', 'Desember01', 'CC BY-SA 4.0'),
  ('Gunung Merapi - Sawah - Perumahan', 'Petra Farohmawati', 'CC BY-SA 4.0'),
  ('Merapi dari Bukit Klangon tahun 2024', 'Kennf1', 'CC BY 4.0'),
  ('Puncak Mahameru, Kalimati, Gunung Semeru, Malang, Jawa Timur, 13092015', 'Eko Raharjo', 'CC BY-SA 4.0'),
  ('Bromo and Semeru volcanoes, Java, Indonesia, 20220820 0758 9553', 'Jakub Hałun', 'CC BY-SA 4.0'),
  ('Mount Sinabung 2017 (33117536845)', 'Pavel Kirillov from St.Petersburg, Russia', 'CC BY-SA 2.0'),
  ('Gunung Agung 1', 'Slleong', 'CC0'),
  ('Anak Krakatau-2', 'Lord Mountbatten', 'CC BY-SA 3.0'),
  ('Gunung Rinjani dari Jalur Sembalun', 'Giovari max', 'CC BY-SA 4.0'),
  ('Gunung Kelud, Kediri', 'Lutfi adn', 'CC BY-SA 4.0'),
];
