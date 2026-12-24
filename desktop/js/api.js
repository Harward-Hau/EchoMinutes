/**
 * LLM 客户端（OpenAI 兼容 Chat Completions，含 SSE 流式）、云端 ASR（导入录音转写）、
 * 提示词构造、以及可插拔账号同步客户端（对齐 docs/SYNC_API.md）。
 */
window.EMApi = (() => {
  function endpoint(raw) {
    const s = String(raw || '').trim();
    if (!s) return null;
    try {
      const u = new URL(s);
      if (u.protocol !== 'http:' && u.protocol !== 'https:') return null;
      let p = u.pathname.replace(/\/+$/, '');
      if (!p.toLowerCase().endsWith('/chat/completions')) p += '/chat/completions';
      u.pathname = p.startsWith('/') ? p : '/' + p;
      return u.toString();
    } catch (_) { return null; }
  }

  function authHeaders(provider) {
    const key = (provider.apiKey || '').trim();
    if (provider.authStyle === 'none') return {};
    if (provider.authStyle === 'apiKeyHeader') return { 'api-key': key };
    return { Authorization: `Bearer ${key}` };
  }

  async function complete(provider, messages, signal) {
    const url = endpoint(provider.baseURL);
    if (!url) throw new Error('接口地址无效，请检查 Base URL。');
    if (provider.authStyle !== 'none' && !(provider.apiKey || '').trim()) throw new Error('缺少 API Key，请在设置中填写。');
    const res = await fetch(url, {
      method: 'POST',
      headers: Object.assign({ 'Content-Type': 'application/json', Accept: 'application/json' }, authHeaders(provider)),
      body: JSON.stringify({ model: provider.model, messages, stream: false }),
      signal
    });
    const text = await res.text();
    if (!res.ok) throw new Error(`模型服务错误（${res.status}）：${errText(text, res.status)}`);
    const data = JSON.parse(text);
    const content = data.choices?.[0]?.message?.content;
    if (content == null) throw new Error(errText(text, 200) || '模型返回空内容');
    return content;
  }

  async function* stream(provider, messages, signal) {
    const url = endpoint(provider.baseURL);
    if (!url) throw new Error('接口地址无效');
    if (!provider.supportsStreaming) { yield await complete(provider, messages, signal); return; }
    const res = await fetch(url, {
      method: 'POST',
      headers: Object.assign({ 'Content-Type': 'application/json', Accept: 'text/event-stream' }, authHeaders(provider)),
      body: JSON.stringify({ model: provider.model, messages, stream: true }),
      signal
    });
    if (!res.ok) throw new Error(`模型服务错误（${res.status}）：${errText(await res.text(), res.status)}`);
    const reader = res.body.getReader();
    const decoder = new TextDecoder('utf-8');
    let buf = '';
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      buf += decoder.decode(value, { stream: true });
      const lines = buf.split('\n');
      buf = lines.pop();
      for (const raw of lines) {
        const line = raw.trim();
        if (!line.startsWith('data:')) continue;
        const payload = line.slice(5).trim();
        if (payload === '[DONE]') return;
        try {
          const chunk = JSON.parse(payload);
          const delta = chunk.choices?.[0]?.delta?.content;
          if (delta) yield delta;
        } catch (_) {}
      }
    }
  }

  function errText(raw, status) {
    try {
      const o = JSON.parse(raw);
      return (o.error?.message || o.error || o.message || o.detail || '').toString().slice(0, 260) || `HTTP ${status}`;
    } catch (_) { return (raw || '').slice(0, 260) || `HTTP ${status}`; }
  }

  // ---- 提示词（与 iOS/Android PromptBuilder 对齐） ----
  function summaryMessages(meeting, options) {
    const t = EMTemplates.byId(meeting.templateId);
    const isEn = options.summaryLanguage === 'english';
    const sections = t.chineseSections.map(s => `## ${s}`).join('\n');
    const system = `你是一名专业的中英双语会议纪要助手。请输出更新后的完整会议纪要（不是增量片段），使用「${t.name}」模板，固定使用以下二级标题（顺序不变）：\n${sections}\n\n写作要求：\n- 使用简体中文，保留关键人名、数字、日期与英文术语。\n- ${t.chineseGuidance}\n- 行动项统一使用复选框：- [ ] 事项（负责人：…；截止：…；依据：…）；未知写「未提及」。\n- 必须结合现场笔记与附件，标注「笔记」或「附件：文件名」；不得编造。\n- 只输出 Markdown 正文，不要代码块围栏与额外说明。`;
    const lines = [
      '【会议信息】', `标题：${meeting.title}`, `时间：${EMDocuments.full(meeting.createdAt)}`,
      `已录制时长：${EMDocuments.dur(meeting.duration)}`, `发言人：${EMDocuments.speakerList(meeting)}`, '',
      '【已有纪要】', meeting.summary.trim() || '（尚无，请根据以下材料生成完整纪要）', '',
      '【发言记录】', meeting.utterances.slice(-80).map(u => `${EMDocuments.range(u.start, u.end)} ${EMDocuments.displayName(meeting, u.speakerId)}：${u.text}`).join('\n') || '（暂无发言记录）', '',
      '【现场笔记】', meeting.notes.trim() || '（暂无）', '',
      '【附件信息】', meeting.attachments.map(a => `### 附件：${a.fileName}\n摘录：${(a.extractedText || '').slice(0, 2500)}`).join('\n\n') || '（暂无）'
    ];
    return [{ role: 'system', content: system }, { role: 'user', content: lines.join('\n') }];
  }

  function qaMessages(meeting, question) {
    const system = `你是会议助手，只能依据下面提供的会议材料回答用户问题。回答简洁、准确、可执行；引用原文标注时间戳，引用附件标注文件名。若材料中没有答案，明确回答「材料中未提及」，不要编造。\n\n【会议名称】${meeting.title}\n【纪要】\n${meeting.summary || '（尚未生成纪要）'}\n\n【原文（节选）】\n${meeting.utterances.slice(-60).map(u => `${EMDocuments.range(u.start, u.end)} ${EMDocuments.displayName(meeting, u.speakerId)}：${u.text}`).join('\n')}\n\n【现场笔记】\n${meeting.notes || '（暂无）'}\n\n【附件】\n${meeting.attachments.map(a => `《${a.fileName}》：${(a.extractedText || '').slice(0, 1500)}`).join('\n') || '（暂无）'}`;
    return [{ role: 'system', content: system }, { role: 'user', content: question }];
  }

  function titleMessages(meeting) {
    const system = '你是会议标题编辑。请根据纪要与原文，分别概括两个简短、具体、便于检索的标题，各不超过 18 个汉字；不要引号、句号或 Markdown；只输出两行，格式严格如下：\n纪要标题：...\n原文标题：...';
    const user = `【会议名称】${meeting.title}\n【纪要】${(meeting.summary || '').slice(0, 3000)}\n【原文节选】\n${meeting.utterances.slice(0, 12).map(u => `${EMDocuments.ts(u.start)} ${u.text.slice(0, 300)}`).join('\n')}\n【现场笔记】${(meeting.notes || '').slice(0, 800)}`;
    return [{ role: 'system', content: system }, { role: 'user', content: user }];
  }

  function parseTitle(raw) {
    let minutes = '', transcript = '';
    for (const line of String(raw).split('\n')) {
      const t = line.trim();
      if (t.startsWith('纪要标题：')) minutes = t.slice(5).trim();
      if (t.startsWith('原文标题：')) transcript = t.slice(5).trim();
    }
    return { minutesTitle: minutes, transcriptTitle: transcript };
  }

  // ---- 云端语音转写（导入本地录音生成纪要） ----
  async function transcribeAudio(provider, audioBlob, fileName) {
    const asr = (provider.asrEndpoint || '').trim();
    if (!asr) throw new Error('未配置语音转写接口。请在「设置 → 模型服务」填写 ASR 接口（兼容 OpenAI /audio/transcriptions）。');
    const form = new FormData();
    form.append('file', audioBlob, fileName);
    form.append('model', provider.asrModel || 'whisper-1');
    form.append('response_format', 'verbose_json');
    form.append('timestamp_granularities[]', 'segment');
    const res = await fetch(asr, { method: 'POST', headers: authHeaders(provider), body: form });
    const text = await res.text();
    if (!res.ok) throw new Error(`语音转写失败（${res.status}）：${errText(text, res.status)}`);
    const data = JSON.parse(text);
    const segments = data.segments;
    const detect = t => /[\u3400-\u9FFF]/.test(t) ? (/[A-Za-z]/.test(t) ? 'mixed' : 'zh') : (/[A-Za-z]/.test(t) ? 'en' : 'und');
    const utterances = (segments && segments.length)
      ? segments.map(s => ({ start: s.start || 0, end: s.end || 0, speakerId: 'S1', text: (s.text || '').trim(), language: detect(s.text || '') })).filter(u => u.text)
      : data.text ? [{ start: 0, end: 0, speakerId: 'S1', text: data.text.trim(), language: detect(data.text) }] : [];
    return { utterances, language: data.language || 'und' };
  }

  // ---- 可插拔账号同步客户端（对齐 docs/SYNC_API.md） ----
  async function syncNow(baseURL, token, localMeetings) {
    if (!baseURL || !token) return { disabled: true, reason: '未配置同步服务或未登录' };
    const root = baseURL.replace(/\/+$/, '');
    const headers = { Authorization: `Bearer ${token}` };
    const res = await fetch(`${root}/meetings?limit=50`, { headers });
    if (!res.ok) throw new Error(`拉取失败（${res.status}）`);
    const remote = await res.json();
    let pulled = 0, pushed = 0;
    const localMap = Object.fromEntries(localMeetings.map(m => [m.id, m]));
    for (const r of remote) {
      const l = localMap[r.id];
      if (!l) { await EMStore.upsert(r); pulled++; }
      else if ((r.updatedAt || '') > (l.updatedAt || '')) {
        const byId = {};
        [...l.utterances, ...r.utterances].forEach(u => { byId[u.id] = u; });
        await EMStore.upsert(Object.assign({}, r, { utterances: Object.values(byId).sort((a, b) => a.start - b.start) }));
        pulled++;
      } else if ((l.updatedAt || '') > (r.updatedAt || '')) {
        await putMeeting(root, headers, l); pushed++;
      }
    }
    const remoteIds = new Set(remote.map(r => r.id));
    for (const l of localMeetings) if (!remoteIds.has(l.id)) { await putMeeting(root, headers, l); pushed++; }
    return { pushed, pulled };
  }

  async function putMeeting(root, headers, meeting) {
    await fetch(`${root}/meetings/${meeting.id}`, {
      method: 'PUT', headers: Object.assign({ 'Content-Type': 'application/json' }, headers),
      body: JSON.stringify(meeting)
    });
  }

  return { endpoint, complete, stream, summaryMessages, qaMessages, titleMessages, parseTitle, transcribeAudio, syncNow };
})();
