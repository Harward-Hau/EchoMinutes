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

    // ---- 导入本地录音 ----
    private async void BtnImportAudio_Click(object sender, RoutedEventArgs e)
    {
        var dlg = new OpenFileDialog
        {
            Title = "选择本地录音文件",
            Filter = "音频文件|*.m4a;*.mp3;*.wav;*.aac;*.flac;*.ogg;*.wma|所有文件|*.*"
        };
        if (dlg.ShowDialog() != true) return;
        var src = dlg.FileName;
        Toast("正在导入并转写…");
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
            var note = "";

            if (p != null && p.HasAsr)
            {
                var (utterances, lang) = await ChatClient.Transcribe(p, dest, Path.GetFileName(src));
                meeting.Utterances = utterances;
                note = $"已转写 {utterances.Count} 句（{lang}）";
            }
            else note = "已保存音频；未配置 ASR 接口，可手动补录原文或基于笔记总结。";

            if (meeting.Utterances.Count > 0 && p != null)
            {
                try
                {
                    var sb = new System.Text.StringBuilder();
                    await ChatClient.Stream(p, PromptBuilder.Summary(meeting, _settings.Options), d => sb.Append(d));
                    meeting.Summary = sb.ToString();
                    meeting.SummaryUpdatedAt = DateTime.UtcNow;
                    note += "；已生成纪要";
                }
                catch (Exception ex) { note += "；纪要生成失败：" + ex.Message; }
            }
            _store.Upsert(meeting);
            _meetings = _store.LoadAll();
            RenderList();
            Select(meeting.Id);
            Toast("导入完成：" + note);
        }
        catch (Exception ex) { Toast("导入失败：" + ex.Message); }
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
}
