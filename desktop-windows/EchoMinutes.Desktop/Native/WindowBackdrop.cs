using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;

namespace EchoMinutes.Desktop.Native;

/// <summary>Windows 11 原生 Mica / Acrylic 系统玻璃材质，Windows 10 自动降级为半透明玻璃。</summary>
public static class WindowBackdrop
{
    private const int DWMWA_SYSTEMBACKDROP_TYPE = 38;
    private const int DWMWA_USE_IMMERSIVE_DARK_MODE = 20;
    private const int DWMSBT_MAINWINDOW = 2;  // Mica
    private const int DWMSBT_TRANSIENTWINDOW = 3; // Acrylic

    [DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);

    public static void Apply(Window window, bool dark = false)
    {
        var hwnd = new WindowInteropHelper(window).Handle;
        if (hwnd == IntPtr.Zero)
        {
            window.SourceInitialized += (_, _) => Apply(window, dark);
            return;
        }
        try
        {
            int darkVal = dark ? 1 : 0;
            DwmSetWindowAttribute(hwnd, DWMWA_USE_IMMERSIVE_DARK_MODE, ref darkVal, sizeof(int));
            // Win11 上启用 Mica（原生云母玻璃），失败则忽略由 WPF 渐变玻璃兜底
            int backdrop = IsWindows11OrGreater() ? DWMSBT_MAINWINDOW : DWMSBT_TRANSIENTWINDOW;
            DwmSetWindowAttribute(hwnd, DWMWA_SYSTEMBACKDROP_TYPE, ref backdrop, sizeof(int));
        }
        catch { /* 系统不支持时由 WPF 玻璃样式兜底 */ }

        // 让窗口背景透明以透出 Mica/Acrylic
        var hwndSource = HwndSource.FromHwnd(hwnd);
        if (hwndSource != null)
        {
            hwndSource.CompositionTarget.BackgroundColor = Colors.Transparent;
        }
        window.Background = Brushes.Transparent;
    }

    private static bool IsWindows11OrGreater()
    {
        try
        {
            var build = Environment.OSVersion.Version.Build;
            return Environment.OSVersion.Version.Major >= 10 && build >= 22000;
        }
        catch { return false; }
    }
}
