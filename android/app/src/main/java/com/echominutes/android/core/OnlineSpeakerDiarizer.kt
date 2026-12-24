package com.echominutes.android.core

import kotlin.math.sqrt

/** 在线说话人聚类，与 iOS OnlineSpeakerDiarizer 对齐。 */
class OnlineSpeakerDiarizer(private val threshold: Double = 0.85) {
    data class Cluster(var centroid: DoubleArray, var count: Int)

    private val clusters = mutableListOf<Cluster>()

    fun reset() = clusters.clear()

    fun assign(feature: DoubleArray): Int {
        if (clusters.isEmpty()) {
            clusters.add(Cluster(feature.copyOf(), 1))
            return 1
        }
        var bestIndex = -1
        var bestDist = Double.MAX_VALUE
        clusters.forEachIndexed { index, cluster ->
            val d = distance(feature, cluster.centroid)
            if (d < bestDist) { bestDist = d; bestIndex = index }
        }
        return if (bestDist <= threshold) {
            val c = clusters[bestIndex]
            val total = (c.count + 1).toDouble()
            for (i in feature.indices) {
                c.centroid[i] = (c.centroid[i] * c.count + feature[i]) / total
            }
            c.count++
            bestIndex + 1
        } else {
            clusters.add(Cluster(feature.copyOf(), 1))
            clusters.size
        }
    }

    companion object {
        fun distance(lhs: DoubleArray, rhs: DoubleArray): Double {
            val n = minOf(lhs.size, rhs.size)
            var sum = 0.0
            for (i in 0 until n) {
                val d = lhs[i] - rhs[i]
                sum += d * d
            }
            return sqrt(sum / n)
        }
    }
}
