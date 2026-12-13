// Tabel keputusan SIGAP (PRD bagian "Logika inti").
// Ini SARAN tindakan untuk ternak, bukan status resmi. Level gunung tetap
// diambil apa adanya dari MAGMA dan tidak pernah diubah di sini.

export const DECISIONS = ['AMAN', 'BERSIAP', 'PINDAHKAN', 'TINGGALKAN'];

export const LEVEL_LABELS = {
  1: 'Level I (Normal)',
  2: 'Level II (Waspada)',
  3: 'Level III (Siaga)',
  4: 'Level IV (Awas)',
};

/**
 * @param {number} level 1-4 dari MAGMA
 * @param {boolean|null} inRadius true/false, atau null jika radius tidak diketahui (diperlakukan "tidak")
 * @param {boolean|null} inZone kandang di dalam KRB gunung api (my-location); null = tidak diketahui ("tidak")
 */
export function decide(level, inRadius, inZone) {
  const r = inRadius === true;
  const z = inZone === true;
  switch (level) {
    case 2:
      return r || z ? 'BERSIAP' : 'AMAN';
    case 3:
      if (r) return 'PINDAHKAN';
      if (z) return 'BERSIAP';
      // Data radius dan zona sama-sama tidak diketahui: gagal ke arah aman.
      return inRadius == null && inZone == null ? 'BERSIAP' : 'AMAN';
    case 4:
      if (r) return 'TINGGALKAN';
      return z ? 'PINDAHKAN' : 'BERSIAP';
    case 1:
    default:
      return 'AMAN';
  }
}

/** Urutan keparahan, untuk app: notifikasi hanya jika keputusan makin berat. */
export function severity(decision) {
  return DECISIONS.indexOf(decision);
}
