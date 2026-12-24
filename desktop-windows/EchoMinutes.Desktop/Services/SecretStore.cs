using System.Security.Cryptography;
using System.Text;

namespace EchoMinutes.Desktop.Services;

/// <summary>API Key 与同步令牌用 Windows DPAPI 按当前用户加密，仅存本机，不随会议/账号同步。</summary>
public static class SecretStore
{
    private static string DirPath => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "EchoMinutes", "Secrets");

    public static void Set(string account, string value)
    {
        Directory.CreateDirectory(DirPath);
        var path = Path.Combine(DirPath, SafeName(account) + ".enc");
        var plain = Encoding.UTF8.GetBytes(value);
        var cipher = ProtectedData.Protect(plain, null, DataProtectionScope.CurrentUser);
        File.WriteAllBytes(path, cipher);
    }

    public static string Get(string account)
    {
        var path = Path.Combine(DirPath, SafeName(account) + ".enc");
        if (!File.Exists(path)) return "";
        try
        {
            var plain = ProtectedData.Unprotect(File.ReadAllBytes(path), null, DataProtectionScope.CurrentUser);
            return Encoding.UTF8.GetString(plain);
        }
        catch { return ""; }
    }

    public static void Delete(string account)
    {
        var path = Path.Combine(DirPath, SafeName(account) + ".enc");
        if (File.Exists(path)) File.Delete(path);
    }

    public static string ProviderKey(string id) => "provider." + id;
    public const string SyncTokenKey = "sync.access_token";

    private static string SafeName(string s) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(s)));
}
