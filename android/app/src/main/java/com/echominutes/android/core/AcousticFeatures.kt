package com.echominutes.android.core

import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.log10
import kotlin.math.pow
import kotlin.math.sqrt

/**
 * 端侧说话人区分的 15 维声学特征（12 维 MFCC + 基频归一化 + 浊音度 + 频谱亮度）。
 * 与 iOS AcousticFeatureExtractor 对齐，供 OnlineSpeakerDiarizer 在线聚类。
 */
object AcousticFeatureExtractor {
    const val featureDimension = 15

    fun extract(samples: FloatArray, sampleRate: Double): DoubleArray? {
        if (samples.size < 512) return null
        val frameSize = 512
        val hop = 256
        val mfccAcc = DoubleArray(12)
        var frames = 0
        var voicedFrames = 0
        var f0Sum = 0.0
        var centroidSum = 0.0
        var energySum = 0.0

        val hamming = DoubleArray(frameSize) { i ->
            0.54 - 0.46 * cos(2.0 * Math.PI * i / (frameSize - 1))
        }
        val melFilters = buildMelFilterBank(12, frameSize, sampleRate)

        var start = 0
        while (start + frameSize <= samples.size) {
            val window = DoubleArray(frameSize) { i -> samples[start + i].toDouble() * hamming[i] }
            var energy = 0.0
            for (v in window) energy += v * v
            energy /= frameSize
            energySum += energy
            if (energy < 1e-8) { start += hop; continue }

            val spectrum = magnitudeSpectrum(window)
            var num = 0.0
            var den = 0.0
            for (k in spectrum.indices) {
                val f = k * sampleRate / frameSize
                num += f * spectrum[k]
                den += spectrum[k]
            }
            if (den > 1e-9) centroidSum += num / den

            // 简易自相关估计基频
            val f0 = estimateF0(samples, start, frameSize, sampleRate)
            if (f0 > 0) {
                f0Sum += f0
                voicedFrames++
            }

            val melEnergies = DoubleArray(melFilters.size) { m ->
                var s = 0.0
                for (k in spectrum.indices) s += spectrum[k] * melFilters[m][k]
                log10(s + 1e-10)
            }
            val dct = dct2(melEnergies)
            for (i in 0 until 12) mfccAcc[i] += dct[i]
            frames++
            start += hop
        }
        if (frames == 0) return null

        val result = DoubleArray(featureDimension)
        for (i in 0 until 12) result[i] = mfccAcc[i] / frames
        result[12] = if (voicedFrames > 0) log10(f0Sum / voicedFrames + 1.0) else 0.0
        result[13] = voicedFrames.toDouble() / frames
        result[14] = centroidSum / frames / (sampleRate / 2.0)
        return result
    }

    private fun magnitudeSpectrum(window: DoubleArray): DoubleArray {
        val n = window.size
        val half = n / 2 + 1
        val re = DoubleArray(n)
        val im = DoubleArray(n)
        // 位反转排列
        var j = 0
        for (i in 1 until n) {
            var bit = n shr 1
            while (j and bit != 0) { j = j xor bit; bit = bit shr 1 }
            j = j xor bit
            if (i < j) {
                val tr = re[i]; re[i] = re[j]; re[j] = tr
                val ti = im[i]; im[i] = im[j]; im[j] = ti
            }
        }
        // Cooley-Tukey FFT
        var len = 2
        while (len <= n) {
            val ang = -2.0 * Math.PI / len
            val wRe = cos(ang)
            val wIm = kotlin.math.sin(ang)
            var i = 0
            while (i < n) {
                var uRe = 1.0
                var uIm = 0.0
                for (k in 0 until len / 2) {
                    val tRe = re[i + k + len / 2] * uRe - im[i + k + len / 2] * uIm
                    val tIm = re[i + k + len / 2] * uIm + im[i + k + len / 2] * uRe
                    re[i + k + len / 2] = re[i + k] - tRe
                    im[i + k + len / 2] = im[i + k] - tIm
                    re[i + k] += tRe
                    im[i + k] += tIm
                    val nRe = uRe * wRe - uIm * wIm
                    uIm = uRe * wIm + uIm * wRe
                    uRe = nRe
                }
                i += len
            }
            len shl 1
        }
        return DoubleArray(half) { k -> sqrt(re[k] * re[k] + im[k] * im[k]) }
    }

    private fun buildMelFilterBank(count: Int, frameSize: Int, sampleRate: Double): List<DoubleArray> {
        val bins = frameSize / 2 + 1
        fun hzToMel(hz: Double) = 2595.0 * log10(1.0 + hz / 700.0)
        fun melToHz(mel: Double) = 700.0 * (10.0.pow(mel / 2595.0) - 1.0)
        val minMel = hzToMel(80.0)
        val maxMel = hzToMel(minOf(sampleRate / 2.0, 7600.0))
        val filters = mutableListOf<DoubleArray>()
        for (m in 0 until count) {
            val left = melToHz(minMel + (maxMel - minMel) * (m - 1) / (count + 1))
            val center = melToHz(minMel + (maxMel - minMel) * m / (count + 1))
            val right = melToHz(minMel + (maxMel - minMel) * (m + 1) / (count + 1))
            val startBin = ((left / sampleRate) * frameSize).toInt().coerceIn(0, bins - 1)
            val centerBin = ((center / sampleRate) * frameSize).toInt().coerceIn(0, bins - 1)
            val endBin = ((right / sampleRate) * frameSize).toInt().coerceIn(0, bins - 1)
            val row = DoubleArray(bins)
            for (k in startBin..centerBin) {
                if (centerBin > startBin) row[k] = (k - startBin).toDouble() / (centerBin - startBin)
            }
            for (k in centerBin..endBin) {
                if (endBin > centerBin) row[k] = (endBin - k).toDouble() / (endBin - centerBin)
            }
            filters.add(row)
        }
        return filters
    }

    private fun dct2(input: DoubleArray): DoubleArray {
        val n = input.size
        return DoubleArray(n) { k ->
            var sum = 0.0
            for (i in 0 until n) sum += input[i] * cos(Math.PI * k * (2 * i + 1) / (2.0 * n))
            sum
        }
    }

    private fun estimateF0(samples: FloatArray, start: Int, frameSize: Int, sampleRate: Double): Double {
        val minLag = (sampleRate / 400.0).toInt().coerceAtLeast(2)
        val maxLag = (sampleRate / 75.0).toInt().coerceAtMost(frameSize / 2)
        var bestLag = -1
        var bestCorr = 0.0
        var energy = 0.0
        for (i in 0 until frameSize) energy += samples[start + i] * samples[start + i]
        if (energy < 1e-6) return 0.0
        for (lag in minLag..maxLag) {
            var corr = 0.0
            for (i in 0 until frameSize - lag) {
                corr += samples[start + i] * samples[start + i + lag]
            }
            corr /= (frameSize - lag)
            if (corr > bestCorr) { bestCorr = corr; bestLag = lag }
        }
        return if (bestLag > 0 && bestCorr / (energy / frameSize) > 0.35) sampleRate / bestLag else 0.0
    }
}
