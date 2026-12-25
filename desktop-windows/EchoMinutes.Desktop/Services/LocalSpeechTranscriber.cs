using System.Globalization;
using System.Speech.Recognition;
using EchoMinutes.Desktop.Models;
using NAudio.Wave;

namespace EchoMinutes.Desktop.Services;

/// <summary>
/// Windows 本地语音识别兜底：先用 NAudio 将任意常见音频格式解码重采样为 16kHz 单声道 16bit PCM，
/// 再按 30 秒切片交给系统 SpeechRecognitionEngine（DictationGrammar）异步连续识别，聚合成带时间戳的逐句原文。
/// 不依赖任何云端 ASR 接口或 API Key，只依赖系统已安装的中文/英文语音识别语言包。
/// </summary>
public static class LocalSpeechTranscriber
{
    private const int SampleRate = 16000;
    private const double ChunkSeconds = 30;

    public static async Task<(List<TranscriptUtterance> Utterances, string Note)> TranscribeAsync(
        string audioPath, string recognitionMode = "auto")
    {
        if (!File.Exists(audioPath) || new FileInfo(audioPath).Length == 0)
            throw new Exception("音频文件不存在或为空。");

        var installed = SpeechRecognitionEngine.InstalledRecognizers();
        if (installed.Count == 0)
            throw new Exception("Windows 未安装语音识别语言包。可在「设置 → 时间和语言 → 语音」中添加中文或英文语音包；或在模型服务里配置 OpenAI 兼容的 ASR 接口使用云端转写。");

        return await Task.Run(() => RunRecognitionAsync(audioPath, recognitionMode, installed));
    }

    private static async Task<(List<TranscriptUtterance>, string)> RunRecognitionAsync(
        string audioPath, string mode, IList<RecognizerInfo> installed)
    {
        var tempDir = Path.Combine(Path.GetTempPath(), "EchoMinutesLocalASR", Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(tempDir);
        try
        {
            string pcmPath = Path.Combine(tempDir, "decoded.wav");
            DecodeToPcm16kWav(audioPath, pcmPath);

            byte[] pcm;
            using (var r = new WaveFileReader(pcmPath))
            {
                pcm = new byte[r.Length];
                int totalRead = 0;
                while (totalRead < pcm.Length)
                {
                    int n = r.Read(pcm, totalRead, pcm.Length - totalRead);
                    if (n <= 0) break;
                    totalRead += n;
                }
            }

            int bytesPerSecond = SampleRate * 2;
            int chunkBytes = (int)(ChunkSeconds * bytesPerSecond);
            int totalChunks = Math.Max(1, (int)Math.Ceiling(pcm.Length / (double)chunkBytes));

            RecognizerInfo chosen;
            if (mode == "english")
                chosen = installed.FirstOrDefault(r => r.Culture.Name.StartsWith("en", StringComparison.OrdinalIgnoreCase)) ?? installed[0];
            else
                chosen = installed.FirstOrDefault(r => r.Culture.Name.StartsWith("zh", StringComparison.OrdinalIgnoreCase))
                       ?? installed.FirstOrDefault(r => r.Culture.Name.StartsWith("en", StringComparison.OrdinalIgnoreCase)) ?? installed[0];

            var pieces = new List<(string Text, double Start, double End)>();
            using var engine = new SpeechRecognitionEngine(chosen);
            engine.LoadGrammar(new DictationGrammar());

            for (int i = 0; i < totalChunks; i++)
            {
                int startByte = i * chunkBytes;
                int len = Math.Min(chunkBytes, pcm.Length - startByte);
                if (len <= 0) break;
                double offsetSec = startByte / (double)bytesPerSecond;
                double sliceDur = len / (double)bytesPerSecond;
                string sliceFile = Path.Combine(tempDir, $"slice_{i}.wav");
                WriteWavFile(sliceFile, pcm, startByte, len);

                var texts = await RecognizeSliceAsync(engine, sliceFile, TimeSpan.FromSeconds(45));
                if (texts.Count > 0)
                {
                    int totalChars = texts.Sum(t => t.Length);
                    double cursor = offsetSec;
                    foreach (var t in texts)
                    {
                        double dur = sliceDur * (t.Length / (double)Math.Max(1, totalChars));
                        pieces.Add((t, cursor, cursor + dur));
                        cursor += dur;
                    }
                }
            }

            if (pieces.Count == 0)
                throw new Exception($"Windows 系统语音识别（{chosen.Culture.DisplayName}）未从音频中识别出清晰人声。" +
                    "请确认音频语言与系统语音包一致；也可在「设置 → 模型服务」配置云端 ASR 接口后重试。");

            var utterances = new List<TranscriptUtterance>();
            var sb = new System.Text.StringBuilder();
            double start = pieces[0].Start, end = pieces[0].End;
            void Flush()
            {
                var text = sb.ToString().Trim();
                if (!string.IsNullOrWhiteSpace(text))
                    utterances.Add(new TranscriptUtterance
                    {
                        Start = Math.Round(start, 2), End = Math.Round(Math.Max(end, start + 0.5), 2),
                        SpeakerId = "S1", Text = text, Language = DetectLang(text)
                    });
                sb.Clear();
            }
            foreach (var (t, s, e) in pieces)
            {
                if (sb.Length >= 28) { Flush(); start = s; }
                else if (sb.Length == 0) { start = s; }
                sb.Append(t);
                end = e;
            }
            Flush();

            return (utterances.OrderBy(u => u.Start).ToList(), $"Windows 本地识别（{chosen.Culture.Name}）");
        }
        catch (Exception ex)
        {
            if (ex.Message.StartsWith("Windows")) throw;
            throw new Exception("Windows 本地识别失败：" + ex.Message);
        }
        finally
        {
            try { Directory.Delete(tempDir, true); } catch { /* ignore */ }
        }
    }

    private static async Task<List<string>> RecognizeSliceAsync(SpeechRecognitionEngine engine, string sliceFile, TimeSpan timeout)
    {
        var output = new List<string>();
        var tcs = new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);

        void OnRecognized(object? s, SpeechRecognizedEventArgs e)
        {
            var text = e.Result?.Text?.Trim();
            if (!string.IsNullOrEmpty(text)) lock (output) output.Add(text);
        }
        void OnCompleted(object? s, RecognizeCompletedEventArgs e) => tcs.TrySetResult(true);

        engine.SpeechRecognized += OnRecognized;
        engine.RecognizeCompleted += OnCompleted;
        try
        {
            engine.SetInputToWaveFile(sliceFile);
            engine.RecognizeAsync(RecognizeMode.Multiple);
            await Task.WhenAny(tcs.Task, Task.Delay(timeout)).ConfigureAwait(false);
            engine.RecognizeAsyncCancel();
        }
        catch { /* 单片识别异常忽略 */ }
        finally
        {
            engine.SpeechRecognized -= OnRecognized;
            engine.RecognizeCompleted -= OnCompleted;
        }
        lock (output) return output.ToList();
    }

    private static void DecodeToPcm16kWav(string inputPath, string outputPath)
    {
        using var reader = new MediaFoundationReader(inputPath);
        using var resampler = new MediaFoundationResampler(reader, new WaveFormat(SampleRate, 16, 1)) { ResamplerQuality = 60 };
        var pcmProvider = resampler.ToSampleProvider().ToWaveProvider16();
        using var writer = new WaveFileWriter(outputPath, new WaveFormat(SampleRate, 16, 1));
        var buffer = new byte[SampleRate * 4];
        int read;
        while ((read = pcmProvider.Read(buffer, 0, buffer.Length)) > 0)
            writer.Write(buffer, 0, read);
        if (writer.Length <= 44) throw new Exception("无法从音频中解码出有效的声音数据（格式可能不受 Windows 解码器支持）。");
    }

    private static void WriteWavFile(string path, byte[] pcm, int offset, int length)
    {
        using var fs = File.Create(path);
        using var bw = new BinaryWriter(fs);
        int byteRate = SampleRate * 2;
        bw.Write(System.Text.Encoding.ASCII.GetBytes("RIFF"));
        bw.Write(36 + length);
        bw.Write(System.Text.Encoding.ASCII.GetBytes("WAVEfmt "));
        bw.Write(16); bw.Write((short)1); bw.Write((short)1);
        bw.Write(SampleRate); bw.Write(byteRate); bw.Write((short)2); bw.Write((short)16);
        bw.Write(System.Text.Encoding.ASCII.GetBytes("data"));
        bw.Write(length);
        bw.Write(pcm, offset, length);
    }

    private static string DetectLang(string text)
    {
        int han = 0, latin = 0;
        foreach (char c in text)
        {
            if (c >= 0x4E00 && c <= 0x9FFF) han++;
            else if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')) latin++;
        }
        if (han > 0 && latin > 0) return "mixed";
        return han > 0 ? "zh" : latin > 0 ? "en" : "und";
    }
}
