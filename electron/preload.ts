import { contextBridge, ipcRenderer } from 'electron';

export interface DesktopBridge {
  isElectron: true;
  listSaves: () => Promise<Array<{ slotId: string; raw: string; updatedAt: number }>>;
  writeSave: (slotId: string, rawJson: string) => Promise<{ ok: boolean }>;
  readSave: (slotId: string) => Promise<{ ok: boolean; raw: string | null }>;
  deleteSave: (slotId: string) => Promise<{ ok: boolean }>;
  completeAi: (payload: {
    baseUrl: string;
    apiKey: string;
    model: string;
    systemPrompt: string;
    userPrompt: string;
    temperature?: number;
    maxTokens?: number;
  }) => Promise<{ ok: boolean; text?: string; error?: string }>;
}

const api: DesktopBridge = {
  isElectron: true,
  listSaves: () => ipcRenderer.invoke('saves:list'),
  writeSave: (slotId, rawJson) => ipcRenderer.invoke('saves:write', slotId, rawJson),
  readSave: (slotId) => ipcRenderer.invoke('saves:read', slotId),
  deleteSave: (slotId) => ipcRenderer.invoke('saves:delete', slotId),
  completeAi: (payload) => ipcRenderer.invoke('ai:complete', payload),
};

contextBridge.exposeInMainWorld('ironLordAPI', api);
