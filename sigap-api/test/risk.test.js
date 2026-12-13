import { test } from 'node:test';
import assert from 'node:assert/strict';
import { decide, severity } from '../lib/risk.js';

// Setiap baris tabel keputusan PRD. null = "apa pun".
const TABLE = [
  [1, null, null, 'AMAN'],
  [2, true, null, 'BERSIAP'],
  [2, false, true, 'BERSIAP'],
  [2, false, false, 'AMAN'],
  [3, true, null, 'PINDAHKAN'],
  [3, false, true, 'BERSIAP'],
  [3, false, false, 'AMAN'],
  [4, true, null, 'TINGGALKAN'],
  [4, false, true, 'PINDAHKAN'],
  [4, false, false, 'BERSIAP'],
];

for (const [level, inRadius, inZone, expected] of TABLE) {
  const zones = inZone === null ? [true, false, null] : [inZone];
  const radii = inRadius === null ? [true, false, null] : [inRadius];
  for (const r of radii)
    for (const z of zones)
      test(`level ${level}, radius=${r}, zona=${z} -> ${expected}`, () => {
        assert.equal(decide(level, r, z), expected);
      });
}

test('radius tidak diketahui (null) diperlakukan sebagai "tidak"', () => {
  assert.equal(decide(4, null, false), 'BERSIAP');
  assert.equal(decide(3, null, true), 'BERSIAP');
  assert.equal(decide(3, null, null), 'BERSIAP');
});

test('urutan keparahan naik', () => {
  assert.ok(severity('AMAN') < severity('BERSIAP'));
  assert.ok(severity('BERSIAP') < severity('PINDAHKAN'));
  assert.ok(severity('PINDAHKAN') < severity('TINGGALKAN'));
});
