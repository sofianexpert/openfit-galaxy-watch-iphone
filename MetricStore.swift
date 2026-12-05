import Foundation

/// Holds the real daily numbers the screens read. Updated whenever new watch data has been analysed.
@Observable
final class MetricStore {
    static let shared = MetricStore()
    var data = DailyMetrics()
    private init() {}
}
