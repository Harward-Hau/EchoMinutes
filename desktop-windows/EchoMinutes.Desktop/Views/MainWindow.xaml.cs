using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;
using EchoMinutes.Desktop.Models;
using EchoMinutes.Desktop.Native;
using EchoMinutes.Desktop.Services;
using Microsoft.Win32;

namespace EchoMinutes.Desktop.Views;

public partial class MainWindow : Window
{
    private readonly MeetingStore _store = new();
    private AppSettings _settings = new();
    private List<Meeting> _meetings = new();
    private Meeting? _current;
    private string _tab = "minutes";
    private readonly List<(string Role, string Text)> _qa = new();
    private DispatcherTimer? _toastTimer;
    private AudioCapture? _capture;
    private DispatcherTimer? _recordTimer;
    private bool _isRecording;
    private bool _isBusy;

    public MainWindow()
    {
        InitializeComponent();
        WindowBackdrop.Apply(this);
        _settings = SettingsStore.Load();
        foreach (var t in SummaryTemplate.All) CmbTemplate.Items.Add(new ComboBoxItem { Content = t.Name, Tag = t.ID });
        LoadMeetings();
    }

    private void LoadMeetings()
    {
        _meetings = _store.LoadAll();
        RenderList();
        if (_meetings.Count > 0) Select(_meetings[0].Id);
        else ShowDetail(null);
    }

    private void RenderList()
    {
        var q = TxtSearch.Text.Trim().ToLowerInvariant();
        var items = _meetings.Where(m => q == "" ||
            (m.Title + m.MinutesTitle + m.Summary + m.Notes + string.Join(" ", m.Utterances.Select(u => u.Text)))
                .ToLowerInvariant().Contains(q)).ToList();
        MeetingList.Children.Clear();
        foreach (var m in items)
        {
            var card = new Border
            {
                Style = (Style)FindResource("LiquidGlassCard"),
                Margin = new Thickness(0, 0, 0, 8),
                Padding = new Thickness(13),
                Cursor = Cursors.Hand,
                Tag = m.Id,
                Background = m.Id == _current?.Id
                    ? new SolidColorBrush(Color.FromArgb(0xE0, 0xCC, 0xFB, 0xF1))
                    : (Brush)FindResource("EmGlassFill")
            };
            var sp = new StackPanel();
            sp.Children.Add(new TextBlock
            {
                Text = (m.IsFavorite ? "★ " : "") + m.DisplayMinutesTitle,
                FontSize = 13, FontWeight = FontWeights.SemiBold, Foreground = (Brush)FindResource("EmInk"),
                TextTrimming = TextTrimming.CharacterEllipsis
            });
            sp.Children.Add(new TextBlock
            {
                Text = m.ListSnippet, FontSize = 11, Foreground = (Brush)FindResource("EmMuted"),
                TextTrimming = TextTrimming.CharacterEllipsis, Margin = new Thickness(0, 4, 0, 0)
            });
            sp.Children.Add(new TextBlock
            {
                Text = $"{MeetingStore.MeetingDocuments.Full(m.CreatedAt)} · {MeetingStore.MeetingDocuments.Dur(m.Duration)} · {m.Utterances.Count} 句",
                FontSize = 10, Foreground = (Brush)FindResource("EmMuted"), Margin = new Thickness(0, 5, 0, 0)
            });
            card.Child = sp;
            card.MouseLeftButtonUp += (_, _) => Select(m.Id);
            MeetingList.Children.Add(card);
        }
    }

    private void Select(string id)
    {
        var m = _meetings.FirstOrDefault(x => x.Id == id);
        if (m == null) return;
        _current = m;
        _qa.Clear();
        ShowDetail(m);
        RenderList();
    }

    private void ShowDetail(Meeting? m)
    {
        DetailArea.Visibility = m == null ? Visibility.Collapsed : Visibility.Visible;
        EmptyState.Visibility = m == null ? Visibility.Visible : Visibility.Collapsed;
        if (m == null) return;
        TxtDetailTitle.Text = m.DisplayMeetingTitle;
        TxtDetailMeta.Text = $"{MeetingStore.MeetingDocuments.Full(m.CreatedAt)} · {MeetingStore.MeetingDocuments.Dur(m.Duration)} · {m.SpeakerList}";
        CmbTemplate.SelectedIndex = SummaryTemplate.All.FindIndex(t => t.ID == m.TemplateId);
        TxtMinutesTitle.Text = m.MinutesTitle;
        TxtTranscriptTitle.Text = m.TranscriptTitle;
        TxtSummary.Text = string.IsNullOrWhiteSpace(m.Summary) ? "（尚未生成纪要，点击上方「重新生成纪要」）" : m.Summary;
        TxtNotes.Text = m.Notes;
        RenderTranscript();
        RenderAttachments();
        RenderQa();
        SwitchTab(_tab);
    }

    private void SwitchTab(string tab)
    {
        _tab = tab;
        PanelMinutes.Visibility = tab == "minutes" ? Visibility.Visible : Visibility.Collapsed;
        PanelTranscript.Visibility = tab == "transcript" ? Visibility.Visible : Visibility.Collapsed;
        PanelNotes.Visibility = tab == "notes" ? Visibility.Visible : Visibility.Collapsed;
        PanelQa.Visibility = tab == "qa" ? Visibility.Visible : Visibility.Collapsed;
    }

    private void RenderTranscript()
    {
        UtteranceList.Items.Clear();
        if (_current == null) return;
        foreach (var u in _current.Utterances)
        {
            var card = new Border { Style = (Style)FindResource("LiquidGlassCard"), Margin = new Thickness(0, 0, 0, 6), Padding = new Thickness(12) };
            var sp = new StackPanel();
            sp.Children.Add(new TextBlock
            {
                Text = $"{MeetingStore.MeetingDocuments.Range(u.Start, u.End)} · {_current.DisplayName(u.SpeakerId)} · {u.LanguageBadge}",
                FontSize = 10, FontWeight = FontWeights.SemiBold, Foreground = (Brush)FindResource("EmPrimary")
            });
            sp.Children.Add(new TextBlock { Text = u.Text, FontSize = 12.5, Foreground = (Brush)FindResource("EmInk"), TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 4, 0, 0) });
            if (!string.IsNullOrWhiteSpace(u.Translation))
                sp.Children.Add(new TextBlock { Text = "译文：" + u.Translation, FontSize = 11, Foreground = (Brush)FindResource("EmMuted"), TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 4, 0, 0) });
            card.Child = sp;
            UtteranceList.Items.Add(card);
        }
        if (_current.Utterances.Count == 0)
            UtteranceList.Items.Add(new TextBlock { Text = "（暂无原文，可手动补录或导入录音自动转写）", FontSize = 12, Foreground = (Brush)FindResource("EmMuted") });
    }

    private void RenderAttachments()
    {
        AttachmentList.Items.Clear();
        if (_current == null) return;
        foreach (var a in _current.Attachments)
        {
            var row = new Grid { Margin = new Thickness(0, 0, 0, 6) };
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var del = new Button { Content = "删除", Style = (Style)FindResource("GlassTonalButton"), Padding = new Thickness(10, 4, 10, 4) };
            var stored = a.StoredFileName;
            del.Click += (_, _) => { _current.Attachments.RemoveAll(x => x.StoredFileName == stored); Commit(); RenderAttachments(); };
            Grid.SetColumn(del, 1);
            row.Children.Add(del);
            var label = new TextBlock
            {
                Text = $"{a.FileName} · {a.Kind} · {a.ByteSize / 1024.0:F1} KB · 提取 {a.ExtractedText.Length} 字",
                FontSize = 11.5, Foreground = (Brush)FindResource("EmInk"), VerticalAlignment = VerticalAlignment.Center
            };
            Grid.SetColumn(label, 0);
            row.Children.Add(label);
            AttachmentList.Items.Add(row);
        }
    }

    private void RenderQa()
    {
        QaList.Items.Clear();
        foreach (var (role, text) in _qa)
        {
            var card = new Border
            {
                Style = (Style)FindResource("LiquidGlassCard"),
                Margin = new Thickness(0, 0, 0, 8), Padding = new Thickness(12),
                Background = role == "user" ? new SolidColorBrush(Color.FromArgb(0xCC, 0xCC, 0xFB, 0xF1)) : (Brush)FindResource("EmGlassFill")
            };
            var sp = new StackPanel();
            sp.Children.Add(new TextBlock { Text = role == "user" ? "我" : "助手", FontSize = 10, FontWeight = FontWeights.Bold, Foreground = (Brush)FindResource("EmPrimary") });
            sp.Children.Add(new TextBlock { Text = text, FontSize = 12.5, Foreground = (Brush)FindResource("EmInk"), TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 4, 0, 0) });
            card.Child = sp;
            QaList.Items.Add(card);
        }
    }

    private void Commit()
    {
        if (_current == null) return;
        _store.Upsert(_current);
        _meetings = _store.LoadAll();
        RenderList();
    }

    private ProviderConfig? ActiveProvider =>
        _settings.Providers.FirstOrDefault(p => p.Id == _settings.ActiveProviderID) ?? _settings.Providers.FirstOrDefault();

    // ---- 麦克风录音 ----
    private void BtnToggleRecord_Click(object sender, RoutedEventArgs e)
    {
        if (!_isRecording)
        {
            try
            {
                _capture?.Dispose();
                _capture = new AudioCapture();
                _capture.OnLevel = lv => Dispatcher.Invoke(() =>
                {
                    TxtRecordStatus.Text = $"正在录音 · {MeetingStore.MeetingDocuments.Dur(_capture.ElapsedSeconds)} · 音量 {Math.Round(lv * 100)}%（点「停止并生成纪要」结束）";
                });
                _capture.Start();
                _isRecording = true;
                BtnToggleRecord.Content = "■ 停止并生成纪要";
                TxtRecordStatus.Visibility = Visibility.Visible;
                TxtRecordStatus.Text = "正在录音…";
                _recordTimer?.Stop();
                _recordTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
                _recordTimer.Tick += (_, _) =>
                {
                    if (_capture != null)
                        TxtRecordStatus.Text = $"正在录音 · {MeetingStore.MeetingDocuments.Dur(_capture.ElapsedSeconds)}";
                };
                _recordTimer.Start();
                Toast("已开始电脑麦克风录音");
            }
            catch (Exception ex)
            {
                _isRecording = false;
                _capture?.Dispose();
                _capture = null;
                TxtRecordStatus.Visibility = Visibility.Visible;
                TxtRecordStatus.Text = "麦克风启动失败：" + ex.Message;
                Toast("无法启动麦克风：" + ex.Message);
            }
        }
        else
        {
            _ = StopRecordingAndProcessAsync();
        }
    }

    private async Task StopRecordingAndProcessAsync()
    {
        _recordTimer?.Stop();
        _isRecording = false;
        BtnToggleRecord.Content = "● 开始电脑麦克风录音";
        var cap = _capture;
        _capture = null;
        if (cap == null) return;

        var p = ActiveProvider;
        string title = "录音 · " + DateTime.Now.ToString("MM-dd HH:mm");
        var meeting = new Meeting
        {
            Title = title,
            AudioFileName = "audio.wav",
            MinutesTitle = $"{title}纪要",
            TranscriptTitle = $"{title}原文",
            ProviderName = p?.Name, ModelName = p?.Model
        };
        var dest = Path.Combine(_store.DirectoryFor(meeting.Id), meeting.AudioFileName);
        Directory.CreateDirectory(_store.DirectoryFor(meeting.Id));

        double duration;
        try { duration = cap.StopToFile(dest); }
        catch (Exception ex)
        {
            cap.Dispose();
            TxtRecordStatus.Text = "保存录音文件失败：" + ex.Message;
            Toast("保存录音失败：" + ex.Message);
            return;
        }
        cap.Dispose();
        meeting.Duration = duration;
        if (duration < 0.4)
        {
            TxtRecordStatus.Text = "录音时长过短，未生成会议。";
            Toast("录音太短，未保存");
            return;
        }

        _store.Upsert(meeting);
        _meetings = _store.LoadAll();
        RenderList();
        Select(meeting.Id);
        TxtRecordStatus.Text = "录音已保存（" + MeetingStore.MeetingDocuments.Dur(duration) + "），正在转写并生成纪要…";
        await TranscribeAndSummarizeAsync(meeting, "录音已保存");
        if (_current?.Id == meeting.Id)
            TxtRecordStatus.Text = "处理完成 · " + MeetingStore.MeetingDocuments.Dur(duration);
    }

    // ---- 导入本地录音 ----
    private async void BtnImportAudio_Click(object sender, RoutedEventArgs e)
    {
        if (_isBusy) { Toast("上一个转写任务正在处理中，请稍候"); return; }
        var dlg = new OpenFileDialog
        {
            Title = "选择本地录音文件",
            Filter = "音频文件|*.m4a;*.mp3;*.wav;*.aac;*.flac;*.ogg;*.wma|所有文件|*.*"
        };
        if (dlg.ShowDialog() != true) return;
        var src = dlg.FileName;
        try
        {
            var p = ActiveProvider;
            var title = Path.GetFileNameWithoutExtension(src);
            var ext = Path.GetExtension(src).TrimStart('.').ToLowerInvariant();
            if (string.IsNullOrEmpty(ext)) ext = "m4a";
            var meeting = new Meeting
            {
                Title = string.IsNullOrWhiteSpace(title) ? "导入录音" : title,
                AudioFileName = $"audio.{ext}",
                MinutesTitle = $"{title}纪要",
                TranscriptTitle = $"{title}原文",
                ProviderName = p?.Name, ModelName = p?.Model
            };
            var dest = Path.Combine(_store.DirectoryFor(meeting.Id), meeting.AudioFileName);
            File.Copy(src, dest, true);
            _store.Upsert(meeting);
            _meetings = _store.LoadAll();
            RenderList();
            Select(meeting.Id);
            await TranscribeAndSummarizeAsync(meeting, "导入完成");
        }
        catch (Exception ex) { Toast("导入失败：" + ex.Message); }
    }

    /// <summary>统一转写并生成纪要：配置了云端 ASR 时优先云端；未配置或云端失败时自动尝试 Windows 本地系统语音识别兜底。</summary>
    private async Task TranscribeAndSummarizeAsync(Meeting meeting, string prefix)
    {
        _isBusy = true;
        var p = ActiveProvider;
        var notes = new List<string>();
        List<TranscriptUtterance> utterances = new();

        try
        {
            var audioPath = Path.Combine(_store.DirectoryFor(meeting.Id), meeting.AudioFileName ?? "audio.wav");
            Toast("正在转写音频…");
            if (p != null && p.HasAsr)
            {
                try
                {
                    var (u, lang) = await ChatClient.Transcribe(p, audioPath, Path.GetFileName(audioPath));
                    if (u.Count > 0)
                    {
                        utterances = u;
                        notes.Add($"云端已转写 {u.Count} 句（{lang}）");
                    }
                    else notes.Add("云端 ASR 未返回文字，尝试系统本地识别");
                }
                catch (Exception ex) { notes.Add("云端 ASR 未完成（" + ex.Message + "），尝试本地识别"); }
            }

            if (utterances.Count == 0)
            {
                Toast("正在使用 Windows 本地语音识别转写…");
                try
                {
                    var (u, engineLabel) = await LocalSpeechTranscriber.TranscribeAsync(audioPath, _settings.Options.RecognitionMode);
                    utterances = u;
                    notes.Add($"本地已转写 {u.Count} 句（{engineLabel}）");
                }
                catch (Exception ex)
                {
                    notes.Add(ex.Message);
                }
            }

            if (utterances.Count > 0)
            {
                meeting.Utterances = utterances;
                _store.Upsert(meeting);
                if (_current?.Id == meeting.Id) RenderTranscript();
            }
        }
        finally { _isBusy = false; }

        if (meeting.Utterances.Count > 0 && p != null &&
            (p.AuthStyle == AuthStyle.none || !string.IsNullOrWhiteSpace(p.ApiKey)))
        {
            Toast("原文已就绪，正在生成纪要…");
            try
            {
                var sb = new System.Text.StringBuilder();
                await ChatClient.Stream(p, PromptBuilder.Summary(meeting, _settings.Options), d => sb.Append(d));
                meeting.Summary = sb.ToString();
                meeting.SummaryUpdatedAt = DateTime.UtcNow;
                notes.Add("已生成纪要");
            }
            catch (Exception ex) { notes.Add("纪要生成失败：" + ex.Message); }
            _store.Upsert(meeting);
            if (_current?.Id == meeting.Id) ShowDetail(meeting);
        }
        else if (meeting.Utterances.Count > 0)
        {
            notes.Add("原文已生成；填写模型 API Key 后点「重新生成纪要」即可");
        }

        _meetings = _store.LoadAll();
        RenderList();
        Toast(prefix + "：" + string.Join("；", notes));
    }

    private async void BtnTranscribeAudio_Click(object sender, RoutedEventArgs e)
    {
        if (_current == null) { Toast("请先选择一个会议"); return; }
        if (string.IsNullOrEmpty(_current.AudioFileName)) { Toast("当前会议没有可转写的音频文件"); return; }
        var audioPath = Path.Combine(_store.DirectoryFor(_current.Id), _current.AudioFileName);
        if (!File.Exists(audioPath)) { Toast("找不到录音文件"); return; }
        if (_current.Utterances.Count > 0)
        {
            var confirm = MessageBox.Show("将重新识别这段录音并替换当前全部原文（随后自动生成纪要），是否继续？", "重新识别音频", MessageBoxButton.YesNo, MessageBoxImage.Question);
            if (confirm != MessageBoxResult.Yes) return;
        }
        await TranscribeAndSummarizeAsync(_current, "转写完成");
    }

    // ---- 纪要 / 标题 / 问答 ----
    private async void BtnResummarize_Click(object sender, RoutedEventArgs e)
    {
        if (_current == null) return;
        var p = ActiveProvider;
        if (p == null) { Toast("请先在设置中配置模型服务"); return; }
        Toast("正在生成纪要…");
        try
        {
            var sb = new System.Text.StringBuilder();
            await ChatClient.Stream(p, PromptBuilder.Summary(_current, _settings.Options), d =>
            {
                sb.Append(d);
                Dispatcher.Invoke(() => TxtSummary.Text = sb.ToString());
            });
            _current.Summary = sb.ToString();
            _current.SummaryUpdatedAt = DateTime.UtcNow;
            _current.ProviderName = p.Name; _current.ModelName = p.Model;
            Commit();
            Toast("纪要已更新");
        }
        catch (Exception ex) { Toast("总结失败：" + ex.Message); }
    }

    private async void BtnSuggestTitles_Click(object sender, RoutedEventArgs e)
    {
        if (_current == null) return;
        var p = ActiveProvider;
        if (p == null) { Toast("请先配置模型服务"); return; }
        try
        {
            var raw = await ChatClient.Complete(p, PromptBuilder.Titles(_current));
            var (minutes, transcript) = PromptBuilder.ParseTitles(raw);
            if (!string.IsNullOrWhiteSpace(minutes)) { _current.MinutesTitle = minutes; _current.MinutesTitleMode = TitleMode.custom; }
            if (!string.IsNullOrWhiteSpace(transcript)) { _current.TranscriptTitle = transcript; _current.TranscriptTitleMode = TitleMode.custom; }
            Commit(); ShowDetail(_current);
            Toast("标题已自动概括");
        }
        catch (Exception ex) { Toast("概括失败：" + ex.Message); }
    }

    private async void BtnAsk_Click(object sender, RoutedEventArgs e) => await Ask(TxtQuestion.Text.Trim());
    private async void BtnQuickAsk_Click(object sender, RoutedEventArgs e)
    {
        if (sender is Button b) await Ask(b.Content.ToString() ?? "");
    }
    private async void TxtQuestion_KeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Enter) await Ask(TxtQuestion.Text.Trim());
    }
    private async Task Ask(string q)
    {
        if (_current == null || string.IsNullOrWhiteSpace(q)) return;
        var p = ActiveProvider;
        if (p == null) { Toast("请先配置模型服务"); return; }
        TxtQuestion.Text = "";
        _qa.Add(("user", q));
        _qa.Add(("assistant", "…"));
        RenderQa();
        try
        {
            var sb = new System.Text.StringBuilder();
            await ChatClient.Stream(p, PromptBuilder.QA(_current, q), d =>
            {
                sb.Append(d);
                Dispatcher.Invoke(() =>
                {
                    _qa[^1] = ("assistant", sb.ToString());
                    RenderQa();
                });
            });
            _qa[^1] = ("assistant", sb.ToString());
            RenderQa();
        }
        catch (Exception ex) { _qa[^1] = ("assistant", "问答失败：" + ex.Message); RenderQa(); }
    }

    // ---- 编辑 / 导出 / 设置 ----
    private void TxtSearch_TextChanged(object sender, TextChangedEventArgs e) => RenderList();
    private void Tab_Click(object sender, RoutedEventArgs e)
    {
        if (sender is Button b && b.Tag is string tab) SwitchTab(tab);
    }
    private void CmbTemplate_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_current == null || CmbTemplate.SelectedItem is not ComboBoxItem item || item.Tag is not string id) return;
        if (_current.TemplateId == id) return;
        _current.TemplateId = id; Commit();
    }
    private void TxtMinutesTitle_LostFocus(object sender, RoutedEventArgs e)
    {
        if (_current == null) return;
        _current.MinutesTitle = TxtMinutesTitle.Text.Trim(); _current.MinutesTitleMode = TitleMode.custom; Commit();
    }
    private void TxtTranscriptTitle_LostFocus(object sender, RoutedEventArgs e)
    {
        if (_current == null) return;
        _current.TranscriptTitle = TxtTranscriptTitle.Text.Trim(); _current.TranscriptTitleMode = TitleMode.custom; Commit();
    }
    private void TxtNotes_LostFocus(object sender, RoutedEventArgs e)
    {
        if (_current == null) return;
        _current.Notes = TxtNotes.Text; Commit();
    }
    private void BtnFavorite_Click(object sender, RoutedEventArgs e)
    {
        if (_current == null) return;
        _current.IsFavorite = !_current.IsFavorite; Commit(); ShowDetail(_current);
    }
    private void BtnAddUtterance_Click(object sender, RoutedEventArgs e)
    {
        if (_current == null) return;
        var text = TxtManualUtterance.Text.Trim();
        if (text.Length == 0) return;
        var start = _current.Utterances.Count > 0 ? _current.Utterances[^1].End : 0;
        _current.Utterances.Add(new TranscriptUtterance
        {
            Start = start, End = start + 3, SpeakerId = "S1", Text = text,
            Language = System.Text.RegularExpressions.Regex.IsMatch(text, "[\u3400-\u9FFF]") ? "zh" : "en"
        });
        TxtManualUtterance.Text = "";
        Commit(); RenderTranscript();
    }
    private void BtnImportAttachment_Click(object sender, RoutedEventArgs e)
    {
        if (_current == null) return;
        var dlg = new OpenFileDialog { Title = "选择附件", Filter = "文本/PDF/图片|*.txt;*.md;*.json;*.csv;*.pdf;*.png;*.jpg;*.jpeg|所有文件|*.*" };
        if (dlg.ShowDialog() != true) return;
        try
        {
            var name = Path.GetFileName(dlg.FileName);
            var bytes = File.ReadAllBytes(dlg.FileName);
            var stored = Guid.NewGuid() + "_" + name;
            var dir = Path.Combine(_store.DirectoryFor(_current.Id), "Attachments");
            Directory.CreateDirectory(dir);
            File.WriteAllBytes(Path.Combine(dir, stored), bytes);
            var kind = Path.GetExtension(name).Equals(".pdf", StringComparison.OrdinalIgnoreCase) ? AttachmentKind.pdf
                : bytes.Length < 25 * 1024 * 1024 && (Path.GetExtension(name) is ".txt" or ".md" or ".json" or ".csv") ? AttachmentKind.text
                : System.Text.RegularExpressions.Regex.IsMatch(Path.GetExtension(name), @"\.(png|jpg|jpeg)$", System.Text.RegularExpressions.RegexOptions.IgnoreCase) ? AttachmentKind.image : AttachmentKind.other;
            var text = kind == AttachmentKind.text ? System.Text.Encoding.UTF8.GetString(bytes) : "";
            _current.Attachments.Add(new MeetingAttachment { FileName = name, StoredFileName = stored, Kind = kind, ByteSize = bytes.Length, ExtractedText = text });
            Commit(); RenderAttachments(); Toast("已导入附件");
        }
        catch (Exception ex) { Toast("附件导入失败：" + ex.Message); }
    }
    private void BtnExportPdf_Click(object sender, RoutedEventArgs e)
    {
        if (_current == null) return;
        try { var p = ExportService.ExportPdf(_current, ExportService.PdfKind.Minutes); Toast("已导出：" + p); }
        catch (Exception ex) { Toast("导出失败：" + ex.Message); }
    }
    private void BtnExportMd_Click(object sender, RoutedEventArgs e)
    {
        if (_current == null) return;
        try { Toast("已导出：" + ExportService.ExportMarkdown(_current)); }
        catch (Exception ex) { Toast("导出失败：" + ex.Message); }
    }
    private void BtnExportRtf_Click(object sender, RoutedEventArgs e)
    {
        if (_current == null) return;
        try { Toast("已导出：" + ExportService.ExportRtf(_current)); }
        catch (Exception ex) { Toast("导出失败：" + ex.Message); }
    }
    private void BtnDelete_Click(object sender, RoutedEventArgs e)
    {
        if (_current == null) return;
        var id = _current.Id;
        _store.Delete(id);
        _current = null;
        LoadMeetings();
        Toast("已删除");
    }

    private async void BtnSync_Click(object sender, RoutedEventArgs e)
    {
        var (pushed, pulled, msg) = await AccountSyncService.SyncNow(_settings, _store, _meetings);
        LoadMeetings();
        Toast(msg);
    }

    private void BtnSettings_Click(object sender, RoutedEventArgs e)
    {
        new Views.SettingsWindow(_settings, () => { SettingsStore.Save(_settings); _settings = SettingsStore.Load(); Toast("设置已保存"); }).ShowDialog();
    }

    private void Toast(string msg)
    {
        ToastText.Text = msg;
        ToastBox.Visibility = Visibility.Visible;
        _toastTimer?.Stop();
        _toastTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(3.5) };
        _toastTimer.Tick += (_, _) => { ToastBox.Visibility = Visibility.Collapsed; _toastTimer?.Stop(); };
        _toastTimer.Start();
    }

    // ---- 窗口控制 ----
    private void TitleBar_Drag(object sender, MouseButtonEventArgs e) { if (e.ChangedButton == MouseButton.Left) DragMove(); }
    private void BtnMinimize_Click(object sender, RoutedEventArgs e) => WindowState = WindowState.Minimized;
    private void BtnMaximize_Click(object sender, RoutedEventArgs e) =>
        WindowState = WindowState == WindowState.Maximized ? WindowState.Normal : WindowState.Maximized;
    private void BtnClose_Click(object sender, RoutedEventArgs e) => Close();

    protected override void OnClosing(System.ComponentModel.CancelEventArgs e)
    {
        if (_isRecording)
        {
            e.Cancel = true;
            MessageBox.Show("正在录音中，请先点击「停止并生成纪要」后再关闭窗口，以免丢失录音。", "录音进行中", MessageBoxButton.OK, MessageBoxImage.Information);
            return;
        }
        try { _capture?.Dispose(); } catch { }
        base.OnClosing(e);
    }
}
