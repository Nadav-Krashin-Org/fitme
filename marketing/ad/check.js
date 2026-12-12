'use strict';
// Checks the rendered ad against what Instagram (Meta) and the brief require, and fails loudly if not:
//  - each mp4's size, frame rate, frame count, duration, codecs, pixel format and sound;
//  - no mp4 has an edit list (Meta rejects them), and the index sits at the front (+faststart);
//  - at every frame of both openings and the 6 s cut, every visible [data-safe] element (words, the logo,
//    and the point of each app beat while the phone shows it) lies wholly inside the safe area, no two
//    visible words overlap, and no picture covers a word.
//  - nothing else enters the clear space Apple asks for around its App Store badge (a quarter of its height).
// The safe-area test first proves it can fail: it moves a headline out, puts two lines onto each other,
// slides a cut-out over a headline and moves the trademark line into the badge's clear space, and expects
// each to be caught.
const fs = require('fs');
const path = require('path');
const { execFileSync, spawnSync } = require('child_process');
const { openAd, SCALE, OUT } = require('./lib');

const failures = [];
const fail = msg => failures.push(msg);

const VIDEOS = [
  { file: 'fitforme-ad-a.mp4', frames: 450, seconds: 15 },
  { file: 'fitforme-ad-b.mp4', frames: 450, seconds: 15 },
  { file: 'fitforme-ad-6s.mp4', frames: 180, seconds: 6 },
];
const WIDTH = Math.round(1080 * SCALE);
const HEIGHT = Math.round(1920 * SCALE);

function probe(file) {
  const json = execFileSync('ffprobe', ['-v', 'error', '-count_frames', '-show_format', '-show_streams',
    '-of', 'json', file], { encoding: 'utf8' });
  return JSON.parse(json);
}

// Walks the MP4 box tree and returns every box path, e.g. "moov/trak/edts/elst". A box whose size is
// impossible throws, rather than the walk stopping quietly and missing what follows.
function boxPaths(buf) {
  const CONTAINERS = new Set(['moov', 'trak', 'edts', 'mdia', 'minf', 'stbl', 'dinf', 'udta', 'mvex', 'moof', 'traf', 'meta']);
  const out = [];
  function walk(start, end, prefix) {
    let p = start;
    while (p < end) {
      if (p + 8 > end) throw new Error(`truncated box header at byte ${p} in ${prefix || 'the file'}`);
      let size = buf.readUInt32BE(p);
      const type = buf.toString('latin1', p + 4, p + 8);
      let header = 8;
      if (size === 1) {
        if (p + 16 > end) throw new Error(`truncated 64-bit box size at byte ${p}`);
        size = Number(buf.readBigUInt64BE(p + 8));
        header = 16;
      }
      if (size === 0) size = end - p;
      if (size < header || p + size > end) throw new Error(`malformed box "${type}" at byte ${p}: size ${size} runs past its parent`);
      const name = prefix ? `${prefix}/${type}` : type;
      out.push(name);
      // "meta" is a full box: four bytes of version and flags before its children.
      if (CONTAINERS.has(type)) walk(p + header + (type === 'meta' ? 4 : 0), p + size, name);
      p += size;
    }
  }
  walk(0, buf.length, '');
  return out;
}

// A second, blunt look for an edit list: any "edts" or "elst" type code anywhere in the moov box, even
// inside a box the walker doesn't open.
function rawEditListHits(buf) {
  const hits = [];
  let p = 0;
  while (p + 8 <= buf.length) {
    const size = buf.readUInt32BE(p);
    const type = buf.toString('latin1', p + 4, p + 8);
    if (type === 'moov') {
      const moov = buf.subarray(p, p + size);
      for (const code of ['edts', 'elst']) if (moov.indexOf(code, 0, 'latin1') >= 0) hits.push(code);
    }
    if (size < 8) break;
    p += size;
  }
  return hits;
}

// A number ffprobe left out, or one that isn't finite, is a failure, never a pass.
function num(value, what) {
  const n = Number(value);
  if (value === undefined || value === null || value === '' || !Number.isFinite(n)) {
    fail(`${what} is missing or not a number (${value})`);
    return NaN;
  }
  return n;
}

function checkVideo({ file, frames, seconds }) {
  const full = path.join(OUT, file);
  if (!fs.existsSync(full)) { fail(`${file}: missing; run npm run render.`); return; }
  const info = probe(full);
  const v = info.streams.filter(s => s.codec_type === 'video');
  const a = info.streams.filter(s => s.codec_type === 'audio');
  const tag = `${file}:`;
  if (v.length !== 1) fail(`${tag} expected one video stream, found ${v.length}`);
  if (a.length !== 1) fail(`${tag} expected one audio stream, found ${a.length}`);
  if (v.length === 1) {
    const s = v[0];
    if (s.codec_name !== 'h264') fail(`${tag} video codec is ${s.codec_name}, expected h264`);
    if (s.width !== WIDTH || s.height !== HEIGHT) fail(`${tag} size is ${s.width}x${s.height}, expected ${WIDTH}x${HEIGHT}`);
    if (s.pix_fmt !== 'yuv420p') fail(`${tag} pixel format is ${s.pix_fmt}, expected yuv420p`);
    if (s.r_frame_rate !== '30/1' || s.avg_frame_rate !== '30/1') {
      fail(`${tag} frame rate is ${s.r_frame_rate} (average ${s.avg_frame_rate}), expected a constant 30/1`);
    }
    const decoded = num(s.nb_read_frames, `${tag} decoded frame count`);
    if (!Number.isNaN(decoded) && decoded !== frames) fail(`${tag} decodes to ${decoded} frames, expected ${frames}`);
    const vd = num(s.duration, `${tag} video duration`);
    if (!Number.isNaN(vd) && Math.abs(vd - seconds) > 0.0005) fail(`${tag} video lasts ${vd} s, expected ${seconds.toFixed(3)}`);
    const level = num(s.level, `${tag} H.264 level`);
    const wantLevel = SCALE > 1 ? 51 : 42;
    if (!Number.isNaN(level) && level !== wantLevel) fail(`${tag} H.264 level is ${level / 10}, expected ${wantLevel / 10}`);
  }
  if (a.length === 1) {
    const s = a[0];
    if (s.codec_name !== 'aac') fail(`${tag} audio codec is ${s.codec_name}, expected aac`);
    const sr = num(s.sample_rate, `${tag} audio sample rate`);
    if (!Number.isNaN(sr) && sr !== 48000) fail(`${tag} audio is ${sr} Hz, expected 48000`);
    if (s.channels !== 2) fail(`${tag} audio has ${s.channels} channels, expected 2 (stereo)`);
    const kbps = num(s.bit_rate, `${tag} audio bit rate`) / 1000;
    if (!Number.isNaN(kbps) && !(kbps > 172 && kbps < 212)) fail(`${tag} audio bit rate is ${kbps.toFixed(0)} kb/s, expected about 192`);
    const ad = num(s.duration, `${tag} audio duration`);
    if (!Number.isNaN(ad) && ad > seconds + 0.0005) fail(`${tag} audio lasts ${ad} s, longer than the video`);
    if (!Number.isNaN(ad) && ad < seconds - 0.05) fail(`${tag} audio lasts ${ad} s, more than 0.05 s short of the video`);
  }
  const dur = num(info.format.duration, `${tag} file duration`);
  if (!Number.isNaN(dur) && Math.abs(dur - seconds) > 0.0005) fail(`${tag} file lasts ${dur} s, expected exactly ${seconds.toFixed(3)}`);

  // Presentation times: a regular 1/30 s grid starting at 0, frame by frame, not just the declared rates.
  const pts = execFileSync('ffprobe', ['-v', 'error', '-select_streams', 'v:0', '-show_entries', 'frame=pts_time',
    '-of', 'csv=p=0', full], { encoding: 'utf8' }).split('\n').map(l => l.trim()).filter(Boolean)
    // The first frame's line can carry an empty side-data column after the time.
    .map(l => l.split(',')[0]);
  if (pts.length !== frames) fail(`${tag} ffprobe lists ${pts.length} video frame times, expected ${frames}`);
  const offGrid = pts.map((t, i) => [i, Number(t)]).filter(([i, t]) => !Number.isFinite(t) || Math.abs(t - i / 30) > 0.0001);
  if (offGrid.length) {
    const [i, t] = offGrid[0];
    fail(`${tag} ${offGrid.length} frame(s) off the 1/30 s grid; the first is frame ${i} at ${t} s, expected ${(i / 30).toFixed(6)}`);
  }

  // Both streams decode with no errors at all.
  const decode = spawnSync('ffmpeg', ['-v', 'error', '-i', full, '-map', '0', '-f', 'null', '-'], { encoding: 'utf8' });
  if (decode.status !== 0 || decode.stderr.trim()) {
    fail(`${tag} does not decode cleanly (exit ${decode.status}): ${decode.stderr.trim().split('\n')[0] || 'no message'}`);
  }

  const buf = fs.readFileSync(full);
  let boxes;
  try {
    boxes = boxPaths(buf);
  } catch (e) {
    fail(`${tag} ${e.message}`);
    return null;
  }
  const edits = boxes.filter(b => /(^|\/)(edts|elst)$/.test(b));
  if (edits.length) fail(`${tag} has an edit list (${edits.join(', ')}); Meta rejects these`);
  const raw = rawEditListHits(buf);
  if (raw.length) fail(`${tag} has "${raw.join('", "')}" inside its moov box; Meta rejects edit lists`);
  const top = boxes.filter(b => !b.includes('/'));
  if (top.indexOf('moov') < 0 || top.indexOf('moov') > top.indexOf('mdat')) fail(`${tag} moov is not before mdat (no +faststart)`);
  return { boxes: top.join(' '), duration: dur };
}

async function checkSafeArea() {
  const { browser, page } = await openAd();
  try {
    // Prove the test can fail before trusting a pass.
    const proof = await page.evaluate(() => {
      const r = {};
      window.renderFrame(30, 'a');
      const h = document.getElementById('h1a');
      h.style.left = '30px';
      r.outside = window.safeProblems();
      h.style.left = '';
      window.renderFrame(449, 'a');
      const tag = document.getElementById('endTagLine');
      const before = tag.style.top;
      tag.style.top = '660px';
      r.overlap = window.safeProblems();
      tag.style.top = before;
      window.renderFrame(5, 'a');
      document.getElementById('tee').style.top = '300px';
      r.covered = window.safeProblems();
      window.renderFrame(449, 'a');
      const legal = document.getElementById('endLegalLine');
      const legalTop = legal.style.top;
      legal.style.top = '1110px';
      r.clear = window.safeProblems();
      legal.style.top = legalTop;
      window.renderFrame(5, 'a');
      r.clean = window.safeProblems();
      return r;
    });
    const expect = (list, text, label) => {
      const hit = list.find(p => p.includes(text));
      if (hit) console.log(`Self-test: ${label}: caught (${hit}).`);
      else fail(`Self-test: ${label}: NOT caught (expected a problem containing ${text}); the check is broken.`);
    };
    expect(proof.outside, '"h1a" leaves the safe area', 'a headline moved out of the safe area');
    expect(proof.overlap, '"endName" overlaps "endTag"', 'two end-card lines put on each other');
    expect(proof.covered, '"h1a" is covered by picture "tee"', 'the tee slid over the headline');
    expect(proof.clear, '"endLegal" is inside the clear space of "badge"', 'the trademark line moved into the badge\'s clear space');
    if (proof.clean.length) fail(`Self-test: the page did not return to a clean state: ${proof.clean.join('; ')}`);

    const { TOTAL, SHORT_TOTAL } = await page.evaluate(() => window.TIMELINE);
    let checked = 0;
    for (const [variant, total] of [['a', TOTAL], ['b', TOTAL], ['short', SHORT_TOTAL]]) {
      const problems = await page.evaluate((v, n) => {
        const out = [];
        for (let f = 0; f < n; f++) {
          window.renderOutputFrame(v, f);
          for (const p of window.safeProblems()) out.push(`${v} frame ${f}: ${p}`);
        }
        return out;
      }, variant, total);
      checked += total;
      for (const p of problems) fail(`Safe area, ${p}`);
    }
    console.log(`Safe area: checked all ${checked} frames of A, B and the 6 s cut.`);
  } finally {
    await browser.close();
  }
}

async function main() {
  for (const v of VIDEOS) {
    const r = checkVideo(v);
    if (r) console.log(`${v.file}: ${r.duration.toFixed(3)} s; top-level boxes: ${r.boxes}`);
  }
  await checkSafeArea();
  if (failures.length) {
    console.error(`\nFAILED (${failures.length}):`);
    for (const f of failures) console.error('  - ' + f);
    process.exit(1);
  }
  console.log('\nAll checks passed.');
}

main().catch(e => { console.error(e.message || e); process.exit(1); });
