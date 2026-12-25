using System.Diagnostics;
using NAudio.Wave;

namespace EchoMinutes.Desktop.Services;

/// <summary>
/// Windows 麦克风录音：使用 NAudio WaveInEvent 采集 16kHz / 16bit / 单声道 PCM，
/// 实时回调归一化电平（0~1），停止后一次性写出标准 WAV 文件。
/// </summary>
public sealed class AudioCapture : IDisposable
{
    private WaveInEvent? _waveIn;
    private MemoryStream? _pcm;
    private Stopwatch? _clock;
    private bool _running;

    public Action<float>? OnLevel { get; set; }
    public double ElapsedSeconds => _clock?.Elapsed.TotalSeconds ?? 0;
    public bool IsRecording => _running;

    public void Start()
    {
        if (_running) return;
        _pcm = new MemoryStream();
        _clock = Stopwatch.StartNew();
        _waveIn = new WaveInEvent
        {
            WaveFormat = new WaveFormat(16000, 16, 1),
            BufferMilliseconds = 100
        };
        _waveIn.DataAvailable += (_, e) =>
        {
            if (!_running || _pcm == null) return;
            lock (_pcm)
            {
                _pcm.Write(e.Buffer, 0, e.BytesRecorded);
            }
            double sum = 0;
            int samples = e.BytesRecorded / 2;
            for (int i = 0; i < samples; i++)
            {
                short v = BitConverter.ToInt16(e.Buffer, i * 2);
                sum += (v / 32768.0) * (v / 32768.0);
            }
            double rms = samples > 0 ? Math.Sqrt(sum / samples) : 0;
            double db = rms > 1e-6 ? 20 * Math.Log10(rms) : -60;
            float level = (float)Math.Clamp((db + 50) / 45.0, 0, 1);
            OnLevel?.Invoke(level);
        };
        _waveIn.StartRecording();
        _running = true;
    }

    /// <summary>停止录音并把 PCM 数据写成标准 WAV 文件，返回时长（秒）。</summary>
    public double StopToFile(string outputPath)
    {
        if (!_running) return ElapsedSeconds;
        _running = false;
        try { _waveIn?.StopRecording(); } catch { /* ignore */ }
        try { _waveIn?.Dispose(); } catch { /* ignore */ }
        _waveIn = null;
        _clock?.Stop();

        byte[] data;
        lock (_pcm!)
        {
            data = _pcm.ToArray();
        }
        var format = new WaveFormat(16000, 16, 1);
        using (var writer = new WaveFileWriter(outputPath, format))
        {
            writer.Write(data, 0, data.Length);
        }
        _pcm?.Dispose();
        _pcm = null;
        return data.Length / 32000.0; // 16kHz * 2 bytes per sample
    }

    public void Dispose()
    {
        if (_running)
        {
            _running = false;
            try { _waveIn?.StopRecording(); } catch { }
        }
        try { _waveIn?.Dispose(); } catch { }
        _waveIn = null;
        _pcm?.Dispose();
        _pcm = null;
    }
}
