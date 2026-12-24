/** 桌面控制台主逻辑：MDUI 2 Web Components + IndexedDB + 可插拔同步。 */
window.App = (() => {
  const S = window.EMStore, D = window.EMDocuments, A = window.EMApi, T = window.EMTemplates;
  let current = 'home';
  let detailId = null;
  let detailTab = 'minutes';
  let meetingCache = [];
  let settings = { providers: [], activeProviderID: null, options: {}, syncBaseURL: '', syncEnabled: false, syncToken: '' };

  const $ = id => document.getElementById(id);
  const esc = s => String(s == null ? '' : s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const echo = msg => { const el = $('snackbar'); el.textContent = msg; el.open = true; };
  const provider = () => settings.providers.find(p => p.id === settings.activeProviderID) || settings.providers.find(p => A.endpoint(p.baseURL)) || null;

  async function init() {
    settings = Object.assign(settings, await S.getConfig('settings', {}));
    // 默认服务（与 iOS/Android 默认一致，不含密钥）
    if (!settings.providers.length) {
      settings.providers = [{ id: S.uuid(), name: '讯飞星火 Spark X2.6', baseURL: 'https://maas-api.cn-huabei-1.xf-yun.com/v2', model: 'spark-x2.6', apiKey: '', authStyle: 'bearer', supportsStreaming: true, supportsVision: false, asrEndpoint: '', asrModel: 'whisper-1' }];
      settings.activeProviderID = settings.providers[0].id;
      await saveSettings();
    }
    settings.options = Object.assign({ recognitionMode: 'auto', translationTarget: 'auto', autoTranslate: true, summaryInterval: 20, summaryLanguage: 'chinese', incognitoMode: false }, settings.options);
    await refresh();
    navigate('home');
    updateSyncStatus();
  }

  async function saveSettings() { await S.setConfig('settings', settings); }
  async function refresh() { meetingCache = await S.all(); }

  function updateSyncStatus() {
    $('syncStatus').textContent = settings.syncEnabled && settings.syncBaseURL
      ? (settings.syncToken ? '账号同步已开启' : '同步服务已配置 · 待登录')
      : '本机离线模式';
  }

  function navigate(view, id) {
    current = view;
    if (id) detailId = id;
    ['home', 'cloud', 'import', 'settings', 'detail'].forEach(v => {
      const el = $('view-' + v);
      if (el) el.hidden = (v !== view);
    });
    document.querySelectorAll('mdui-list-item').forEach(i => { i.active = (i.getAttribute('value') === view); });
    const titles = { home: '首页', cloud: '云空间', import: '导入录音', settings: '设置', detail: '会议详情' };
    $('pageTitle').textContent = titles[view] || '回声纪要';
    if (view === 'home') renderHome();
    else if (view === 'cloud') renderCloud();
    else if (view === 'import') renderImport();
    else if (view === 'settings') renderSettings();
    else if (view === 'detail') renderDetail();
    window.scrollTo(0, 0);
  }

  // ---- 首页 ----
  function renderHome() {
    const recent = meetingCache.slice(0, 4);
    $('view-home').innerHTML = `
      <div class="hero">
        <h1>让每一次对话都有迹可循</h1>
        <p>上传本地录音自动生成纪要 · 实时转写 · 发言人区分 · 模板总结 · 中英互译 · AI 追问</p>
        <div class="hero-actions">
          <mdui-button variant="filled" onclick="App.navigate('import')">
            <mdui-icon slot="icon" name="upload_file"></mdui-icon>导入本地录音生成纪要
          </mdui-button>
          <mdui-button variant="outlined" onclick="App.navigate('cloud')">
            <mdui-icon slot="icon" name="cloud_queue"></mdui-icon>浏览云空间
          </mdui-button>
        </div>
        <div class="hint">支持 m4a / mp3 / wav / aac / flac / ogg 等 · 数据与 iOS / Android 端共用 meeting.json v1 契约</div>
      </div>
      <div class="section-title">最近会议 <small>共 ${meetingCache.length} 份</small></div>
      ${recent.length ? `<div class="meeting-grid">${recent.map(cardHtml).join('')}</div>`
        : '<div class="stat-card" style="text-align:center;color:var(--mdui-color-on-surface-variant)">还没有会议，点击上方「导入本地录音」开始</div>'}
    `;
  }

  function cardHtml(m) {
    return `<div class="meeting-card" onclick="App.navigate('detail','${m.id}')">
      <div class="title">${esc(m.minutesTitle || m.title || '未命名会议')} ${m.isFavorite ? '<mdui-icon class="fav-star" name="star" style="font-size:16px;vertical-align:middle"></mdui-icon>' : ''}</div>
      <div class="snippet">${esc(D.listSnippet(m))}</div>
      <div class="meta"><span>${esc(D.full(m.createdAt))}</span><span>·</span><span>${esc(D.dur(m.duration))}</span><span>·</span><span>${m.utterances.length} 句</span></div>
    </div>`;
  }

  // ---- 云空间 ----
  function renderCloud() {
    const q = (window.__cloudQuery || '').toLowerCase();
    const onlyFav = !!window.__cloudFav;
    const items = meetingCache.filter(m => (!onlyFav || m.isFavorite) &&
      (!q || [m.title, m.minutesTitle, m.transcriptTitle, m.summary, m.notes, ...m.utterances.map(u => u.text)].join(' ').toLowerCase().includes(q)));
    const totalMin = Math.round(meetingCache.reduce((a, m) => a + (m.duration || 0), 0) / 60);
    $('view-cloud').innerHTML = `
      <div class="stat-row">
        <div class="stat-card"><div class="num">${meetingCache.length}</div><div class="label">会议份数</div></div>
        <div class="stat-card"><div class="num">${totalMin}</div><div class="label">累计分钟</div></div>
        <div class="stat-card"><div class="num">${meetingCache.filter(m => m.isFavorite).length}</div><div class="label">收藏</div></div>
        <div class="stat-card"><div class="num">${meetingCache.reduce((a, m) => a + m.utterances.length, 0)}</div><div class="label">原文句数</div></div>
      </div>
      <div class="toolbar">
        <mdui-text-field label="搜索标题、纪要、原文、笔记" value="${esc(window.__cloudQuery || '')}" oninput="window.__cloudQuery=this.value;App.renderCloud()">
          <mdui-icon slot="icon" name="search"></mdui-icon>
        </mdui-text-field>
        <mdui-checkbox label="仅看收藏" ${onlyFav ? 'checked' : ''} onchange="window.__cloudFav=this.checked;App.renderCloud()"></mdui-checkbox>
        <mdui-button variant="tonal" onclick="App.importBundlePrompt()"><mdui-icon slot="icon" name="folder_open"></mdui-icon>导入会议包</mdui-button>
        <mdui-button variant="outlined" onclick="App.syncNow()"><mdui-icon slot="icon" name="sync"></mdui-icon>同步</mdui-button>
      </div>
      <div class="meeting-grid">${items.length ? items.map(cardHtml).join('') : '<div class="stat-card">没有匹配的会议</div>'}</div>
    `;
  }

  // ---- 导入本地录音 ----
  function renderImport() {
    const p = provider();
    $('view-import').innerHTML = `
      <div class="section-title">上传本地录音生成纪要 <small>离线音频 → 云端转写 → 模板纪要</small></div>
      <div class="dropzone" id="dropzone">
        <div class="big-icon"><mdui-icon name="audio_file"></mdui-icon></div>
        <h2>拖拽录音文件到此处，或点击选择</h2>
        <p>支持 m4a / mp3 / wav / aac / flac / ogg · 导入后调用云端 ASR 带时间戳转写，再套用模板生成纪要</p>
        <mdui-button variant="filled" onclick="document.getElementById('audioInput').click()">
          <mdui-icon slot="icon" name="upload_file"></mdui-icon>选择录音文件
        </mdui-button>
        <input type="file" id="audioInput" accept="audio/*" hidden onchange="App.handleAudio(this.files[0])">
      </div>
      <div id="importProgress" style="margin-top:16px"></div>
      <div class="stat-card" style="margin-top:18px;font-size:12px;line-height:1.7">
        <strong>当前语音转写配置：</strong>
        ${p && p.asrEndpoint ? `已配置（${esc(p.asrEndpoint)}，模型 ${esc(p.asrModel || 'whisper-1')}）`
          : '未配置 ASR 接口。导入后仍会保存音频，可手动补录原文或基于现场笔记生成纪要；如需自动转写，请前往「设置 → 模型服务」填写 ASR 接口（兼容 OpenAI /audio/transcriptions）。'}
      </div>
    `;
    const dz = $('dropzone');
    dz.ondragover = e => { e.preventDefault(); dz.classList.add('dragover'); };
    dz.ondragleave = () => dz.classList.remove('dragover');
    dz.ondrop = e => { e.preventDefault(); dz.classList.remove('dragover'); if (e.dataTransfer.files[0]) handleAudio(e.dataTransfer.files[0]); };
  }

  async function handleAudio(file) {
    if (!file) return;
    const progress = $('importProgress');
    progress.innerHTML = `<div class="stat-card">正在导入《${esc(file.name)}》…</div>`;
    const p = provider();
    try {
      let utterances = [];
      let note = '';
      if (p && p.asrEndpoint) {
        progress.innerHTML = `<div class="stat-card">正在云端转写《${esc(file.name)}》…</div>`;
        const r = await A.transcribeAudio(p, file, file.name);
        utterances = r.utterances;
        note = `已转写 ${utterances.length} 句（语言 ${r.language}）`;
      } else {
        note = '未配置 ASR 接口，已保存音频；可在详情中手动补录原文或基于笔记生成纪要。';
      }
      const title = file.name.replace(/\.[^.]+$/, '');
      let m = await S.upsert(S.makeMeeting({
        title, audioFileName: file.name, utterances,
        minutesTitle: `${title}纪要`, transcriptTitle: `${title}原文`,
        providerName: p?.name || null, modelName: p?.model || null
      }));
      await refresh();
      // 自动套用模板生成纪要
      if (utterances.length && p) {
        progress.innerHTML = `<div class="stat-card">正在生成纪要…</div>`;
        try {
          m.summary = await A.complete(p, A.summaryMessages(m, settings.options));
          m.summaryUpdatedAt = S.isoNow();
          m = await S.upsert(m);
          await refresh();
        } catch (e) { note += ` 纪要生成失败：${e.message}`; }
      }
      echo(`已导入《${title}》${note ? '：' + note : ''}`);
      navigate('detail', m.id);
    } catch (e) {
      progress.innerHTML = `<div class="stat-card" style="color:var(--mdui-color-error)">导入失败：${esc(e.message)}</div>`;
      echo('导入失败：' + e.message);
    }
  }

  // ---- 会议详情 ----
  function renderDetail() {
    const m = meetingCache.find(x => x.id === detailId);
    if (!m) { navigate('home'); return; }
    $('view-detail').innerHTML = `
      <div class="detail-header">
        <mdui-button-icon icon="arrow_back" onclick="App.navigate('cloud')"></mdui-button-icon>
        <h2>${esc(m.displayMeetingTitle || m.title)}</h2>
        <mdui-button-icon icon="${m.isFavorite ? 'star' : 'star_border'}" onclick="App.toggleFav('${m.id}')"></mdui-button-icon>
        <mdui-button variant="tonal" onclick="App.exportPdf('${m.id}')"><mdui-icon slot="icon" name="picture_as_pdf"></mdui-icon>导出 PDF</mdui-button>
        <mdui-button variant="outlined" onclick="App.exportMarkdown('${m.id}')">Markdown</mdui-button>
        <mdui-button variant="outlined" onclick="App.exportBundle('${m.id}')">会议包</mdui-button>
        <mdui-button variant="text" onclick="App.confirmDelete('${m.id}')">删除</mdui-button>
      </div>
      <div style="font-size:11px;color:var(--mdui-color-on-surface-variant);margin-bottom:10px">
        ${esc(D.full(m.createdAt))} · ${esc(D.dur(m.duration))} · ${m.speakerIDs.length} 位发言人 · 模板：${esc(T.byId(m.templateId).name)}
      </div>
      <div class="toolbar">
        ${T.all.slice(0, 5).map(t => `<mdui-chip interactive ${m.templateId === t.id ? 'selected' : ''} onclick="App.setTemplate('${m.id}','${t.id}')">${t.name}</mdui-chip>`).join('')}
      </div>
      <div class="tabs">
        <div class="tab ${detailTab === 'minutes' ? 'active' : ''}" onclick="App.detailTab='minutes';App.renderDetail()">纪要</div>
        <div class="tab ${detailTab === 'transcript' ? 'active' : ''}" onclick="App.detailTab='transcript';App.renderDetail()">原文</div>
        <div class="tab ${detailTab === 'notes' ? 'active' : ''}" onclick="App.detailTab='notes';App.renderDetail()">笔记与附件</div>
        <div class="tab ${detailTab === 'qa' ? 'active' : ''}" onclick="App.detailTab='qa';App.renderDetail()">AI 问答</div>
      </div>
      <div class="panel ${detailTab === 'minutes' ? 'active' : ''}">
        <div class="toolbar">
          <mdui-text-field label="纪要标题" value="${esc(m.minutesTitle || '')}" onchange="App.updateField('${m.id}','minutesTitle',this.value)"></mdui-text-field>
          <mdui-button variant="filled" onclick="App.resummarize('${m.id}')"><mdui-icon slot="icon" name="auto_awesome"></mdui-icon>重新生成纪要</mdui-button>
          <mdui-button variant="outlined" onclick="App.suggestTitles('${m.id}')">AI 概括标题</mdui-button>
        </div>
        <div class="markdown">${D.markdownToHtml(m.summary || '（尚未生成纪要，点击上方按钮生成）')}</div>
      </div>
      <div class="panel ${detailTab === 'transcript' ? 'active' : ''}">
        <div class="toolbar">
          <mdui-text-field label="原文标题" value="${esc(m.transcriptTitle || '')}" onchange="App.updateField('${m.id}','transcriptTitle',this.value)"></mdui-text-field>
        </div>
        <div class="toolbar">
          <mdui-text-field label="手动补录一句原文" id="manualUtterance"></mdui-text-field>
          <mdui-button variant="tonal" onclick="App.addManualUtterance('${m.id}')">添加</mdui-button>
        </div>
        ${m.utterances.length ? m.utterances.map(u => `
          <div class="utterance">
            <div class="u-meta">${esc(D.range(u.start, u.end))} · ${esc(D.displayName(m, u.speakerId))} · ${esc(D.badge(u.language))}
              <mdui-button variant="text" style="float:right;font-size:11px" onclick="App.translateUtterance('${m.id}','${u.id}')">翻译</mdui-button>
            </div>
            <div class="u-text">${esc(u.text)}</div>
            ${u.translation ? `<div class="u-trans">译文：${esc(u.translation)}</div>` : ''}
          </div>`).join('') : '<div class="stat-card">（暂无原文，可手动补录或导入录音自动转写）</div>'}
      </div>
      <div class="panel ${detailTab === 'notes' ? 'active' : ''}">
        <mdui-text-field label="现场笔记" multiline rows="6" value="${esc(m.notes || '')}" onchange="App.updateField('${m.id}','notes',this.value)" style="width:100%"></mdui-text-field>
        <div class="section-title">附件（${(m.attachments || []).length}）<small>导入后其文本会纳入纪要上下文</small></div>
        <mdui-button variant="tonal" onclick="document.getElementById('attachInput').click()"><mdui-icon slot="icon" name="attach_file"></mdui-icon>导入附件</mdui-button>
        <input type="file" id="attachInput" hidden onchange="App.importAttachment('${m.id}',this.files[0])">
        <div style="margin-top:10px">${(m.attachments || []).map(a => `<div class="provider-card"><mdui-icon name="description"></mdui-icon><div class="info"><div class="name">${esc(a.fileName)}</div><div class="sub">${esc(a.kind)} · ${a.byteSize} 字节 · 提取 ${(a.extractedText || '').length} 字</div></div><mdui-button variant="text" onclick="App.removeAttachment('${m.id}','${a.storedFileName}')">删除</mdui-button></div>`).join('')}</div>
      </div>
      <div class="panel ${detailTab === 'qa' ? 'active' : ''}">
        <div style="font-size:12px;color:var(--mdui-color-on-surface-variant);margin-bottom:10px">仅依据本会议材料回答，引用原文标注时间戳。</div>
        <div class="toolbar">
          <mdui-text-field label="向会议提问…" id="qaInput" onkeydown="if(event.key==='Enter')App.ask('${m.id}')"></mdui-text-field>
          <mdui-button variant="filled" onclick="App.ask('${m.id}')">提问</mdui-button>
          <mdui-chip interactive onclick="App.ask('${m.id}','核心结论是什么？')">核心结论是什么？</mdui-chip>
          <mdui-chip interactive onclick="App.ask('${m.id}','有哪些待办？')">有哪些待办？</mdui-chip>
        </div>
        <div id="qaThread">${(window.__qa || []).map(x => `<div class="qa-msg ${x.role}"><div class="markdown">${D.markdownToHtml(x.text)}</div></div>`).join('')}</div>
      </div>
    `;
  }

  // ---- 设置 ----
  function renderSettings() {
    const o = settings.options;
    $('view-settings').innerHTML = `
      <div class="settings-block">
        <h3>模型服务</h3>
        <div style="font-size:11px;color:var(--mdui-color-on-surface-variant);margin-bottom:10px">API Key 仅保存在本机浏览器，不随会议包或账号同步导出。</div>
        ${settings.providers.map(p => `
          <div class="provider-card">
            <mdui-radio ${settings.activeProviderID === p.id ? 'checked' : ''} onchange="App.selectProvider('${p.id}')"></mdui-radio>
            <div class="info"><div class="name">${esc(p.name)}</div>
              <div class="sub">${esc(p.model)} · ${esc(p.authStyle || 'bearer')} · ${p.apiKey ? '已填写 Key' : '未填写 Key'}${p.asrEndpoint ? ' · 已配置 ASR' : ''}</div></div>
            <mdui-button variant="text" onclick="App.editProvider('${p.id}')">编辑</mdui-button>
            ${p.isBuiltIn ? '' : `<mdui-button variant="text" onclick="App.deleteProvider('${p.id}')">删除</mdui-button>`}
          </div>`).join('')}
        <mdui-button variant="tonal" onclick="App.editProvider(null)"><mdui-icon slot="icon" name="add"></mdui-icon>新增模型服务</mdui-button>
      </div>
      <div class="settings-block">
        <h3>实时与总结选项</h3>
        <div class="toolbar">
          <mdui-select label="纪要语言" value="${o.summaryLanguage}" onchange="App.setOption('summaryLanguage',this.value)">
            <mdui-menu-item value="chinese">简体中文</mdui-menu-item><mdui-menu-item value="english">English</mdui-menu-item>
          </mdui-select>
          <mdui-select label="识别语言" value="${o.recognitionMode}" onchange="App.setOption('recognitionMode',this.value)">
            <mdui-menu-item value="auto">中英自动</mdui-menu-item><mdui-menu-item value="chinese">中文</mdui-menu-item><mdui-menu-item value="english">English</mdui-menu-item>
          </mdui-select>
          <mdui-checkbox label="无痕模式（不保存音频）" ${o.incognitoMode ? 'checked' : ''} onchange="App.setOption('incognitoMode',this.checked)"></mdui-checkbox>
        </div>
      </div>
      <div class="settings-block">
        <h3>账号与三端同步（可插拔）</h3>
        <div style="font-size:11px;color:var(--mdui-color-on-surface-variant);margin-bottom:10px">
          遵循 docs/SYNC_API.md 契约；后端就绪后填入服务地址与访问令牌，即可与 iOS / Android 端同账号同步。API Key 不参与同步。
        </div>
        <div class="toolbar">
          <mdui-text-field label="同步服务 Base URL" value="${esc(settings.syncBaseURL || '')}" onchange="App.setSync('baseURL',this.value)"></mdui-text-field>
          <mdui-text-field label="访问令牌（仅本机保存）" type="password" value="${esc(settings.syncToken || '')}" onchange="App.setSync('token',this.value)"></mdui-text-field>
          <mdui-switch ${settings.syncEnabled ? 'checked' : ''} onchange="App.setSync('enabled',this.checked)"></mdui-switch>
          <mdui-button variant="tonal" onclick="App.syncNow()">立即同步</mdui-button>
        </div>
      </div>
      <div class="settings-block">
        <h3>关于</h3>
        <div style="font-size:12px;line-height:1.9;color:var(--mdui-color-on-surface-variant)">
          应用：声纪 EchoMinutes · 版本 1.0.0 · 作者：<strong>Harward</strong> · MIT 协议
        </div>
        <div class="toolbar" style="margin-top:8px">
          <a href="https://github.com/Harward-Hau/EchoMinutes" target="_blank" rel="noopener"
             style="color:var(--mdui-color-primary);text-decoration:none;font-size:12px">
            开源仓库 · github.com/Harward-Hau/EchoMinutes
          </a>
        </div>
        <div class="toolbar" style="margin-top:4px">
          <a href="https://github.com/Harward-Hau" target="_blank" rel="noopener"
             style="color:var(--mdui-color-primary);text-decoration:none;font-size:12px">
            关注作者 Harward · github.com/Harward-Hau
          </a>
        </div>
        <div style="font-size:11px;color:var(--mdui-color-on-surface-variant);margin-top:8px">
          由 Harward 开源维护，MIT 协议。欢迎在 GitHub 提交 Issue、Star 或 Pull Request；纪要模板、AI 追问、结构导图、云空间与信息图导出均已内置。
        </div>
      </div>
    `;
  }

  // ---- 交互 ----
  async function updateField(id, field, value) {
    const m = await S.get(id); if (!m) return;
    m[field] = value;
    await S.upsert(m); await refresh(); echo('已保存');
  }
  async function toggleFav(id) { const m = await S.get(id); m.isFavorite = !m.isFavorite; await S.upsert(m); await refresh(); renderDetail(); }
  async function setTemplate(id, tid) { const m = await S.get(id); m.templateId = tid; await S.upsert(m); await refresh(); renderDetail(); echo('已切换模板'); }
  async function addManualUtterance(id) {
    const el = $('manualUtterance'); const text = el.value.trim(); if (!text) return;
    const m = await S.get(id);
    m.utterances.push({ start: m.utterances.length ? m.utterances[m.utterances.length - 1].end : 0, end: (m.utterances.length ? m.utterances[m.utterances.length - 1].end : 0) + 3, speakerId: 'S1', text, language: /[\u3400-\u9FFF]/.test(text) ? 'zh' : 'en' });
    await S.upsert(m); await refresh(); renderDetail();
  }
  async function translateUtterance(id, uid) {
    const p = provider(); if (!p) return echo('请先配置模型服务');
    const m = await S.get(id); const u = m.utterances.find(x => x.id === uid); if (!u) return;
    try {
      const target = u.language === 'zh' ? 'English' : 'Simplified Chinese';
      const msgs = [{ role: 'system', content: `You are a professional interpreter. Translate into ${target}. Output only the translation.` }, { role: 'user', content: u.text }];
      u.translation = await A.complete(p, msgs);
      await S.upsert(m); await refresh(); renderDetail();
    } catch (e) { echo('翻译失败：' + e.message); }
  }
  async function resummarize(id) {
    const p = provider(); if (!p) return echo('请先到设置中配置模型服务');
    const m = await S.get(id);
    echo('正在生成纪要…');
    try {
      let text = '';
      if (p.supportsStreaming) {
        for await (const delta of A.stream(p, A.summaryMessages(m, settings.options))) {
          text += delta;
          const el = $('view-detail').querySelector('.panel.active .markdown');
          if (el) el.innerHTML = D.markdownToHtml(text);
        }
      } else text = await A.complete(p, A.summaryMessages(m, settings.options));
      m.summary = text; m.summaryUpdatedAt = S.isoNow(); m.providerName = p.name; m.modelName = p.model;
      await S.upsert(m); await refresh(); renderDetail(); echo('纪要已更新');
    } catch (e) { echo('总结失败：' + e.message); }
  }
  async function suggestTitles(id) {
    const p = provider(); if (!p) return echo('请先配置模型服务');
    const m = await S.get(id);
    try {
      const t = A.parseTitle(await A.complete(p, A.titleMessages(m)));
      if (t.minutesTitle) { m.minutesTitle = t.minutesTitle; m.minutesTitleMode = 'custom'; }
      if (t.transcriptTitle) { m.transcriptTitle = t.transcriptTitle; m.transcriptTitleMode = 'custom'; }
      await S.upsert(m); await refresh(); renderDetail(); echo('标题已自动概括');
    } catch (e) { echo('概括失败：' + e.message); }
  }
  async function ask(id, preset) {
    const p = provider(); if (!p) return echo('请先配置模型服务');
    const input = $('qaInput'); const q = (preset || (input && input.value) || '').trim(); if (!q) return;
    if (input && !preset) input.value = '';
    const m = await S.get(id);
    window.__qa = window.__qa || [];
    window.__qa.push({ role: 'user', text: q });
    renderDetail();
    try {
      let answer = '';
      for await (const delta of A.stream(p, A.qaMessages(m, q))) {
        answer += delta;
        const box = $('qaThread');
        if (box) box.innerHTML = window.__qa.map(x => `<div class="qa-msg ${x.role}"><div class="markdown">${D.markdownToHtml(x.text)}</div></div>`).join('') + `<div class="qa-msg assistant"><div class="markdown">${D.markdownToHtml(answer)}</div></div>`;
      }
      window.__qa.push({ role: 'assistant', text: answer });
      renderDetail();
    } catch (e) { echo('问答失败：' + e.message); }
  }

  async function importAttachment(id, file) {
    if (!file) return;
    if (file.size > 25 * 1024 * 1024) return echo('附件超过 25 MB 限制');
    const m = await S.get(id);
    let text = '';
    if (file.type.startsWith('text/') || /\.(txt|md|json)$/i.test(file.name)) text = (await file.text()).slice(0, 20000);
    else if (/\.pdf$/i.test(file.name)) {
      const raw = await file.text();
      const matches = String(raw).match(/\((?:\\.|[^()\\])*\)/g) || [];
      text = matches.map(s => s.slice(1, -1).replace(/\\([()\\])/g, '$1')).filter(s => s.length > 1).join(' ').slice(0, 20000);
    }
    m.attachments.push({ id: S.uuid(), fileName: file.name, storedFileName: S.uuid() + '_' + file.name, kind: /\.pdf$/i.test(file.name) ? 'pdf' : file.type.startsWith('image/') ? 'image' : 'text', extractedText: text, byteSize: file.size, addedAt: S.isoNow() });
    await S.upsert(m); await refresh(); renderDetail(); echo('已导入附件');
  }
  async function removeAttachment(id, stored) { const m = await S.get(id); m.attachments = m.attachments.filter(a => a.storedFileName !== stored); await S.upsert(m); await refresh(); renderDetail(); }

  function download(name, content, type) {
    const blob = content instanceof Blob ? content : new Blob([content], { type: type || 'text/plain;charset=utf-8' });
    const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = name;
    document.body.appendChild(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(a.href), 2000);
  }
  const safeName = s => String(s || '未命名').replace(/[\\/:*?"<>|\r\n]/g, '_').slice(0, 80);
  function exportMarkdown(id) {
    const m = meetingCache.find(x => x.id === id); if (!m) return;
    download(`${safeName('纪要原文_' + m.title)}.md`, D.minutesMarkdown(m) + '\n\n' + D.transcriptMarkdown(m), 'text/markdown;charset=utf-8');
    echo('已导出 Markdown');
  }
  function exportPdf(id) {
    const m = meetingCache.find(x => x.id === id); if (!m) return;
    window.__printMeeting = m;
    const w = window.open('', '_blank');
    w.document.write(`<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><title>${esc(m.minutesTitle)}</title>
      <style>body{font-family:Georgia,"Songti SC","SimSun",serif;color:#1e293b;max-width:720px;margin:48px auto;line-height:1.8}
      h1,h2,h3{color:#0F766E} .meta{font-family:system-ui,sans-serif;font-size:12px;color:#64748b;border-bottom:1px solid #e2e8f0;padding-bottom:12px;margin-bottom:24px}
      li{margin:4px 0} hr{border:none;border-top:1px solid #e2e8f0;margin:20px 0}</style></head><body>
      <div class="meta">会议：${esc(m.title)} · 模板：${esc(T.byId(m.templateId).name)} · 时长：${esc(D.dur(m.duration))} · 时间：${esc(D.full(m.createdAt))}</div>
      ${D.markdownToHtml(m.summary || '（尚未生成纪要）')}
      <hr><h2>现场笔记</h2><p>${esc(m.notes || '（无）')}</p>
      </body></html>`);
    w.document.close();
    setTimeout(() => w.print(), 300);
  }
  async function exportBundle(id) {
    const m = await S.get(id); if (!m) return;
    const files = await S.exportBundle(m);
    for (const [name, content] of Object.entries(files)) download(name, content, name.endsWith('.json') ? 'application/json' : 'text/markdown;charset=utf-8');
    echo('已导出会议包（meeting.json + minutes.md + transcript.md）');
  }
  function importBundlePrompt() {
    const inp = document.createElement('input'); inp.type = 'file'; inp.accept = '.json';
    inp.onchange = async () => {
      const file = inp.files[0]; if (!file) return;
      try {
        const meeting = JSON.parse(await file.text());
        if (!meeting.id) meeting.id = S.uuid();
        await S.upsert(S.makeMeeting(meeting)); await refresh(); renderCloud(); echo('已导入会议包');
      } catch (e) { echo('导入失败：' + e.message); }
    };
    inp.click();
  }
  function confirmDelete(id) {
    $('confirmText').textContent = '确定删除这份会议吗？此操作不可撤销。';
    $('confirmDialog').open = true;
    App.confirmAction = async () => { await S.remove(id); await refresh(); $('confirmDialog').open = false; navigate('cloud'); echo('已删除'); };
  }

  // ---- 设置交互 ----
  function selectProvider(id) { settings.activeProviderID = id; saveSettings(); renderSettings(); }
  function setOption(k, v) { settings.options[k] = v; saveSettings(); }
  function setSync(k, v) { settings[k] = v; saveSettings(); updateSyncStatus(); }
  function deleteProvider(id) { settings.providers = settings.providers.filter(p => p.id !== id); if (settings.activeProviderID === id) settings.activeProviderID = null; saveSettings(); renderSettings(); }
  function editProvider(id) {
    const p = id ? settings.providers.find(x => x.id === id) : { id: S.uuid(), name: '自定义模型', baseURL: 'https://api.openai.com/v1', model: 'gpt-4o-mini', apiKey: '', authStyle: 'bearer', supportsStreaming: true, supportsVision: false, asrEndpoint: 'https://api.openai.com/v1/audio/transcriptions', asrModel: 'whisper-1' };
    const box = $('view-settings');
    const dlg = document.createElement('mdui-dialog');
    dlg.headline = id ? '编辑模型服务' : '新增模型服务';
    dlg.innerHTML = `
      <div style="display:flex;flex-direction:column;gap:12px">
        <mdui-text-field label="名称" id="pName" value="${esc(p.name)}"></mdui-text-field>
        <mdui-text-field label="Base URL 或完整 /chat/completions" id="pBase" value="${esc(p.baseURL)}"></mdui-text-field>
        <mdui-text-field label="模型名称" id="pModel" value="${esc(p.model)}"></mdui-text-field>
        <mdui-text-field label="API Key（仅本机保存）" id="pKey" type="password" value="${esc(p.apiKey)}"></mdui-text-field>
        <mdui-select label="鉴权方式" id="pAuth" value="${esc(p.authStyle || 'bearer')}">
          <mdui-menu-item value="bearer">Authorization: Bearer</mdui-menu-item>
          <mdui-menu-item value="apiKeyHeader">api-key 请求头</mdui-menu-item>
          <mdui-menu-item value="none">无需鉴权</mdui-menu-item>
        </mdui-select>
        <mdui-text-field label="ASR 接口（可选，导入本地录音转写）" id="pAsr" value="${esc(p.asrEndpoint || '')}"></mdui-text-field>
        <mdui-text-field label="ASR 模型名" id="pAsrModel" value="${esc(p.asrModel || 'whisper-1')}"></mdui-text-field>
      </div>
      <mdui-button slot="action" variant="text" id="pCancel">取消</mdui-button>
      <mdui-button slot="action" variant="filled" id="pSave">保存</mdui-button>`;
    box.appendChild(dlg);
    dlg.open = true;
    dlg.querySelector('#pCancel').onclick = () => { dlg.open = false; dlg.remove(); };
    dlg.querySelector('#pSave').onclick = () => {
      const updated = Object.assign({}, p, {
        name: dlg.querySelector('#pName').value.trim(),
        baseURL: dlg.querySelector('#pBase').value.trim(),
        model: dlg.querySelector('#pModel').value.trim(),
        apiKey: dlg.querySelector('#pKey').value.trim(),
        authStyle: dlg.querySelector('#pAuth').value,
        asrEndpoint: dlg.querySelector('#pAsr').value.trim(),
        asrModel: dlg.querySelector('#pAsrModel').value.trim()
      });
      const idx = settings.providers.findIndex(x => x.id === updated.id);
      if (idx >= 0) settings.providers[idx] = updated; else settings.providers.push(updated);
      if (!settings.activeProviderID) settings.activeProviderID = updated.id;
      saveSettings(); dlg.open = false; dlg.remove(); renderSettings(); echo('已保存模型服务');
    };
  }

  async function syncNow() {
    if (!settings.syncEnabled || !settings.syncBaseURL) return echo('未启用同步，请先到设置中配置');
    try {
      const r = await A.syncNow(settings.syncBaseURL, settings.syncToken, meetingCache);
      await refresh(); renderCloud();
      echo(`同步完成：上传 ${r.pushed} 份，下载 ${r.pulled} 份`);
    } catch (e) { echo('同步失败：' + e.message); }
  }

  return {
    init, navigate, renderCloud, renderDetail, renderSettings, echo,
    updateField, toggleFav, setTemplate, addManualUtterance, translateUtterance,
    resummarize, suggestTitles, ask, importAttachment, removeAttachment,
    exportMarkdown, exportPdf, exportBundle, importBundlePrompt, confirmDelete,
    selectProvider, setOption, setSync, deleteProvider, editProvider, syncNow,
    get detailTab() { return detailTab; }, set detailTab(v) { detailTab = v; }
  };
})();

document.addEventListener('DOMContentLoaded', () => App.init());
