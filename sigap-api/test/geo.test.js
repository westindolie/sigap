import { test } from 'node:test';
import assert from 'node:assert/strict';
import { haversineKm, parseRadiusKm, parseSectorMaxKm, normalizeName } from '../lib/geo.js';

test('haversine: titik sama = 0', () => {
  assert.equal(haversineKm(-7.542, 110.442, -7.542, 110.442), 0);
});

test('haversine: 1 derajat lintang ~ 111 km', () => {
  const d = haversineKm(-7, 110, -8, 110);
  assert.ok(Math.abs(d - 111.19) < 0.5, `dapat ${d}`);
});

test('parseRadiusKm: kasus PRD', () => {
  assert.equal(parseRadiusKm('radius 3 km'), 3);
  assert.equal(parseRadiusKm('radius 500 meter'), 0.5);
  assert.equal(parseRadiusKm('radius 2,5 km'), 2.5);
  assert.equal(parseRadiusKm('tidak ada angka di sini'), null);
  assert.equal(parseRadiusKm(null), null);
});

test('parseRadiusKm: beberapa radius -> ambil terbesar', () => {
  const t = 'di dalam wilayah radius 2 km dari pusat erupsi ... radius 1 km dari pulau baru';
  assert.equal(parseRadiusKm(t), 2);
});

test('parseSectorMaxKm: teks rekomendasi Merapi asli', () => {
  const t =
    'Sungai Boyong sejauh maksimal 5 km, Sungai Bedog, Krasak, Bebeng sejauh maksimal 7 km. ' +
    'Sungai Woro sejauh maksimal 3 km dan Sungai Gendol 5 km. lontaran ... radius 3 km dari puncak.';
  assert.equal(parseSectorMaxKm(t), 7);
  assert.equal(parseRadiusKm(t), 3);
  assert.equal(parseSectorMaxKm('tanpa sektor'), null);
});

test('normalizeName: huruf besar kecil dan spasi berlebih tetap cocok', () => {
  assert.equal(normalizeName('  Anak   KRAKATAU '), normalizeName('anak krakatau'));
});
