using System.Diagnostics;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Navigation;
using EchoMinutes.Desktop.Models;

namespace EchoMinutes.Desktop.Views;

public partial class SettingsWindow : Window
{
    private readonly AppSettings _settings;
    private readonly Action _onSaved;

    public SettingsWindow(AppSettings settings, Action onSaved)
    {
        InitializeComponent();
        _settings = settings;
        _onSaved = onSaved;
        RenderProviders();
        CmbSummaryLang.SelectedIndex = _settings.Options.SummaryLanguage == "english" ? 1 : 0;
        ChkIncognito.IsChecked = _settings.Options.IncognitoMode;
        TxtSyncUrl.Text = _settings.SyncBaseURL;
        TxtSyncToken.Password = _settings.SyncToken;
        ChkSyncEnabled.IsChecked = _settings.SyncEnabled;
    }

    private void RenderProviders()
    {
        ProviderList.Items.Clear();
        foreach (var p in _settings.Providers)
        {
            var card = new Border { Style = (Style)FindResource("LiquidGlassCard"), Margin = new Thickness(0, 0, 0, 8), Padding = new Thickness(12) };
            var sp = new StackPanel();
            var header = new Grid { Margin = new Thickness(0, 0, 0, 8) };
            header.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            header.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            header.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var radio = new RadioButton
            {
                Content = p.Name, FontSize = 13, FontWeight = FontWeights.SemiBold,
                IsChecked = _settings.ActiveProviderID == p.Id, GroupName = "ActiveProvider",
                VerticalAlignment = VerticalAlignment.Center
            };
            radio.Checked += (_, _) => _settings.ActiveProviderID = p.Id;
            Grid.SetColumn(radio, 0);
            header.Children.Add(radio);
            if (!p.IsBuiltIn)
            {
                var del = new Button { Content = "删除", Style = (Style)FindResource("GlassTonalButton"), Padding = new Thickness(8, 3, 8, 3), HorizontalAlignment = HorizontalAlignment.Right };
                del.Click += (_, _) => { _settings.Providers.Remove(p); RenderProviders(); };
                Grid.SetColumn(del, 2);
                header.Children.Add(del);
            }
            sp.Children.Add(header);

            void AddField(string label, string value, Action<string> onChange, bool password = false)
            {
                sp.Children.Add(new TextBlock { Text = label, FontSize = 10, Foreground = (Brush)FindResource("EmMuted"), Margin = new Thickness(0, 4, 0, 2) });
                if (password)
                {
                    var box = new PasswordBox { Password = value, Margin = new Thickness(0, 0, 0, 4) };
                    box.PasswordChanged += (_, _) => onChange(box.Password);
                    sp.Children.Add(box);
                }
                else
                {
                    var box = new TextBox { Text = value, Style = (Style)FindResource("EmInput"), Margin = new Thickness(0, 0, 0, 4) };
                    box.TextChanged += (_, _) => onChange(box.Text);
                    sp.Children.Add(box);
                }
            }
            AddField("Base URL 或完整 /chat/completions", p.BaseURL, v => p.BaseURL = v);
            AddField("模型名称", p.Model, v => p.Model = v);
            AddField("API Key（仅本机加密保存）", p.ApiKey, v => p.ApiKey = v, password: true);
            AddField("ASR 接口（可选，导入本地录音转写，兼容 OpenAI /audio/transcriptions）", p.AsrEndpoint, v => p.AsrEndpoint = v);
            AddField("ASR 模型名", p.AsrModel, v => p.AsrModel = v);
            card.Child = sp;
            ProviderList.Items.Add(card);
        }
    }

    private void BtnAddProvider_Click(object sender, RoutedEventArgs e)
    {
        _settings.Providers.Add(new ProviderConfig { Name = "自定义模型" });
        RenderProviders();
    }

    private void BtnSave_Click(object sender, RoutedEventArgs e)
    {
        _settings.Options.SummaryLanguage = (CmbSummaryLang.SelectedItem as ComboBoxItem)?.Tag?.ToString() ?? "chinese";
        _settings.Options.IncognitoMode = ChkIncognito.IsChecked == true;
        _settings.SyncBaseURL = TxtSyncUrl.Text.Trim();
        _settings.SyncToken = TxtSyncToken.Password;
        _settings.SyncEnabled = ChkSyncEnabled.IsChecked == true;
        if (_settings.Providers.Count == 0) _settings.Providers.Add(ProviderConfig.MakeSpark());
        if (string.IsNullOrEmpty(_settings.ActiveProviderID)) _settings.ActiveProviderID = _settings.Providers[0].Id;
        _onSaved();
        Close();
    }

    private void BtnCancel_Click(object sender, RoutedEventArgs e) => Close();

    private void Link_RequestNavigate(object sender, RequestNavigateEventArgs e)
    {
        try { Process.Start(new ProcessStartInfo(e.Uri.AbsoluteUri) { UseShellExecute = true }); }
        catch { /* 无默认浏览器时静默忽略 */ }
        e.Handled = true;
    }
}
