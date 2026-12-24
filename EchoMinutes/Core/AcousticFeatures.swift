import Foundation

// MARK: - 音频基础度量

enum AudioMath {
    static func rmsDecibels(_ samples: [Float]) -> Float {
        guard !samples.isEmpty else { return -80 }
        var sum: Float = 0
        for sample in samples {
            sum += sample * sample
        }
        let rms = sqrtf(sum / Float(samples.count))
        return 20 * log10f(max(rms, 1e-7))
    }

    /// 将 dBFS 映射到 0...1，用于界面电平显示。
    static func normalizedLevel(_ decibels: Float) -> Float {
        max(0, min(1, (decibels + 55) / 45))
    }
}

// MARK: - 纯 Swift 基 2 FFT

struct Radix2FFT {
    /// 输入长度必须为 2 的幂；返回前一半频点的幅度谱。
    static func magnitudes(_ input: [Float]) -> [Float] {
        let n = input.count
        guard n >= 2, n & (n - 1) == 0 else { return [] }
        var real = input
        var imag = [Float](repeating: 0, count: n)

        // 位反转排列
        var j = 0
        for i in 1..<n {
            var bit = n >> 1
            while (j & bit) != 0 {
                j ^= bit
                bit >>= 1
            }
            j ^= bit
            if i < j {
                real.swapAt(i, j)
                imag.swapAt(i, j)
            }
        }

        var length = 2
        while length <= n {
            let angle = -2 * Float.pi / Float(length)
            let wLengthReal = cosf(angle)
            let wLengthImag = sinf(angle)
            var blockStart = 0
            while blockStart < n {
                var wReal: Float = 1
                var wImag: Float = 0
                let half = length / 2
                for k in 0..<half {
                    let evenIndex = blockStart + k
                    let oddIndex = evenIndex + half
                    let oddReal = real[oddIndex] * wReal - imag[oddIndex] * wImag
                    let oddImag = real[oddIndex] * wImag + imag[oddIndex] * wReal
                    let evenReal = real[evenIndex]
                    let evenImag = imag[evenIndex]
                    real[evenIndex] = evenReal + oddReal
                    imag[evenIndex] = evenImag + oddImag
                    real[oddIndex] = evenReal - oddReal
                    imag[oddIndex] = evenImag - oddImag
                    let nextReal = wReal * wLengthReal - wImag * wLengthImag
                    let nextImag = wReal * wLengthImag + wImag * wLengthReal
                    wReal = nextReal
                    wImag = nextImag
                }
                blockStart += length
            }
            length <<= 1
        }

        var result = [Float](repeating: 0, count: n / 2)
        let scale = 1 / Float(n)
        for i in 0..<(n / 2) {
            result[i] = sqrtf(real[i] * real[i] + imag[i] * imag[i]) * scale
        }
        return result
    }
}

// MARK: - 声学特征（MFCC + 基频 + 频谱亮度）

enum AcousticFeatureExtractor {
    private static let targetSampleRate: Float = 16000
    private static let fftSize = 512
    private static let hopSize = 512
    private static let melBands = 26
    private static let mfccCount = 12

    private struct MelFilter {
        let startBin: Int
        let weights: [Float]
    }

    /// 15 维特征：12 维 MFCC + 基频归一化 + 浊音度 + 频谱亮度。
    static let featureDimension = 15

    private static let melFilters: [MelFilter] = buildMelFilters()

    static func extract(samples: [Float], sampleRate: Double) -> [Double]? {
        guard sampleRate > 0 else { return nil }
        let resampled = resample(samples, from: Float(sampleRate), to: targetSampleRate)
        guard resampled.count >= fftSize else { return nil }
        guard AudioMath.rmsDecibels(resampled) > -55 else { return nil }

        var mfccSum = [Double](repeating: 0, count: mfccCount)
        var brightnessSum: Double = 0
        var frames = 0
        var start = 0
        while start + fftSize <= resampled.count && frames < 10 {
            var frame = Array(resampled[start..<(start + fftSize)])
            for i in 0..<fftSize {
                let window = 0.54 - 0.46 * cosf(2 * Float.pi * Float(i) / Float(fftSize - 1))
                frame[i] *= window
            }
            let spectrum = Radix2FFT.magnitudes(frame)
            if !spectrum.isEmpty {
                let coefficients = mfcc(from: spectrum)
                for i in 0..<mfccCount {
                    mfccSum[i] += coefficients[i]
                }
                var weighted: Float = 0
                var total: Float = 0
                for (bin, magnitude) in spectrum.enumerated() {
                    let frequency = Float(bin) * targetSampleRate / Float(fftSize)
                    weighted += frequency * magnitude
                    total += magnitude
                }
                if total > 1e-9 {
                    brightnessSum += Double(weighted / total / 4000)
                }
                frames += 1
            }
            start += hopSize
        }
        guard frames > 0 else { return nil }

        var features = mfccSum.map { ($0 / Double(frames)) * 0.45 }
        let pitch = estimatePitch(resampled)
        let pitchNorm: Double
        if pitch.voicing > 0.3 && pitch.hz > 0 {
            pitchNorm = log2(Double(pitch.hz) / 120.0) * 1.8
        } else {
            pitchNorm = 0
        }
        features.append(pitchNorm)
        features.append(Double(pitch.voicing) * 0.5)
        features.append((brightnessSum / Double(frames)) * 1.5)

        while features.count < featureDimension {
            features.append(0)
        }
        return Array(features.prefix(featureDimension))
    }

    private static func resample(_ samples: [Float], from source: Float, to target: Float) -> [Float] {
        guard !samples.isEmpty, source > 0 else { return [] }
        if abs(source - target) < 1 { return samples }
        let ratio = Double(source / target)
        let outputCount = Int(Double(samples.count) / ratio)
        guard outputCount > 1 else { return [] }
        var output = [Float](repeating: 0, count: outputCount)
        for i in 0..<outputCount {
            let position = Double(i) * ratio
            let index = min(Int(position), samples.count - 1)
            let next = min(index + 1, samples.count - 1)
            let fraction = Float(position - Double(index))
            output[i] = samples[index] + (samples[next] - samples[index]) * fraction
        }
        return output
    }

    private static func mfcc(from spectrum: [Float]) -> [Double] {
        var logEnergies = [Double](repeating: 0, count: melBands)
        for (index, filter) in melFilters.enumerated() {
            var energy: Float = 0
            for (offset, weight) in filter.weights.enumerated() {
                let bin = filter.startBin + offset
                if bin >= 0 && bin < spectrum.count {
                    let magnitude = spectrum[bin]
                    energy += magnitude * magnitude * weight
                }
            }
            logEnergies[index] = Double(logf(max(energy, 1e-10)))
        }

        let scale = sqrt(2.0 / Double(melBands))
        var coefficients = [Double](repeating: 0, count: mfccCount)
        for i in 1...mfccCount {
            var sum = 0.0
            for m in 0..<melBands {
                sum += logEnergies[m] * cos(Double.pi * Double(i) * (Double(m) + 0.5) / Double(melBands))
            }
            coefficients[i - 1] = sum * scale
        }
        return coefficients
    }

    private static func estimatePitch(_ samples: [Float]) -> (hz: Float, voicing: Float) {
        let sampleRate: Float = targetSampleRate
        let minLag = 45
        let maxLag = 280
        let frameLength = 640
        let hop = 320
        var detections: [(pitch: Float, correlation: Float)] = []
        var start = 0

        while start + frameLength <= samples.count && detections.count < 6 {
            let frame = Array(samples[start..<(start + frameLength)])
            var mean: Float = 0
            for value in frame { mean += value }
            mean /= Float(frameLength)
            let centered = frame.map { $0 - mean }
            var energy0: Float = 0
            for value in centered { energy0 += value * value }

            if energy0 > 1e-5 {
                var bestLag = 0
                var bestCorrelation: Float = 0
                for lag in minLag...maxLag {
                    var correlation: Float = 0
                    var energyLag: Float = 0
                    let limit = frameLength - lag
                    for i in 0..<limit {
                        let a = centered[i]
                        let b = centered[i + lag]
                        correlation += a * b
                        energyLag += b * b
                    }
                    let normalized = correlation / (sqrtf(energy0 * energyLag) + 1e-9)
                    if normalized > bestCorrelation {
                        bestCorrelation = normalized
                        bestLag = lag
                    }
                }
                if bestLag > 0 && bestCorrelation > 0.45 {
                    detections.append((sampleRate / Float(bestLag), bestCorrelation))
                }
            }
            start += hop
        }

        guard !detections.isEmpty else { return (0, 0) }
        let sortedPitches = detections.map(\.pitch).sorted()
        let median = sortedPitches[sortedPitches.count / 2]
        let averageCorrelation = detections.map(\.correlation).reduce(0, +) / Float(detections.count)
        return (median, averageCorrelation)
    }

    private static func buildMelFilters() -> [MelFilter] {
        let half = fftSize / 2
        let minMel = hzToMel(100)
        let maxMel = hzToMel(7600)
        let pointCount = melBands + 2
        var centers = [Float](repeating: 0, count: pointCount)
        for i in 0..<pointCount {
            let mel = minMel + (maxMel - minMel) * Float(i) / Float(pointCount - 1)
            let hz = melToHz(mel)
            centers[i] = hz * Float(fftSize) / targetSampleRate
        }

        var filters: [MelFilter] = []
        for m in 0..<melBands {
            let left = centers[m]
            let center = centers[m + 1]
            let right = centers[m + 2]
            let start = max(0, Int(floorf(left)))
            let end = min(half - 1, Int(ceilf(right)))
            guard end >= start else {
                let nearest = min(max(Int(center.rounded()), 0), half - 1)
                filters.append(MelFilter(startBin: nearest, weights: [1]))
                continue
            }
            var weights: [Float] = []
            for bin in start...end {
                let value = Float(bin)
                let weight: Float
                if value <= center {
                    weight = (value - left) / max(center - left, 0.001)
                } else {
                    weight = (right - value) / max(right - center, 0.001)
                }
                weights.append(max(0, weight))
            }
            if weights.allSatisfy({ $0 == 0 }) {
                let nearest = min(max(Int(center.rounded()), 0), half - 1)
                filters.append(MelFilter(startBin: nearest, weights: [1]))
            } else {
                filters.append(MelFilter(startBin: start, weights: weights))
            }
        }
        return filters
    }

    private static func hzToMel(_ hz: Float) -> Float {
        2595 * log10f(1 + hz / 700)
    }

    private static func melToHz(_ mel: Float) -> Float {
        700 * (powf(10, mel / 2595) - 1)
    }
}
