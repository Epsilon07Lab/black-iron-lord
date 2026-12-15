import { app, BrowserWindow, ipcMain, type IpcMainInvokeEvent } from 'electron';
import path from 'node:path';
import fs from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

interface AiRequestPayload {
  baseUrl: string;
  apiKey: string;
  model: string;
  systemPrompt: string;
  userPrompt: string;
  temperature?: number;
  maxTokens?: number;
}

interface AiResponsePayload {
  ok: boolean;
  text?: string;
  error?: string;
}

const SAVE_SLOT_PATTERN = /^[a-zA-Z0-9_-]{1,32}$/;
const DIST_INDEX_PATH = path.resolve(__dirname, '..', 'dist', 'index.html');
const slotWriteQueues = new Map<string, Promise<void>>();

function normalizeFsPath(p: string): string {
  const resolved = path.resolve(p);
  return process.platform === 'win32' ? resolved.toLowerCase() : resolved;
}

function isAllowedAppUrl(rawUrl: string): boolean {
  const devUrl = process.env.VITE_DEV_SERVER_URL;
  if (devUrl) {
    try {
      return new URL(rawUrl).origin === new URL(devUrl).origin;
    } catch {
      return false;
    }
  }
  try {
    const parsed = new URL(rawUrl);
    if (parsed.protocol !== 'file:') return false;
    return normalizeFsPath(fileURLToPath(parsed)) === normalizeFsPath(DIST_INDEX_PATH);
  } catch {
    return false;
  }
}

function assertTrustedSender(event: IpcMainInvokeEvent): void {
  const frame = event.senderFrame;
  if (!frame || frame !== event.sender.mainFrame || !isAllowedAppUrl(frame.url)) {
    throw new Error('拒绝来自非受信来源的 IPC 调用');
  }
}

function enqueueSlotOp<T>(slotId: string, op: () => Promise<T>): Promise<T> {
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

function getSavesDir(): string {
  return path.join(app.getPath('userData'), 'saves');
}

async function ensureSavesDir(): Promise<string> {
  const dir = getSavesDir();
  await fs.mkdir(dir, { recursive: true });
  return dir;
}

function resolveSlotPath(dir: string, slotId: string): string {
  if (!SAVE_SLOT_PATTERN.test(slotId)) {
    throw new Error('非法存档槽位名称');
  }
  return path.join(dir, `${slotId}.json`);
}

function createWindow(): void {
  const win = new BrowserWindow({
    width: 1360,
    height: 860,
    minWidth: 1120,
    minHeight: 720,
    title: '黑铁领主 · 魔法世界文字模拟经营',
    backgroundColor: '#141311',
    autoHideMenuBar: true,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true,
    },
  });

  win.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
  win.webContents.on('will-navigate', (event, targetUrl) => {
    if (!isAllowedAppUrl(targetUrl)) {
      event.preventDefault();
    }
  });

  const devUrl = process.env.VITE_DEV_SERVER_URL;
  if (devUrl) {
    void win.loadURL(devUrl);
  } else {
    void win.loadFile(path.join(__dirname, '..', 'dist', 'index.html'));
  }
}

ipcMain.handle('saves:list', async (event) => {
  assertTrustedSender(event);
  const dir = await ensureSavesDir();
  const entries = await fs.readdir(dir, { withFileTypes: true });
  const results: Array<{ slotId: string; raw: string; updatedAt: number }> = [];
  for (const entry of entries) {
    if (!entry.isFile() || !entry.name.endsWith('.json')) continue;
    const slotId = entry.name.slice(0, -5);
    if (!SAVE_SLOT_PATTERN.test(slotId)) continue;
    const fullPath = path.join(dir, entry.name);
    try {
      const [raw, stat] = await Promise.all([
        fs.readFile(fullPath, 'utf-8'),
        fs.stat(fullPath),
      ]);
      results.push({ slotId, raw, updatedAt: stat.mtimeMs });
    } catch {
      // Skip unreadable save files
    }
  }
  return results.sort((a, b) => b.updatedAt - a.updatedAt);
});

ipcMain.handle('saves:write', async (event, slotId: string, rawJson: string) => {
  assertTrustedSender(event);
  const dir = await ensureSavesDir();
  const target = resolveSlotPath(dir, slotId);
  return enqueueSlotOp(slotId, async () => {
    const tmpPath = `${target}.${Date.now()}.${Math.random().toString(16).slice(2)}.tmp`;
    await fs.writeFile(tmpPath, rawJson, 'utf-8');
    await fs.rename(tmpPath, target);
    return { ok: true };
  });
});

ipcMain.handle('saves:read', async (event, slotId: string) => {
  assertTrustedSender(event);
  const dir = await ensureSavesDir();
  const target = resolveSlotPath(dir, slotId);
  const pending = slotWriteQueues.get(slotId);
  if (pending) {
    await pending.catch(() => undefined);
  }
  try {
    const raw = await fs.readFile(target, 'utf-8');
    return { ok: true, raw };
  } catch {
    return { ok: false, raw: null };
  }
});

ipcMain.handle('saves:delete', async (event, slotId: string) => {
  assertTrustedSender(event);
  const dir = await ensureSavesDir();
  const target = resolveSlotPath(dir, slotId);
  return enqueueSlotOp(slotId, async () => {
    try {
      await fs.unlink(target);
    } catch {
      // Already deleted
    }
    return { ok: true };
  });
});

ipcMain.handle('ai:complete', async (event, payload: AiRequestPayload): Promise<AiResponsePayload> => {
  try {
    assertTrustedSender(event);
    const trimmedBase = (payload.baseUrl || '').trim().replace(/\/+$/, '');
    if (!/^https?:\/\//i.test(trimmedBase)) {
      return { ok: false, error: 'API Base URL 必须以 http:// 或 https:// 开头' };
    }
    const endpoint = trimmedBase.endsWith('/chat/completions')
      ? trimmedBase
      : `${trimmedBase}/chat/completions`;

    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 35000);
    try {
      const res = await fetch(endpoint, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          ...(payload.apiKey.trim() ? { Authorization: `Bearer ${payload.apiKey.trim()}` } : {}),
        },
        body: JSON.stringify({
          model: payload.model.trim(),
          messages: [
            { role: 'system', content: payload.systemPrompt },
            { role: 'user', content: payload.userPrompt },
          ],
          temperature: payload.temperature ?? 0.65,
          max_tokens: payload.maxTokens ?? 420,
        }),
        signal: controller.signal,
      });

      if (!res.ok) {
        const bodyText = await res.text().catch(() => '');
        return { ok: false, error: `HTTP ${res.status}: ${bodyText.slice(0, 180)}` };
      }
      const data = (await res.json()) as {
        choices?: Array<{ message?: { content?: string } }>;
      };
      const text = data.choices?.[0]?.message?.content?.trim();
      if (!text) {
        return { ok: false, error: '接口返回内容为空' };
      }
      return { ok: true, text };
    } finally {
      clearTimeout(timer);
    }
  } catch (err) {
    const msg = err instanceof Error ? err.message : String(err);
    return { ok: false, error: msg.includes('abort') ? 'AI 接口请求超时（35 秒）' : msg };
  }
});

app.whenReady().then(() => {
  createWindow();
  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow();
  });
});

app.on('window-all-closed', () => {
  if (process.platform !== 'darwin') app.quit();
});
