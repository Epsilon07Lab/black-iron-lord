import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const ROOT_DIR = path.resolve(__dirname, '..');

function fail(errors) {
  console.error('发版说明校验失败：');
  for (const err of errors) {
    console.error(`- ${err}`);
  }
  process.exit(1);
}

const projectGodotPath = path.join(ROOT_DIR, 'godot', 'project.godot');
const readmePath = path.join(ROOT_DIR, 'README.md');
const changelogPath = path.join(ROOT_DIR, 'CHANGELOG.md');
const handoffPath = path.join(ROOT_DIR, 'HANDOFF.md');

if (!fs.existsSync(projectGodotPath)) {
  fail(['缺少 godot/project.godot']);
}

const projectGodot = fs.readFileSync(projectGodotPath, 'utf-8');
const versionMatch = projectGodot.match(/^config\/version="([^"]+)"/m);
const projectVersion = versionMatch ? versionMatch[1].trim() : '';
const targetVersion = (process.argv[2] || projectVersion || '').trim();

if (!/^\d+\.\d+\.\d+$/.test(targetVersion)) {
  fail([`无效版本号 "${targetVersion}"，期望格式为 x.y.z（例如 0.3.0）`]);
}

const errors = [];

if (projectVersion !== targetVersion) {
  errors.push(`godot/project.godot 的 config/version（${projectVersion}）与目标版本（${targetVersion}）不一致`);
}

const presetsPath = path.join(ROOT_DIR, 'godot', 'export_presets.cfg');
if (!fs.existsSync(presetsPath)) {
  errors.push('缺少 godot/export_presets.cfg');
} else {
  const presets = fs.readFileSync(presetsPath, 'utf-8').split(/\r?\n/);
  for (const key of ['application/file_version', 'application/product_version']) {
    if (!presets.includes(`${key}="${targetVersion}.0"`)) {
      errors.push(`Windows 导出预设的 ${key} 应为 ${targetVersion}.0`);
    }
  }
}

if (fs.existsSync(readmePath)) {
  const readme = fs.readFileSync(readmePath, 'utf-8');
  const firstTenLines = readme.split(/\r?\n/).slice(0, 10).join('\n');
  if (!firstTenLines.includes(`\`${targetVersion}\``)) {
    errors.push(`README.md 顶部未找到与目标版本一致的标注 \`${targetVersion}\``);
  }
} else {
  errors.push('缺少 README.md');
}

if (!fs.existsSync(changelogPath)) {
  errors.push('缺少 CHANGELOG.md');
} else {
  const changelog = fs.readFileSync(changelogPath, 'utf-8');
  const lines = changelog.split(/\r?\n/);
  const escaped = targetVersion.replace(/\./g, '\\.');
  const headingRegex = new RegExp(`^##\\s+${escaped}\\s+—\\s+.+$`);
  const startIdx = lines.findIndex((line) => headingRegex.test(line.trim()));

  if (startIdx === -1) {
    errors.push(`CHANGELOG.md 中未找到 "## ${targetVersion} — <标题>" 章节`);
  } else {
    if (startIdx !== lines.findIndex((line) => /^##\s+\d+\.\d+\.\d+\s/.test(line.trim()))) {
      errors.push(`CHANGELOG.md 的首个版本应为 ${targetVersion}，请合并尚未推送的开发记录`);
    }
    if (lines.slice(startIdx + 1).some((line) => headingRegex.test(line.trim()))) {
      errors.push(`CHANGELOG.md 中版本 ${targetVersion} 只能保留一节`);
    }
    const sectionLines = [];
    for (let i = startIdx + 1; i < lines.length; i++) {
      const line = lines[i];
      if (/^##\s+/.test(line)) break;
      if (line.trim() === '') continue;
      sectionLines.push({ lineNumber: i + 1, text: line });
    }

    const bullets = [];
    for (const item of sectionLines) {
      if (/^\s+-\s+/.test(item.text)) {
        errors.push(`CHANGELOG.md 第 ${item.lineNumber} 行存在缩进子项，发版说明不允许嵌套`);
        continue;
      }
      if (!item.text.startsWith('- ')) {
        errors.push(`CHANGELOG.md 第 ${item.lineNumber} 行必须以 "- " 开头，不能写段落或其它格式`);
        continue;
      }
      const body = item.text.slice(2).trim();
      if (!body) {
        errors.push(`CHANGELOG.md 第 ${item.lineNumber} 行为空条目`);
        continue;
      }
      if (body.length > 90) {
        errors.push(`CHANGELOG.md 第 ${item.lineNumber} 行超过 90 字（当前 ${body.length} 字）`);
      }
      bullets.push(body);
    }

    if (bullets.length < 3 || bullets.length > 6) {
      errors.push(`版本 ${targetVersion} 的发版说明必须包含 3–6 条，当前为 ${bullets.length} 条`);
    }
  }
}

if (!fs.existsSync(handoffPath)) {
  errors.push('缺少 HANDOFF.md');
} else {
  const handoff = fs.readFileSync(handoffPath, 'utf-8');
  const current = handoff.split(/\r?\n/).filter((line) => /^##\s+(?:\d+\.\s*)?本版技术记录/.test(line));
  if (current.length !== 1 || !current[0].trim().endsWith(`（${targetVersion}）`)) {
    errors.push(`HANDOFF.md 应只保留一节本版技术记录（${targetVersion}）`);
  }
}

if (errors.length > 0) {
  fail(errors);
}

console.log(`校验通过：版本 ${targetVersion} 的 CHANGELOG 格式与版本号同步均符合规范。`);
