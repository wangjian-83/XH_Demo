const fs = require('fs');
const path = require('path');
const { spawn } = require('child_process');
const AiBot = require('@wecom/aibot-node-sdk');
const { generateReqId } = AiBot;

const ROOT_DIR = __dirname;
const CONFIG_PATH = path.join(ROOT_DIR, 'bots.config.json');
const STATE_PATH = path.join(ROOT_DIR, 'state.json');
const INBOX_PATH = path.join(ROOT_DIR, 'chief_inbox.json');
const OUTBOX_PATH = path.join(ROOT_DIR, 'chief_outbox.json');
const LOG_DIR = path.join(ROOT_DIR, 'logs');
const LOG_PATH = path.join(LOG_DIR, 'md-workstation.log');

if (!fs.existsSync(LOG_DIR)) fs.mkdirSync(LOG_DIR, { recursive: true });

function readJsonSafe(filePath, fallback) {
  try {
    if (!fs.existsSync(filePath)) return fallback;
    const raw = fs.readFileSync(filePath, 'utf8').replace(/^\uFEFF/, '');
    return JSON.parse(raw);
  } catch {
    return fallback;
  }
}

function writeJsonSafe(filePath, data) {
  fs.writeFileSync(filePath, JSON.stringify(data, null, 2), 'utf8');
}

const cfg = readJsonSafe(CONFIG_PATH, { bots: [] });
const WORKSPACE_CWD = cfg.workspaceCwd || process.cwd();

const QODER_EXE = path.join(
  process.env.USERPROFILE || 'C:\\Users\\Admin',
  '.qoder-cn',
  'bin',
  'qoderclicn',
  'qoderclicn.exe'
);
const OPENCODE_EXE = path.join(
  process.env.USERPROFILE || 'C:\\Users\\Admin',
  '.npm-global',
  'node_modules',
  'opencode-ai',
  'bin',
  'opencode.exe'
);

// 持久化状态（记住群 chatid 与各角色会话记录）
let state = { groupChatId: '', history: [] };
state = { ...state, ...readJsonSafe(STATE_PATH, {}) };

function saveState() {
  try {
    state.history = (state.history || []).slice(-30);
    writeJsonSafe(STATE_PATH, state);
  } catch {}
}

function logLine(msg) {
  const ts = new Date().toLocaleString('zh-CN', { hour12: false });
  const line = `[${ts}] ${msg}`;
  console.log(line);
  try {
    fs.appendFileSync(LOG_PATH, line + '\n', 'utf8');
  } catch {}
}

function stripMentions(text) {
  return String(text || '')
    .replace(/@[^\s\u2005]+[\s\u2005]*/g, '')
    .trim();
}

function addHistory(sender, text) {
  state.history.push({
    ts: new Date().toISOString(),
    sender,
    text: String(text || '').slice(0, 600),
  });
  saveState();
}

function formatRecentHistory(limit = 8) {
  const recent = (state.history || []).slice(-limit);
  if (!recent.length) return '（暂无群内历史对话）';
  return recent.map((h) => `- **${h.sender}**：${h.text}`).join('\n');
}

function truncateForWeCom(text, maxBytes = 16000) {
  const s = String(text || '').trim() || '（无输出内容）';
  const buf = Buffer.from(s, 'utf8');
  if (buf.length <= maxBytes) return s;
  return buf.subarray(0, maxBytes).toString('utf8') + '\n\n...(内容过长，已截断)';
}

function readArraySafe(filePath) {
  const data = readJsonSafe(filePath, []);
  if (Array.isArray(data)) return data;
  if (data && typeof data === 'object') return [data];
  return [];
}

/**
 * 桥接总设计师 -> 当前 Antigravity 对话
 */
function askAntigravity(req) {
  return new Promise((resolve) => {
    const inbox = readArraySafe(INBOX_PATH);
    inbox.push({
      id: req.id,
      ts: new Date().toISOString(),
      chatType: req.chatType,
      chatId: req.chatId,
      fromUser: req.fromUser,
      text: req.text,
      history: formatRecentHistory(8),
      handled: false,
    });
    writeJsonSafe(INBOX_PATH, inbox);
    logLine(`[总设计师信箱] 已投递消息 ${req.id}，等待 Antigravity 回复...`);

    const start = Date.now();
    const timeoutMs = 180000;

    const timer = setInterval(() => {
      const outbox = readArraySafe(OUTBOX_PATH);
      const idx = outbox.findIndex((x) => x && x.id === req.id);
      if (idx !== -1) {
        clearInterval(timer);
        const item = outbox[idx];
        outbox.splice(idx, 1);
        writeJsonSafe(OUTBOX_PATH, outbox);
        return resolve(item.reply || '收到！');
      }
      if (Date.now() - start > timeoutMs) {
        clearInterval(timer);
        return resolve('⏳ 我已收到你的消息，但总设计师（Antigravity）当前忙线/未及时响应（超过 3 分钟）。你可以直接在 Antigravity 对话里呼我一下！');
      }
    }, 300);
  });
}

/**
 * 单次调用本地 Agent CLI（qoderclicn 或 opencode）
 */
function runSingleCLI(engine, bot, modelName, userPrompt, extraContext = '', timeoutMs = 180000) {
  return new Promise((resolve) => {
    const isQoder = engine === 'qoderclicn';
    const exe = isQoder ? QODER_EXE : OPENCODE_EXE;

    if (!fs.existsSync(exe)) {
      return resolve({ ok: false, text: `⚠️ 未找到执行引擎: ${exe}`, code: -1 });
    }

    const fullPrompt = [
      `【角色设定】${bot.systemPrompt}`,
      extraContext ? `【群聊上下文】\n${extraContext}` : '',
      `【当前任务 / 消息】\n${userPrompt}`,
      '【输出要求】直接用中文以该角色口吻回复，适合发在企业微信工作群里，简洁清晰、重点突出。',
    ]
      .filter(Boolean)
      .join('\n\n');

    let args;
    if (isQoder) {
      args = ['-p', '-w', WORKSPACE_CWD];
      if (modelName) {
        args.push('-m', modelName);
      }
      // OpenCode Go 兜底或指定了思考强度时带上 reasoning effort
      if (bot.reasoningEffort && modelName === '(open) DeepSeek-V4.1-Flash') {
        args.push('--reasoning-effort', bot.reasoningEffort);
      }
      args.push(fullPrompt);
    } else {
      args = ['run', fullPrompt];
    }

    logLine(`[CLI] ${bot.name} 启动引擎 ${engine}${modelName ? ' [' + modelName + ']' : ''}`);

    const child = spawn(exe, args, {
      cwd: WORKSPACE_CWD,
      env: { ...process.env, NO_COLOR: '1' },
      windowsHide: true,
    });

    let stdout = '';
    let stderr = '';
    let finished = false;

    const timer = setTimeout(() => {
      if (!finished) {
        finished = true;
        try { child.kill(); } catch {}
        resolve({
          ok: false,
          code: -2,
          text: `⏱️ ${bot.name} [${modelName || engine}] 执行超时（>${Math.round(timeoutMs / 1000)}s）。`,
        });
      }
    }, timeoutMs);

    child.stdout.on('data', (d) => { stdout += d.toString('utf8'); });
    child.stderr.on('data', (d) => { stderr += d.toString('utf8'); });

    child.on('error', (err) => {
      if (!finished) {
        finished = true;
        clearTimeout(timer);
        resolve({ ok: false, code: -3, text: `❌ 启动 ${engine} 失败: ${err.message}` });
      }
    });

    child.on('close', (code) => {
      if (!finished) {
        finished = true;
        clearTimeout(timer);
        const cleanOut = stdout.trim();
        const errDetail = stderr.trim().slice(0, 600);
        if (code === 0 && cleanOut && !/inference\..*failed\s*\((401|402|403|429|5\d\d)\)/i.test(cleanOut)) {
          resolve({ ok: true, code, text: cleanOut });
        } else {
          logLine(`[CLI失败] ${bot.name} [${modelName}] code=${code} err=${(errDetail || cleanOut).slice(0, 220)}`);
          resolve({
            ok: false,
            code,
            text: `⚠️ ${bot.name} [${modelName || engine}] 失败 (code=${code})${(errDetail || cleanOut) ? '：' + (errDetail || cleanOut).slice(0, 300) : ''}`,
          });
        }
      }
    });
  });
}

/**
 * 带自动降级链的 CLI 调用（优先免费模型，全部失败后切 OpenCode Go 兜底）
 */
async function runAgentCLI(engine, bot, userPrompt, extraContext = '', timeoutMs = 180000) {
  const candidates = Array.isArray(bot.models) && bot.models.length > 0
    ? bot.models
    : [bot.model || ''];

  let lastRes = { ok: false, text: '⚠️ 无可用模型' };
  for (let i = 0; i < candidates.length; i++) {
    const modelName = candidates[i];
    if (i > 0) {
      logLine(`[自动降级] ${bot.name} 切换备选模型 (${i + 1}/${candidates.length}): ${modelName}`);
    }
    const res = await runSingleCLI(engine, bot, modelName, userPrompt, extraContext, timeoutMs);
    if (res.ok) return res.text;
    lastRes = res;
  }
  return lastRes.text;
}

// 存储所有已连接的 bot 实例
const registry = new Map();
const byName = new Map();

function parseDispatches(text) {
  const results = [];
  const regex = /\[\[DISPATCH:([^\]]+)\]\]\s*([^\n\r]+)/g;
  let m;
  while ((m = regex.exec(text)) !== null) {
    const targetName = m[1].trim();
    const task = m[2].trim();
    if (targetName && task) results.push({ targetName, task });
  }
  return results.slice(0, 3);
}

function findBotByName(name) {
  if (byName.has(name)) return byName.get(name);
  for (const [k, v] of byName.entries()) {
    if (k.includes(name) || name.includes(k)) return v;
  }
  return null;
}

async function handleChiefDesignerDispatch(replyText, chatid) {
  const targetChat = chatid || state.groupChatId;
  if (!targetChat) return;
  const dispatches = parseDispatches(replyText);
  if (!dispatches.length) return;

  logLine(`[调度] 总设计师派发 ${dispatches.length} 项任务: ${dispatches.map((d) => d.targetName).join(', ')}`);

  for (const { targetName, task } of dispatches) {
    const entry = findBotByName(targetName);
    if (!entry || entry.bot.id === 'chief_designer') continue;
    if (!entry.online) {
      logLine(`[调度] 目标角色 ${targetName} 当前离线，跳过`);
      continue;
    }

    try {
      await entry.client.sendMessage(targetChat, {
        msgtype: 'markdown',
        markdown: { content: `收到总设计师派单，开始处理：\n> ${task}` },
      });
    } catch (e) {
      logLine(`[发送失败] ${entry.bot.name}: ${e.message}`);
    }

    const answer = await runAgentCLI(entry.bot.engine, entry.bot, task, formatRecentHistory(6));
    addHistory(entry.bot.name, answer);

    try {
      await entry.client.sendMessage(targetChat, {
        msgtype: 'markdown',
        markdown: { content: truncateForWeCom(answer) },
      });
      logLine(`[汇报完成] ${entry.bot.name} 已主动回群`);
    } catch (e) {
      logLine(`[汇报失败] ${entry.bot.name}: ${e.message}`);
    }
  }
}

function getStatusMarkdown() {
  const lines = ['### MD工作站 · 在线成员状态', ''];
  for (const { bot, online } of registry.values()) {
    const engineLabel = bot.engine === 'antigravity' ? 'Antigravity (本人)' : `${bot.engine}${bot.model ? ' · ' + bot.model : ''}`;
    lines.push(`- ${online ? '🟢' : '🔴'} **${bot.name}**（${bot.role}）｜\`${engineLabel}\``);
  }
  lines.push('');
  lines.push(`- 已绑定群 ID：\`${state.groupChatId || '暂未捕获（在群里@任意机器人一次即可自动绑定）'}\``);
  lines.push(`- 工作区：\`${WORKSPACE_CWD}\``);
  return lines.join('\n');
}

function startBot(bot) {
  const client = new AiBot.WSClient({
    botId: bot.botId,
    secret: bot.secret,
    logger: {
      debug: () => {},
      info: () => {},
      warn: (m) => logLine(`[WARN][${bot.name}] ${m}`),
      error: (m) => logLine(`[ERR][${bot.name}] ${m}`),
    },
  });

  const entry = { bot, client, online: false };
  registry.set(bot.id, entry);
  byName.set(bot.name, entry);

  client.on('authenticated', () => {
    entry.online = true;
    const label = bot.engine === 'antigravity' ? 'Antigravity (本人)' : `${bot.engine} [${bot.model || 'default'}]`;
    logLine(`🟢 已上线 | ${bot.name} (${bot.role}) -> ${label}`);
  });

  client.on('disconnected', () => {
    entry.online = false;
    logLine(`🔴 已断开 | ${bot.name}`);
  });

  client.on('reconnecting', () => {
    logLine(`🔄 重连中 | ${bot.name}`);
  });

  client.on('message.text', async (frame) => {
    const body = frame.body || {};
    const rawText = body.text?.content || '';
    const cleanText = stripMentions(rawText);
    const chatid = body.chatid || body.from?.userid || '';
    const isGroup = body.chattype === 'group' || Boolean(body.chatid);

    if (isGroup && body.chatid && state.groupChatId !== body.chatid) {
      state.groupChatId = body.chatid;
      saveState();
      logLine(`[绑定群聊] 已捕获 MD工作站 chatid: ${body.chatid}`);
    }

    logLine(`[收到消息] ${bot.name} (${isGroup ? '群聊' : '私聊'}) <- ${cleanText || rawText}`);
    addHistory('群主', `[对${bot.name}] ${cleanText || rawText}`);

    const streamId = generateReqId('stream');

    if (/^\/?(status|状态|在线)$/i.test(cleanText)) {
      await client.replyStream(frame, streamId, getStatusMarkdown(), true);
      return;
    }

    try {
      const waitMsg = bot.engine === 'antigravity'
        ? `⏳ 收到，已转交**总设计师（Antigravity 本人）**思考中...`
        : `⏳ **${bot.name}** 正在处理中...`;
      await client.replyStream(frame, streamId, waitMsg, false);
    } catch {}

    let answer;
    if (bot.engine === 'antigravity') {
      const reqId = `chief_${Date.now()}_${Math.random().toString(36).slice(2, 6)}`;
      answer = await askAntigravity({
        id: reqId,
        chatType: isGroup ? 'group' : 'single',
        chatId: chatid,
        fromUser: body.from?.userid || '',
        text: cleanText || rawText,
      });
    } else {
      answer = await runAgentCLI(bot.engine, bot, cleanText || rawText, formatRecentHistory(8));
    }

    addHistory(bot.name, answer);

    try {
      await client.replyStream(frame, streamId, truncateForWeCom(answer), true);
      logLine(`[已回复] ${bot.name} (长度 ${answer.length})`);
    } catch (e) {
      logLine(`[回复失败] ${bot.name}: ${e.message}`);
    }

    if (bot.id === 'chief_designer') {
      const targetGroup = isGroup ? body.chatid : state.groupChatId;
      if (targetGroup) {
        handleChiefDesignerDispatch(answer, targetGroup).catch((e) => {
          logLine(`[派单异常] ${e.message}`);
        });
      }
    }
  });

  client.on('event.enter_chat', (frame) => {
    const label = bot.engine === 'antigravity' ? 'Antigravity（本人直连）' : bot.engine;
    client.replyWelcome(frame, {
      msgtype: 'text',
      text: { content: `你好！我是【${bot.name}】（${bot.role}），已接入 ${label}，随时待命。` },
    }).catch(() => {});
  });

  client.connect();
}

logLine('=========================================================');
logLine('正在启动【MD工作站】企业微信多 Agent 智能机器人调度中心 v2...');
logLine(`工作区: ${WORKSPACE_CWD}`);
logLine(`机器人数量: ${cfg.bots.length}`);
logLine('总设计师引擎: Antigravity (通过 chief_inbox/chief_outbox 实时直连本人)');
logLine('=========================================================');

for (const bot of cfg.bots) {
  startBot(bot);
}

process.on('SIGINT', () => {
  logLine('正在优雅关闭所有长连接...');
  for (const { client } of registry.values()) {
    try { client.disconnect(); } catch {}
  }
  process.exit(0);
});
