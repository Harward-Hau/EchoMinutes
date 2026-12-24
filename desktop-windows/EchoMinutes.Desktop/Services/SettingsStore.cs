using System.Text.Json;
using EchoMinutes.Desktop.Models;

namespace EchoMinutes.Desktop.Services;

/// <summary>设置持久化（脱敏，API Key 由 SecretStore 单独加密保存）。</summary>
public static class SettingsStore
{
    private static string FilePath => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "EchoMinutes", "settings.json");

    public static AppSettings Load()
    {
        if (!File.Exists(FilePath)) return Default();
        try
        {
            var s = JsonSerializer.Deserialize<AppSettings>(File.ReadAllText(FilePath), ContractJson.Options) ?? Default();
            if (s.Providers.Count == 0) s.Providers.Add(ProviderConfig.MakeSpark());
            foreach (var p in s.Providers) p.ApiKey = SecretStore.Get(SecretStore.ProviderKey(p.Id));
            return s;
        }
        catch { return Default(); }
    }

    public static void Save(AppSettings s)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(FilePath)!);
        foreach (var p in s.Providers) SecretStore.Set(SecretStore.ProviderKey(p.Id), p.ApiKey);
        SecretStore.Set(SecretStore.SyncTokenKey, s.SyncToken);
        var safe = new AppSettings
        {
            ActiveProviderID = s.ActiveProviderID,
            Options = s.Options,
            SyncBaseURL = s.SyncBaseURL,
            SyncEnabled = s.SyncEnabled,
            Providers = s.Providers.Select(p => new ProviderConfig
            {
                Id = p.Id, Name = p.Name, BaseURL = p.BaseURL, Model = p.Model,
                AuthStyle = p.AuthStyle, SupportsStreaming = p.SupportsStreaming,
                SupportsVision = p.SupportsVision, IsBuiltIn = p.IsBuiltIn,
                AsrEndpoint = p.AsrEndpoint, AsrModel = p.AsrModel, ApiKey = ""
            }).ToList()
        };
        File.WriteAllText(FilePath, JsonSerializer.Serialize(safe, ContractJson.Options));
    }

    private static AppSettings Default()
    {
        var spark = ProviderConfig.MakeSpark();
        return new AppSettings { Providers = new() { spark }, ActiveProviderID = spark.Id };
    }
}
