import http from 'node:http';
import fs from 'node:fs/promises';
import path from 'node:path';
import crypto from 'node:crypto';
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const ROOT_DIR = path.resolve(__dirname, '..');
const DIST_DIR = path.join(ROOT_DIR, 'dist');
const SAVES_DIR = path.join(ROOT_DIR, 'saves');
const EDGE_PROFILE_DIR = path.join(ROOT_DIR, '.desktop-profile');

const SAVE_SLOT_PATTERN = /^[a-zA-Z0-9_-]{1,32}$/;
const SESSION_TOKEN = crypto.randomBytes(24).toString('hex');
const slotWriteQueues = new Map();

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.ico': 'image/x-icon',
  '.woff2': 'font/woff2',
};

function enqueueSlotOp(slotId, op) {
  const prev = slotWriteQueues.get(slotId) ?? Promise.resolve();
  const next = prev.then(op, op);
  const cleanup = next.then(
    () => {
      if (slotWriteQueues.get(slotId) === cleanup) slotWriteQueues.delete(slotId);
    },
    () => {
      if (slotWriteQueues.get(slotId) === cleanup) slotWriteQueues.delete(slotId);
    },
  );
  slotWriteQueues.set(slotId, cleanup);
  return next;
}

async function ensureSavesDir() {
  await fs.mkdir(SAVES_DIR, { recursive: true });
  return SAVES_DIR;
}

function resolveSlotPath(slotId) {
  if (!SAVE_SLOT_PATTERN.test(slotId)) {
    throw new Error('非法存档槽位名称');
  }
  return path.join(SAVES_DIR, `${slotId}.json`);
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    req.on('data', (chunk) => {
      size += chunk.length;
      if (size > 5 * 1024 * 1024) {
        reject(new Error('请求体过大'));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => {
      try {
        const text = Buffer.concat(chunks).toString('utf-8');
        resolve(text ? JSON.parse(text) : {});
      } catch {
        reject(new Error('JSON 格式错误'));
      }
    });
    req.on('error', reject);
  });
}

function sendJson(res, status, data) {
  const body = JSON.stringify(data);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
  });
  res.end(body);
}

function assertToken(req) {
  return req.headers['x-iron-lord-token'] === SESSION_TOKEN;
}

async function handleApi(req, res, urlObj) {
  if (!assertToken(req)) {
    sendJson(res, 403, { ok: false, error: '未授权的本地接口调用' });
    return;
  }

  const pathname = urlObj.pathname;

  if (req.method === 'GET' && pathname === '/api/saves') {
    await ensureSavesDir();
    const entries = await fs.readdir(SAVES_DIR, { withFileTypes: true });
    const results = [];
    for (const entry of entries) {
      if (!entry.isFile() || !entry.name.endsWith('.json')) continue;
      const slotId = entry.name.slice(0, -5);
      if (!SAVE_SLOT_PATTERN.test(slotId)) continue;
      const fullPath = path.join(SAVES_DIR, entry.name);
      try {
        const [raw, stat] = await Promise.all([
          fs.readFile(fullPath, 'utf-8'),
          fs.stat(fullPath),
        ]);
        results.push({ slotId, raw, updatedAt: stat.mtimeMs });
      } catch {
        // skip unreadable
      }
    }
    results.sort((a, b) => b.updatedAt - a.updatedAt);
    sendJson(res, 200, { ok: true, items: results });
    return;
  }

  if (pathname.startsWith('/api/saves/')) {
    const slotId = decodeURIComponent(pathname.slice('/api/saves/'.length));
    let target;
    try {
      target = resolveSlotPath(slotId);
    } catch (err) {
      sendJson(res, 400, { ok: false, error: err instanceof Error ? err.message : '非法槽位' });
      return;
    }

    if (req.method === 'GET') {
      const pending = slotWriteQueues.get(slotId);
      if (pending) await pending.catch(() => undefined);
      try {
        const raw = await fs.readFile(target, 'utf-8');
        sendJson(res, 200, { ok: true, raw });
      } catch {
        sendJson(res, 200, { ok: false, raw: null });
      }
      return;
    }

    if (req.method === 'PUT') {
      await ensureSavesDir();
      const body = await readJsonBody(req);
      const rawJson = typeof body.raw === 'string' ? body.raw : '';
      await enqueueSlotOp(slotId, async () => {
        const tmp = `${target}.${Date.now()}.${Math.random().toString(16).slice(2)}.tmp`;
        await fs.writeFile(tmp, rawJson, 'utf-8');
        await fs.rename(tmp, target);
      });
      sendJson(res, 200, { ok: true });
      return;
    }

    if (req.method === 'DELETE') {
      await ensureSavesDir();
      await enqueueSlotOp(slotId, async () => {
        try {
          await fs.unlink(target);
        } catch {
          // already deleted
        }
      });
      sendJson(res, 200, { ok: true });
      return;
    }
  }

  if (req.method === 'POST' && pathname === '/api/ai/complete') {
    try {
      const payload = await readJsonBody(req);
      const trimmedBase = String(payload.baseUrl || '').trim().replace(/\/+$/, '');
      if (!/^https?:\/\//i.test(trimmedBase)) {
        sendJson(res, 200, { ok: false, error: 'API Base URL 必须以 http:// 或 https:// 开头' });
        return;
      }
      const endpoint = trimmedBase.endsWith('/chat/completions')
        ? trimmedBase
        : `${trimmedBase}/chat/completions`;

      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), 35000);
      try {
        const apiKey = String(payload.apiKey || '').trim();
        const response = await fetch(endpoint, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            ...(apiKey ? { Authorization: `Bearer ${apiKey}` } : {}),
          },
          body: JSON.stringify({
            model: String(payload.model || '').trim(),
            messages: [
              { role: 'system', content: String(payload.systemPrompt || '') },
              { role: 'user', content: String(payload.userPrompt || '') },
            ],
            temperature: typeof payload.temperature === 'number' ? payload.temperature : 0.65,
            max_tokens: typeof payload.maxTokens === 'number' ? payload.maxTokens : 420,
          }),
          signal: controller.signal,
        });
        if (!response.ok) {
          const text = await response.text().catch(() => '');
          sendJson(res, 200, { ok: false, error: `HTTP ${response.status}: ${text.slice(0, 180)}` });
          return;
        }
        const data = await response.json();
        const text = data?.choices?.[0]?.message?.content?.trim();
        if (!text) {
          sendJson(res, 200, { ok: false, error: '接口返回内容为空' });
          return;
        }
        sendJson(res, 200, { ok: true, text });
      } finally {
        clearTimeout(timer);
      }
    } catch (err) {
      const msg = err instanceof Error ? err.message : String(err);
      sendJson(res, 200, { ok: false, error: msg.includes('abort') ? 'AI 接口请求超时（35 秒）' : msg });
    }
    return;
  }

  sendJson(res, 404, { ok: false, error: '未知接口' });
}

function buildInjectedBridgeScript() {
  return `<script>
window.ironLordAPI = {
  isElectron: true,
  listSaves: async () => {
    const r = await fetch('/api/saves', { headers: { 'x-iron-lord-token': '${SESSION_TOKEN}' } });
    const d = await r.json();
    return d.ok ? d.items : [];
  },
  writeSave: async (slotId, raw) => {
    const r = await fetch('/api/saves/' + encodeURIComponent(slotId), {
      method: 'PUT',
      headers: { 'Content-Type': 'application/json', 'x-iron-lord-token': '${SESSION_TOKEN}' },
      body: JSON.stringify({ raw }),
    });
    return r.json();
  },
  readSave: async (slotId) => {
    const r = await fetch('/api/saves/' + encodeURIComponent(slotId), {
      headers: { 'x-iron-lord-token': '${SESSION_TOKEN}' },
    });
    return r.json();
  },
  deleteSave: async (slotId) => {
    const r = await fetch('/api/saves/' + encodeURIComponent(slotId), {
      method: 'DELETE',
      headers: { 'x-iron-lord-token': '${SESSION_TOKEN}' },
    });
    return r.json();
  },
  completeAi: async (payload) => {
    const r = await fetch('/api/ai/complete', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-iron-lord-token': '${SESSION_TOKEN}' },
      body: JSON.stringify(payload),
    });
    return r.json();
  },
};
</script>`;
}

async function handleStatic(req, res, urlObj) {
  let relPath = decodeURIComponent(urlObj.pathname);
  if (relPath === '/' || relPath === '') relPath = '/index.html';
  const safePath = path.resolve(DIST_DIR, `.${relPath}`);
  if (!safePath.startsWith(DIST_DIR)) {
    res.writeHead(403);
    res.end('Forbidden');
    return;
  }

  try {
    const ext = path.extname(safePath).toLowerCase();
    const contentType = MIME_TYPES[ext] || 'application/octet-stream';
    if (ext === '.html') {
      let html = await fs.readFile(safePath, 'utf-8');
      html = html.replace('</head>', `${buildInjectedBridgeScript()}\n</head>`);
      res.writeHead(200, { 'Content-Type': contentType, 'Cache-Control': 'no-store' });
      res.end(html);
      return;
    }
    const buf = await fs.readFile(safePath);
    res.writeHead(200, { 'Content-Type': contentType });
    res.end(buf);
  } catch {
    res.writeHead(404);
    res.end('Not Found');
  }
}

async function findDesktopBrowser() {
  const candidates = [
    'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe',
    'C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe',
    'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    'C:\\Program Files (x86)\\Google\\Chrome\\Application\\chrome.exe',
  ];
  for (const exe of candidates) {
    try {
      await fs.access(exe);
      return exe;
    } catch {
      // continue
    }
  }
  return null;
}

const server = http.createServer((req, res) => {
  const urlObj = new URL(req.url || '/', 'http://127.0.0.1');
  if (urlObj.pathname.startsWith('/api/')) {
    void handleApi(req, res, urlObj).catch((err) => {
      sendJson(res, 500, { ok: false, error: err instanceof Error ? err.message : String(err) });
    });
    return;
  }
  void handleStatic(req, res, urlObj);
});

const isSelfTest = process.argv.includes('--self-test');

server.listen(0, '127.0.0.1', async () => {
  const addr = server.address();
  const port = typeof addr === 'object' && addr ? addr.port : 0;
  const appUrl = `http://127.0.0.1:${port}/`;

  if (isSelfTest) {
    console.log(`SELF_TEST_URL=${appUrl}`);
    const r = await fetch(appUrl);
    const html = await r.text();
    console.log(`SELF_TEST_HTML_OK=${r.ok && html.includes('window.ironLordAPI')}`);
    server.close();
    process.exit(r.ok && html.includes('window.ironLordAPI') ? 0 : 1);
  }

  await fs.mkdir(EDGE_PROFILE_DIR, { recursive: true });
  const browserExe = await findDesktopBrowser();
  if (browserExe) {
    const child = spawn(
      browserExe,
      [
        `--app=${appUrl}`,
        '--window-size=1360,860',
        `--user-data-dir=${EDGE_PROFILE_DIR}`,
        '--no-first-run',
        '--no-default-browser-check',
        '--disable-extensions',
      ],
      { stdio: 'ignore', detached: false },
    );
    child.on('exit', () => {
      server.close();
      process.exit(0);
    });
  } else {
    spawn('cmd.exe', ['/c', 'start', '', appUrl], { stdio: 'ignore', detached: true }).unref();
  }
});
