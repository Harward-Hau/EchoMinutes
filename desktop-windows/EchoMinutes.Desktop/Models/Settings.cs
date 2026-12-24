namespace EchoMinutes.Desktop.Models;

public enum AuthStyle { bearer, apiKeyHeader, none }

public sealed class ProviderConfig
{
    public string Id { get; set; } = Guid.NewGuid().ToString();
    public string Name { get; set; } = "自定义模型";
    public string BaseURL { get; set; } = "https://api.openai.com/v1";
    public string Model { get; set; } = "gpt-4o-mini";
    public string ApiKey { get; set; } = "";
    public AuthStyle AuthStyle { get; set; } = AuthStyle.bearer;
    public bool SupportsStreaming { get; set; } = true;
    public bool SupportsVision { get; set; } = false;
    public bool IsBuiltIn { get; set; } = false;
    public string AsrEndpoint { get; set; } = "";
    public string AsrModel { get; set; } = "whisper-1";

    public static ProviderConfig MakeSpark() => new()
    {
        Name = "讯飞星火 Spark X2.6",
        BaseURL = "https://maas-api.cn-huabei-1.xf-yun.com/v2",
        Model = "spark-x2.6",
        AuthStyle = AuthStyle.bearer,
        SupportsStreaming = true,
        IsBuiltIn = true
    };

    public bool HasAsr => !string.IsNullOrWhiteSpace(AsrEndpoint) &&
                          (AuthStyle == AuthStyle.none || !string.IsNullOrWhiteSpace(ApiKey));
}

public sealed class RealtimeOptions
{
    public string SummaryLanguage { get; set; } = "chinese";
    public string RecognitionMode { get; set; } = "auto";
    public bool IncognitoMode { get; set; } = false;
    public double SummaryInterval { get; set; } = 20;
}

public sealed class AppSettings
{
    public List<ProviderConfig> Providers { get; set; } = new();
    public string? ActiveProviderID { get; set; }
    public RealtimeOptions Options { get; set; } = new();
    public string SyncBaseURL { get; set; } = "";
    public string SyncToken { get; set; } = "";
    public bool SyncEnabled { get; set; } = false;
}
