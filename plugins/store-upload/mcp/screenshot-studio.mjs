#!/usr/bin/env node
// Screenshot Studio MCP server (stdio, no dependencies, Node >= 22).
// Drives ICoreSoft Screenshot Studio (https://icoresoft.org/apps/screenshot-studio) in a
// headless Chrome through its window.icoreStudio API, and writes store-ready PNGs straight into
// a repo's store/ folders (the layout listing_push.sh uploads).
//
// Tools: studio_describe, studio_init, studio_render, studio_preview.
// Env: STUDIO_URL (default the live site), CHROME_PATH (default: Chrome/Chromium/Edge found on disk).
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import readline from 'node:readline';

const SERVER = { name: 'screenshot-studio', version: '1.0.0' };
const DEFAULT_URL = process.env.STUDIO_URL || 'https://icoresoft.org/apps/screenshot-studio';
const log = (...a) => process.stderr.write(`[studio] ${a.join(' ')}\n`);

// ---------- Chrome over CDP ----------
function findChrome() {
  const cands = [
    process.env.CHROME_PATH,
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    '/Applications/Chromium.app/Contents/MacOS/Chromium',
    '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge',
    '/usr/bin/google-chrome', '/usr/bin/google-chrome-stable', '/usr/bin/chromium', '/usr/bin/chromium-browser',
    'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    'C:\\Program Files (x86)\\Google\\Chrome\\Application\\chrome.exe',
  ].filter(Boolean);
  const hit = cands.find((c) => fs.existsSync(c));
  if (!hit) throw new Error('Chrome/Chromium not found: install Google Chrome or set CHROME_PATH');
  return hit;
}

class Browser {
  static async launch() {
    const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'studio-mcp-'));
    const proc = spawn(findChrome(), [
      '--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profile}`,
      '--no-first-run', '--no-default-browser-check', '--disable-gpu', '--hide-scrollbars',
      '--window-size=1440,1000', '--force-device-scale-factor=1', 'about:blank',
    ], { stdio: ['ignore', 'ignore', 'pipe'] });
    const wsUrl = await new Promise((resolve, reject) => {
      let buf = '';
      const t = setTimeout(() => reject(new Error('Chrome did not start in 30 s')), 30000);
      proc.stderr.on('data', (d) => {
        buf += d;
        const m = buf.match(/DevTools listening on (ws:\/\/\S+)/);
        if (m) { clearTimeout(t); resolve(m[1]); }
      });
      proc.on('exit', (code) => { clearTimeout(t); reject(new Error(`Chrome exited (${code}): ${buf.slice(-300)}`)); });
    });
    const b = new Browser(proc, profile, new WebSocket(wsUrl));
    await new Promise((res, rej) => { b.ws.onopen = res; b.ws.onerror = () => rej(new Error('CDP connect failed')); });
    return b;
  }
  constructor(proc, profile, ws) {
    Object.assign(this, { proc, profile, ws, id: 0, pending: new Map() });
    ws.onmessage = (ev) => {
      const msg = JSON.parse(ev.data);
      const p = msg.id && this.pending.get(msg.id);
      if (!p) return;
      this.pending.delete(msg.id);
      msg.error ? p.reject(new Error(msg.error.message)) : p.resolve(msg.result);
    };
  }
  send(method, params = {}, sessionId) {
    const id = ++this.id;
    this.ws.send(JSON.stringify({ id, method, params, ...(sessionId ? { sessionId } : {}) }));
    return new Promise((resolve, reject) => this.pending.set(id, { resolve, reject }));
  }
  async open(url) {
    const { targetId } = await this.send('Target.createTarget', { url });
    const { sessionId } = await this.send('Target.attachToTarget', { targetId, flatten: true });
    return {
      eval: async (expression, timeoutMs = 180000) => {
        const r = await Promise.race([
          this.send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true }, sessionId),
          new Promise((_, rej) => setTimeout(() => rej(new Error(`page did not answer in ${timeoutMs / 1000}s`)), timeoutMs)),
        ]);
        if (r.exceptionDetails) {
          throw new Error(r.exceptionDetails.exception?.description?.split('\n')[0] || r.exceptionDetails.text);
        }
        return r.result.value;
      },
    };
  }
  async close() {
    // Cleanup never fails a tool call: the work is already written. Chrome keeps writing its
    // profile until it has exited, so wait for the exit before removing the folder.
    try { this.ws.close(); } catch { /* ignore */ }
    const exited = this.proc.exitCode !== null ? Promise.resolve()
      : new Promise((r) => { this.proc.once('exit', r); setTimeout(r, 5000); });
    try { this.proc.kill('SIGKILL'); } catch { /* ignore */ }
    await exited;
    try { fs.rmSync(this.profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 }); }
    catch (e) { log('could not remove temp profile', this.profile, e.code || e.message); }
  }
}

async function withStudio(url, fn) {
  const browser = await Browser.launch();
  try {
    const page = await browser.open(url);
    const deadline = Date.now() + 20000;
    let version = null;
    while (Date.now() < deadline) {
      version = await page.eval('window.icoreStudio ? window.icoreStudio.version : null', 10000).catch(() => null);
      if (version) break;
      await new Promise((r) => setTimeout(r, 500));
    }
    if (!version) {
      throw new Error(`${url} has no window.icoreStudio automation API (site not deployed with it yet, or wrong URL; set STUDIO_URL)`);
    }
    return await fn(page);
  } finally {
    await browser.close();
  }
}

// ---------- store layout ----------
const PRESET_OUT = {
  // preset id -> where it goes and the file suffix (iOS keeps one folder per locale, so the suffix tells sizes apart)
  'ios-iphone-69': { store: 'ios', tag: 'iphone69', raw: 'iphone' },
  'ios-iphone-65': { store: 'ios', tag: 'iphone65', raw: 'iphone' },
  'ios-iphone-63': { store: 'ios', tag: 'iphone63', raw: 'iphone' },
  'ios-iphone-61': { store: 'ios', tag: 'iphone61', raw: 'iphone' },
  'ios-iphone-55': { store: 'ios', tag: 'iphone55', raw: 'iphone' },
  'ios-ipad-13': { store: 'ios', tag: 'ipad13', raw: 'ipad' },
  'ios-ipad-129': { store: 'ios', tag: 'ipad129', raw: 'ipad' },
  'android-phone': { store: 'android', dir: 'phoneScreenshots', raw: 'android' },
  'android-tablet-7': { store: 'android', dir: 'sevenInchScreenshots', raw: 'android' },
  'android-tablet-10': { store: 'android', dir: 'tenInchScreenshots', raw: 'android' },
};

const STARTER = {
  studio_url: DEFAULT_URL,
  brand_color: '#0F5C4D',
  style: {
    templateId: 'hero-text-top',
    variant: 'cycle',
    background: { type: 'gradient', value: 'linear-gradient(160deg, #0F5C4D 0%, #0A3A31 100%)' },
    textColor: '#FFFFFF',
    deviceFrameStyle: 'dark',
    showNotch: true,
  },
  locales: {
    ar: { play: 'ar', apple: 'ar-SA', dir: 'rtl' },
    'en-US': { play: 'en-US', apple: 'en-US', dir: 'ltr' },
  },
  presets: ['ios-iphone-69', 'android-phone'],
  screens: [
    { raw: '01_home', title: { ar: 'عنوان قصير يقول الفائدة', 'en-US': 'Short benefit headline' }, subtitle: { ar: '', 'en-US': '' } },
  ],
};

function walk(dir) {
  if (!fs.existsSync(dir)) return [];
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
    const p = path.join(dir, e.name);
    return e.isDirectory() ? walk(p) : [p];
  });
}

function findRaw(repo, kind, locale, name) {
  const plat = kind === 'android' ? 'android' : 'ios';
  for (const loc of [locale, 'default']) {
    let hits = walk(path.join(repo, 'store', 'raw', plat, loc)).filter((f) => path.basename(f) === `${name}.png`);
    if (kind === 'ipad') hits = hits.filter((h) => h.toLowerCase().includes('ipad'));
    if (kind === 'iphone') hits = hits.filter((h) => !h.toLowerCase().includes('ipad'));
    if (hits.length) return hits.sort((a, b) => fs.statSync(b).mtimeMs - fs.statSync(a).mtimeMs)[0];
  }
  return null;
}

const dataUrl = (file) => `data:image/${/\.jpe?g$/i.test(file) ? 'jpeg' : 'png'};base64,${fs.readFileSync(file).toString('base64')}`;
const pick = (v, loc) => (v && typeof v === 'object' && !Array.isArray(v) ? (v[loc] ?? '') : (v ?? ''));

// ---------- tools ----------
async function studioDescribe({ studio_url } = {}) {
  const d = await withStudio(studio_url || DEFAULT_URL, (page) => page.eval('window.icoreStudio.describe()'));
  return JSON.stringify(d, null, 2);
}

function studioInit({ repo }) {
  if (!repo || !fs.existsSync(repo)) throw new Error('repo: path to the app repository');
  const p = path.join(repo, 'store', 'studio.json');
  if (fs.existsSync(p)) throw new Error(`${p} exists — edit it instead`);
  fs.mkdirSync(path.dirname(p), { recursive: true });
  fs.writeFileSync(p, JSON.stringify(STARTER, null, 2) + '\n');
  return `wrote ${p}: set brand colors, template, headlines per locale and the raw capture names`;
}

async function studioRender({ repo, only, dry_run }) {
  if (!repo || !fs.existsSync(repo)) throw new Error('repo: path to the app repository');
  const cfgPath = path.join(repo, 'store', 'studio.json');
  if (!fs.existsSync(cfgPath)) throw new Error(`no ${cfgPath} — call studio_init first`);
  const cfg = JSON.parse(fs.readFileSync(cfgPath, 'utf8'));
  const style = cfg.style || {};
  const screens = (cfg.screens || []).filter((s) => !only || s.raw === only);
  if (!screens.length) throw new Error(only ? `no screen named ${only}` : 'screens is empty');

  // Plan every output first, so a missing capture is reported before anything renders.
  const jobs = []; const warnings = [];
  for (const [loc, lm] of Object.entries(cfg.locales || {})) {
    for (const presetId of cfg.presets || []) {
      const out = PRESET_OUT[presetId];
      if (!out) throw new Error(`preset ${presetId} has no store folder; use one of ${Object.keys(PRESET_OUT).join(', ')}`);
      screens.forEach((sc, i) => {
        const names = [sc.raw, ...(sc.extra_raw || [])];
        const files = names.map((n) => {
          let f = findRaw(repo, out.raw, loc, n);
          if (!f && out.raw === 'android') {
            f = findRaw(repo, 'iphone', loc, n);
            if (f) warnings.push(`${n}: no Android capture, using the iPhone one for ${presetId}`);
          }
          return f;
        });
        if (files.some((f) => !f)) { warnings.push(`${sc.raw}: no ${out.raw} capture for ${loc} — skipped ${presetId}`); return; }
        const base = /^\d\d/.test(sc.raw) ? sc.raw : `${String(i + 1).padStart(2, '0')}_${sc.raw}`;
        const dest = out.store === 'ios'
          ? path.join(repo, 'store', 'ios', 'screenshots', lm.apple || loc, `${base}_${out.tag}.png`)
          : path.join(repo, 'store', 'android', lm.play || loc, 'images', out.dir, `${base}.png`);
        const variant = sc.variantIndex ?? (style.variant === 'cycle' ? i : (style.variantIndex ?? 0));
        jobs.push({
          dest, presetId, files, seriesIndex: i, seriesTotal: screens.length,
          slide: {
            templateId: sc.templateId || style.templateId || 'hero-text-top',
            variantIndex: variant,
            title: pick(sc.title, loc),
            subtitle: pick(sc.subtitle, loc),
            featureTexts: pick(sc.featureTexts, loc) || [],
            background: sc.background || style.background,
            textColor: sc.textColor || style.textColor || '#ffffff',
            deviceFrameStyle: sc.deviceFrameStyle || style.deviceFrameStyle || 'dark',
            showNotch: (sc.showNotch ?? style.showNotch) !== false,
            direction: lm.dir || 'ltr',
          },
        });
      });
    }
  }
  const rel = (p) => path.relative(repo, p);
  if (dry_run) return [...warnings.map((w) => `WARN: ${w}`), ...jobs.map((j) => `PLAN: ${rel(j.dest)}  ← ${j.files.map(rel).join(' + ')}  [${j.slide.templateId}]`)].join('\n');
  if (!jobs.length) throw new Error(`nothing to render:\n${warnings.join('\n')}`);

  const lines = warnings.map((w) => `WARN: ${w}`);
  let failed = 0;
  await withStudio(cfg.studio_url || DEFAULT_URL, async (page) => {
    const ids = new Map(); // raw file -> studio image id
    const idFor = async (file) => {
      if (!ids.has(file)) ids.set(file, (await page.eval(`window.icoreStudio.addImage(${JSON.stringify(dataUrl(file))})`)).id);
      return ids.get(file);
    };
    for (const j of jobs) {
      try {
        const imageIds = [];
        for (const f of j.files) imageIds.push(await idFor(f));
        if (j.slide.background?.type === 'image' && j.slide.background.path) {
          j.slide.background = { ...j.slide.background, imageId: await idFor(path.resolve(repo, j.slide.background.path)) };
        }
        const r = await page.eval(`window.icoreStudio.renderSlide(${JSON.stringify({
          preset: j.presetId, slide: j.slide, imageIds, brandColor: cfg.brand_color,
          seriesIndex: j.seriesIndex, seriesTotal: j.seriesTotal,
        })})`);
        fs.mkdirSync(path.dirname(j.dest), { recursive: true });
        fs.writeFileSync(j.dest, Buffer.from(r.base64, 'base64'));
        lines.push(`OK: ${rel(j.dest)} ${r.width}x${r.height}`);
      } catch (e) {
        failed += 1;
        lines.push(`BLOCK: ${rel(j.dest)}: ${e.message}`);
      }
    }
    await page.eval('window.icoreStudio.release()').catch(() => {});
  });
  lines.push(`INFO: ${jobs.length - failed} rendered, ${failed} failed — next: check_images.py ${path.join(repo, 'store')}`);
  if (failed) throw new Error(lines.join('\n'));
  return lines.join('\n');
}

async function studioPreview({ images, out, preset = 'ios-iphone-69', templateId = 'hero-text-top', variantIndex = 0,
  title = '', subtitle = '', featureTexts = [], direction = 'ltr', background, textColor = '#ffffff',
  deviceFrameStyle = 'dark', brand_color = '#67e6c2', studio_url }) {
  if (!Array.isArray(images) || !images.length) throw new Error('images: one or more absolute PNG/JPEG paths');
  if (!out) throw new Error('out: absolute path of the PNG to write');
  images.forEach((f) => { if (!fs.existsSync(f)) throw new Error(`no such image ${f}`); });
  return withStudio(studio_url || DEFAULT_URL, async (page) => {
    const imageIds = [];
    for (const f of images) imageIds.push((await page.eval(`window.icoreStudio.addImage(${JSON.stringify(dataUrl(f))})`)).id);
    const slide = { templateId, variantIndex, title, subtitle, featureTexts, direction, textColor, deviceFrameStyle, ...(background ? { background } : {}) };
    const r = await page.eval(`window.icoreStudio.renderSlide(${JSON.stringify({ preset, slide, imageIds, brandColor: brand_color })})`);
    await page.eval('window.icoreStudio.release()').catch(() => {});
    fs.mkdirSync(path.dirname(out), { recursive: true });
    fs.writeFileSync(out, Buffer.from(r.base64, 'base64'));
    return `OK: ${out} ${r.width}x${r.height} — open it to look at the result`;
  });
}

const TOOLS = [
  {
    name: 'studio_describe',
    description: 'List Screenshot Studio templates (ids, how many screenshots each needs, variants), export presets (store sizes) and frame styles. Call before choosing a template.',
    inputSchema: { type: 'object', properties: { studio_url: { type: 'string', description: 'Override the Studio URL (default the live site or STUDIO_URL).' } } },
    run: studioDescribe,
  },
  {
    name: 'studio_init',
    description: 'Write a starter <repo>/store/studio.json (brand color, template, background, locales with Play/Apple codes and text direction, presets, screens with per-locale headlines).',
    inputSchema: { type: 'object', required: ['repo'], properties: { repo: { type: 'string', description: 'Absolute path of the app repository.' } } },
    run: studioInit,
  },
  {
    name: 'studio_render',
    description: 'Render every screen x locale x preset in <repo>/store/studio.json with Screenshot Studio, from the raw captures in <repo>/store/raw (screenshot_snap.sh / screenshot_auto.sh), into store/ios/screenshots/<apple-locale>/ and store/android/<play-locale>/images/<phone|7"|10">Screenshots/. dry_run lists what would be written and which captures are missing.',
    inputSchema: {
      type: 'object', required: ['repo'],
      properties: {
        repo: { type: 'string', description: 'Absolute path of the app repository.' },
        only: { type: 'string', description: 'Render only this screen (its raw name, e.g. 01_home).' },
        dry_run: { type: 'boolean', description: 'Plan only, render nothing.' },
      },
    },
    run: studioRender,
  },
  {
    name: 'studio_preview',
    description: 'Render one slide from image files with any template/preset/headline and write it to out. Use to try templates and colors before filling studio.json.',
    inputSchema: {
      type: 'object', required: ['images', 'out'],
      properties: {
        images: { type: 'array', items: { type: 'string' }, description: 'Absolute paths; as many as the template needs.' },
        out: { type: 'string', description: 'Absolute path of the PNG to write.' },
        preset: { type: 'string', description: 'Preset id, e.g. ios-iphone-69, ios-ipad-13, android-phone.' },
        templateId: { type: 'string' }, variantIndex: { type: 'integer' },
        title: { type: 'string' }, subtitle: { type: 'string' },
        featureTexts: { type: 'array', items: { type: 'string' } },
        direction: { type: 'string', enum: ['ltr', 'rtl'] },
        background: { type: 'object', description: '{type:"solid"|"gradient", value:"css"}' },
        textColor: { type: 'string' }, deviceFrameStyle: { type: 'string', enum: ['none', 'light', 'dark', 'clay', 'glass'] },
        brand_color: { type: 'string' }, studio_url: { type: 'string' },
      },
    },
    run: studioPreview,
  },
];

// ---------- MCP stdio (JSON-RPC 2.0, one message per line) ----------
const reply = (id, result) => process.stdout.write(JSON.stringify({ jsonrpc: '2.0', id, result }) + '\n');
const fail = (id, code, message) => process.stdout.write(JSON.stringify({ jsonrpc: '2.0', id, error: { code, message } }) + '\n');

readline.createInterface({ input: process.stdin }).on('line', async (line) => {
  if (!line.trim()) return;
  let msg;
  try { msg = JSON.parse(line); } catch { return fail(null, -32700, 'parse error'); }
  const { id, method, params } = msg;
  if (id === undefined) return; // notifications
  try {
    if (method === 'initialize') {
      return reply(id, {
        protocolVersion: params?.protocolVersion || '2025-06-18',
        capabilities: { tools: {} },
        serverInfo: SERVER,
        instructions: 'Store screenshots through ICoreSoft Screenshot Studio. Captures come from store/raw (store-upload skill); studio_render writes the framed PNGs into the store folders listing_push.sh uploads.',
      });
    }
    if (method === 'ping') return reply(id, {});
    if (method === 'tools/list') return reply(id, { tools: TOOLS.map(({ run, ...t }) => t) });
    if (method === 'tools/call') {
      const tool = TOOLS.find((t) => t.name === params?.name);
      if (!tool) return fail(id, -32602, `unknown tool ${params?.name}`);
      try {
        const text = await tool.run(params.arguments || {});
        return reply(id, { content: [{ type: 'text', text }] });
      } catch (e) {
        log(tool.name, 'failed:', e.message);
        return reply(id, { content: [{ type: 'text', text: `ERROR: ${e.message}` }], isError: true });
      }
    }
    return fail(id, -32601, `method not found: ${method}`);
  } catch (e) {
    return fail(id, -32603, e.message);
  }
});
