/**
 * IndexedDB 本机资料库 + 与 iOS/Android 完全一致的 Meeting JSON v1 契约。
 * 数据可直接导出为 meeting.json 目录包，与移动端互通。
 */
window.EMStore = (() => {
  const DB = 'echominutes_desktop';
  const VER = 1;
  const STORE = 'meetings';
  const CFG = 'config';
  let dbPromise = null;

  function open() {
    if (dbPromise) return dbPromise;
    dbPromise = new Promise((resolve, reject) => {
      const req = indexedDB.open(DB, VER);
      req.onupgradeneeded = () => {
        const db = req.result;
        if (!db.objectStoreNames.contains(STORE)) db.createObjectStore(STORE, { keyPath: 'id' });
        if (!db.objectStoreNames.contains(CFG)) db.createObjectStore(CFG, { keyPath: 'key' });
      };
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => reject(req.error);
    });
    return dbPromise;
  }

  async function tx(storeName, mode, fn) {
    const db = await open();
    return new Promise((resolve, reject) => {
      const t = db.transaction(storeName, mode);
      const os = t.objectStore(storeName);
      let result;
      try { result = fn(os); } catch (e) { reject(e); return; }
      t.oncomplete = () => resolve(result && result.result !== undefined ? result.result : result);
      t.onerror = () => reject(t.error);
    });
  }

  function uuid() {
    if (crypto && crypto.randomUUID) return crypto.randomUUID();
    return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, c => {
      const r = Math.random() * 16 | 0;
      return (c === 'x' ? r : (r & 0x3 | 0x8)).toString(16);
    });
  }

  function isoNow() { return new Date().toISOString(); }

  function makeMeeting(overrides = {}) {
    return Object.assign({
      id: uuid(),
      title: '未命名会议',
      createdAt: isoNow(),
      updatedAt: isoNow(),
      duration: 0,
      audioFileName: null,
      utterances: [],
      notes: '',
      attachments: [],
      summary: '',
      summaryUpdatedAt: null,
      speakerNames: {},
      providerName: null,
      modelName: null,
      templateId: 'general',
      isFavorite: false,
      minutesTitle: '会议纪要',
      minutesTitleMode: 'auto',
      transcriptTitle: '录音原文',
      transcriptTitleMode: 'auto',
      titlesUpdatedAt: null
    }, overrides);
  }

  async function all() {
    const db = await open();
    return new Promise((resolve, reject) => {
      const req = db.transaction(STORE, 'readonly').objectStore(STORE).getAll();
      req.onsuccess = () => resolve(req.result.sort((a, b) => (b.createdAt || '').localeCompare(a.createdAt || '')));
      req.onerror = () => reject(req.error);
    });
  }

  async function get(id) {
    return tx(STORE, 'readonly', os => os.get(id));
  }

  async function upsert(meeting) {
    const stamped = Object.assign({}, meeting, { updatedAt: isoNow() });
    await tx(STORE, 'readwrite', os => os.put(stamped));
    return stamped;
  }

  async function remove(id) {
    return tx(STORE, 'readwrite', os => os.delete(id));
  }

  async function getConfig(key, fallback = null) {
    const r = await tx(CFG, 'readonly', os => os.get(key));
    return r ? r.value : fallback;
  }

  async function setConfig(key, value) {
    return tx(CFG, 'readwrite', os => os.put({ key, value }));
  }

  async function exportBundle(meeting) {
    return {
      'meeting.json': JSON.stringify(meeting, null, 2),
      'minutes.md': EMDocuments.minutesMarkdown(meeting),
      'transcript.md': EMDocuments.transcriptMarkdown(meeting)
    };
  }

  async function importBundle(files) {
    // files: FileList 或数组，含 meeting.json
    const jsonFile = Array.from(files).find(f => f.name === 'meeting.json');
    if (!jsonFile) throw new Error('未找到 meeting.json');
    const meeting = JSON.parse(await jsonFile.text());
    if (!meeting.id) meeting.id = uuid();
    return upsert(makeMeeting(meeting));
  }

  return { open, uuid, isoNow, makeMeeting, all, get, upsert, remove, getConfig, setConfig, exportBundle, importBundle };
})();

/** 与 iOS MeetingDocuments / Android MeetingDocuments 对齐的 Markdown 生成。 */
window.EMDocuments = (() => {
  function full(iso) {
    if (!iso) return '';
    const d = new Date(iso);
    if (isNaN(d)) return iso;
    const p = n => String(n).padStart(2, '0');
    return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())}`;
  }
  function ts(sec) {
    const t = Math.max(0, Math.round(sec || 0));
    return `${String(Math.floor(t / 60)).padStart(2, '0')}:${String(t % 60).padStart(2, '0')}`;
  }
  function range(s, e) { return `${ts(s)}–${ts(e)}`; }
  function dur(sec) {
    const t = Math.max(0, Math.round(sec || 0));
    const h = Math.floor(t / 3600), m = Math.floor(t % 3600 / 60), s = t % 60;
    return h > 0 ? `${h} 小时 ${m} 分 ${s} 秒` : m > 0 ? `${m} 分 ${s} 秒` : `${s} 秒`;
  }
  function badge(lang) { return ({ zh: '中', en: 'EN', mixed: '中/EN' })[lang] || '—'; }
  function displayName(m, id) {
    return (m.speakerNames && m.speakerNames[id]) || (/^S\d+$/.test(id) ? `发言人 ${id.slice(1)}` : (id || '发言人'));
  }
  function speakerIDs(m) {
    const seen = new Set();
    return m.utterances.filter(u => !seen.has(u.speakerId) && seen.add(u.speakerId)).map(u => u.speakerId);
  }
  function speakerList(m) {
    const names = speakerIDs(m).map(id => displayName(m, id));
    return names.length === 0 ? '（未识别）' : names.length <= 8 ? names.join('、') : names.slice(0, 8).join('、') + ` 等 ${names.length} 人`;
  }
  function listSnippet(m) {
    if (m.summary && m.summary.trim()) {
      return m.summary.replace(/[#*`\-[\]]/g, '').replace(/\n/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 90);
    }
    if (m.utterances.length) return m.utterances[m.utterances.length - 1].text.slice(0, 90);
    if (m.notes && m.notes.trim()) return m.notes.trim().slice(0, 90);
    return '暂无内容';
  }
  function minutesMarkdown(m) {
    const lines = [
      `# ${m.minutesTitle || '会议纪要'}`, '',
      `- 会议：${m.title || '未命名会议'}`,
      `- 模板：${(EMTemplates.byId(m.templateId) || EMTemplates.all[0]).name}`,
      `- 时长：${dur(m.duration)}`,
      `- 发言人：${speakerList(m)}`, '',
      `> 说明：本文件为会议纪要，与《${m.transcriptTitle || '录音原文'}》分开保存。`, '', '---', '',
      (m.summary || '').trim() || '（尚未生成纪要）', '',
      '---', '', '## 现场笔记', '', (m.notes || '').trim() || '（无）', '',
      '## 附件信息', ''
    ];
    if (!m.attachments || !m.attachments.length) lines.push('（无附件）');
    else m.attachments.forEach((a, i) => {
      lines.push(`### ${i + 1}. ${a.fileName}`, '', `- 类型：${a.kind || 'other'}；大小：${a.byteSize || 0} 字节`, `- 摘录：${(a.extractedText || '').slice(0, 600) || '（未提取到文本）'}`, '');
    });
    return lines.join('\n');
  }
  function transcriptMarkdown(m) {
    const lines = [
      `# ${m.transcriptTitle || '录音原文'}`, '',
      `- 会议：${m.title || '未命名会议'}`,
      `- 时间：${full(m.createdAt)}`,
      `- 时长：${dur(m.duration)}`,
      `- 发言人：${speakerList(m)}`, '', '---', ''
    ];
    if (!m.utterances.length) { lines.push('（本次会议没有识别到发言内容。）', ''); return lines.join('\n'); }
    m.utterances.forEach(u => {
      lines.push(`### ${range(u.start, u.end)} · ${displayName(m, u.speakerId)} · ${badge(u.language)}`, '', u.text, '');
      if (u.translation) lines.push(`> 译文：${u.translation}`, '');
    });
    return lines.join('\n');
  }
  const esc = s => String(s || '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  function markdownToHtml(md) {
    const lines = String(md || '').split('\n');
    let html = '', inList = false, inQuote = false;
    const inline = t => esc(t).replace(/\*\*(.+?)\*\*/g, '<strong>$1</strong>').replace(/`(.+?)`/g, '<code>$1</code>');
    const closeLists = () => { if (inList) { html += '</ul>'; inList = false; } if (inQuote) { html += '</blockquote>'; inQuote = false; } };
    for (const raw of lines) {
      const line = raw.trim();
      if (!line) { closeLists(); continue; }
      if (line === '---') { closeLists(); html += '<hr>'; continue; }
      const h = line.match(/^(#{1,6})\s+(.*)$/);
      if (h) { closeLists(); html += `<h${h[1].length}>${inline(h[2])}</h${h[1].length}>`; continue; }
      const cb = line.match(/^[-*]\s+\[([ xX])\]\s+(.*)$/);
      if (cb) { if (!inList) { html += '<ul>'; inList = true; } html += `<li>${cb[1].toLowerCase() === 'x' ? '☑' : '☐'} ${inline(cb[2])}</li>`; continue; }
      if (/^[-*•]\s+/.test(line)) { if (!inList) { html += '<ul>'; inList = true; } html += `<li>${inline(line.replace(/^[-*•]\s+/, ''))}</li>`; continue; }
      if (line.startsWith('> ')) { if (inList) { html += '</ul>'; inList = false; } if (!inQuote) { html += '<blockquote>'; inQuote = true; } html += `${inline(line.slice(2))}<br>`; continue; }
      closeLists(); html += `<p>${inline(line)}</p>`;
    }
    closeLists();
    return html;
  }
  return { full, ts, range, dur, badge, displayName, speakerIDs, speakerList, listSnippet, minutesMarkdown, transcriptMarkdown, markdownToHtml };
})();

/** 纪要模板，与 iOS/Android SummaryTemplate 一致。 */
window.EMTemplates = (() => {
  const all = [
    { id: 'general', name: '通用会议', chineseSections: ['核心结论', '关键议题', '待办事项', '风险与疑问', '笔记与附件关联'], chineseGuidance: '「核心结论」用 2–4 条要点；「关键议题」按议题归纳；「待办事项」用复选框；「风险与疑问」列出未决问题；「笔记与附件关联」说明笔记与附件如何支撑结论。' },
    { id: 'weekly', name: '项目周会', chineseSections: ['本周进展', '关键数据与里程碑', '问题与阻塞', '下周计划', '待办事项', '笔记与附件关联'], chineseGuidance: '按项目或负责人归纳进展，只记录明确出现的数字与日期，待办用复选框并注明负责人与截止。' },
    { id: 'retrospective', name: '项目复盘', chineseSections: ['目标回顾', '结果与数据', '做得好的', '待改进的', '根因分析', '改进行动', '笔记与附件关联'], chineseGuidance: '对照目标列出结果，区分现象与原因不臆测，改进行动用复选框。' },
    { id: 'interview', name: '访谈调研', chineseSections: ['受访者背景', '核心观点与洞察', '需求与痛点', '关键原话', '待验证假设', '后续行动', '笔记与附件关联'], chineseGuidance: '只写材料出现的背景，保留 2–5 句关键原话并标注时间戳，区分显性需求与潜在痛点。' },
    { id: 'lecture', name: '课堂讲座', chineseSections: ['主题与知识框架', '核心概念与定义', '重点与示例', '疑问与延伸', '复习与待办', '笔记与附件关联'], chineseGuidance: '先给整体结构，准确解释概念，记录重点案例与推导，待办用复选框。' },
    { id: 'review', name: '方案评审', chineseSections: ['评审对象与目标', '方案要点', '评审意见', '风险与依赖', '评审结论', '待办事项', '笔记与附件关联'], chineseGuidance: '区分认可、建议修改与明确反对并注明提出者，写清评审结论，待办用复选框。' },
    { id: 'training', name: '培训宣讲', chineseSections: ['培训主题', '关键知识点', '流程与实操要点', '常见问题', '行动与练习', '笔记与附件关联'], chineseGuidance: '按逻辑顺序列出知识点，还原步骤与易错点，记录现场问答。' },
    { id: 'client', name: '客户拜访', chineseSections: ['客户背景与目标', '需求与痛点', '方案与价值点', '异议与风险', '商务与决策链', '下一步行动', '笔记与附件关联'], chineseGuidance: '只写材料出现的信息，对应需求说明方案价值，下一步行动注明负责人与时间。' }
  ];
  return { all, byId: id => all.find(t => t.id === id) || all[0] };
})();
