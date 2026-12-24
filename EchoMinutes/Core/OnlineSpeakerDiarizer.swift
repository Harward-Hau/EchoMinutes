import Foundation

/// 端侧轻量说话人聚类：对每个语音片段的声学特征做在线聚类。
/// 适合 2–4 人的常规会议；同性别、音色接近的发言人可能需要用户手动重命名。
final class OnlineSpeakerDiarizer {
    struct Cluster {
        var centroid: [Double]
        var count: Int
    }

    private(set) var clusters: [Cluster] = []
    private(set) var currentSpeaker: Int = 0

    private let maxSpeakers: Int
    private let threshold: Double
    private let hysteresis: Double

    private var pendingFeature: [Double]?
    private var pendingCount = 0

    init(maxSpeakers: Int = 6, threshold: Double = 1.8, hysteresis: Double = 0.25) {
        self.maxSpeakers = max(1, maxSpeakers)
        self.threshold = threshold
        self.hysteresis = hysteresis
    }

    func reset() {
        clusters.removeAll()
        currentSpeaker = 0
        pendingFeature = nil
        pendingCount = 0
    }

    /// 返回当前片段归属的说话人序号（从 0 开始）。
    func assign(feature: [Double]) -> Int {
        guard !feature.isEmpty else { return currentSpeaker }

        if clusters.isEmpty {
            clusters = [Cluster(centroid: feature, count: 1)]
            currentSpeaker = 0
            return 0
        }

        let distances = clusters.map { Self.distance($0.centroid, feature) }
        var best = 0
        for index in 1..<distances.count where distances[index] < distances[best] {
            best = index
        }

        if distances[best] <= threshold {
            pendingFeature = nil
            pendingCount = 0

            // 迟滞：当前说话人与更优簇差距不大时保持，避免标签抖动。
            if best != currentSpeaker,
               currentSpeaker < distances.count,
               distances[currentSpeaker] <= threshold,
               distances[currentSpeaker] - distances[best] < hysteresis {
                updateCluster(currentSpeaker, with: feature)
                return currentSpeaker
            }

            currentSpeaker = best
            updateCluster(best, with: feature)
            return best
        }

        // 距离所有已知说话人都较远：连续两个片段都落在同一新区域才创建新说话人。
        if clusters.count < maxSpeakers {
            if pendingCount > 0, let pending = pendingFeature, Self.distance(pending, feature) <= threshold {
                pendingCount += 1
            } else {
                pendingFeature = feature
                pendingCount = 1
            }

            if pendingCount >= 2 {
                clusters.append(Cluster(centroid: feature, count: 1))
                currentSpeaker = clusters.count - 1
                pendingFeature = nil
                pendingCount = 0
                return currentSpeaker
            }
            return currentSpeaker
        }

        // 达到说话人上限后归入最近的簇。
        currentSpeaker = best
        updateCluster(best, with: feature)
        return best
    }

    private func updateCluster(_ index: Int, with feature: [Double]) {
        guard index >= 0, index < clusters.count, clusters[index].centroid.count == feature.count else { return }
        let count = min(clusters[index].count + 1, 30)
        let alpha = 1.0 / Double(count)
        for i in 0..<feature.count {
            clusters[index].centroid[i] = clusters[index].centroid[i] * (1 - alpha) + feature[i] * alpha
        }
        clusters[index].count += 1
    }

    static func distance(_ lhs: [Double], _ rhs: [Double]) -> Double {
        let count = min(lhs.count, rhs.count)
        guard count > 0 else { return 0 }
        var sum = 0.0
        for i in 0..<count {
            let difference = lhs[i] - rhs[i]
            sum += difference * difference
        }
        return sqrt(sum)
    }
}
