import Foundation

public enum PomeloFormatters {
    public static func formatBytes(_ bytes: Int64) -> String {
        let clamped = max(Int64(0), bytes)
        let kb = 1024.0
        let mb = kb * 1024.0
        let gb = mb * 1024.0
        let tb = gb * 1024.0

        let v = Double(clamped)
        if v < kb {
            return "\(clamped) B"
        } else if v < mb {
            return String(format: "%.1f KB", v / kb)
        } else if v < gb {
            return String(format: "%.1f MB", v / mb)
        } else if v < tb {
            return String(format: "%.2f GB", v / gb)
        } else {
            return String(format: "%.2f TB", v / tb)
        }
    }

    public static func formatSpeed(_ bytesPerSec: Int64) -> String {
        let clamped = max(Int64(0), bytesPerSec)
        let kb = 1024.0
        let mb = kb * 1024.0
        let gb = mb * 1024.0

        let v = Double(clamped)
        if v < kb {
            return "\(clamped) B/s"
        } else if v < mb {
            return String(format: "%.1f KB/s", v / kb)
        } else if v < gb {
            return String(format: "%.2f MB/s", v / mb)
        } else {
            return String(format: "%.2f GB/s", v / gb)
        }
    }

    public static func formatDuration(_ interval: TimeInterval) -> String {
        let totalSeconds = max(0, Int(interval))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
    }

    public static func formatRelativeTime(_ date: Date?, isEn: Bool) -> String {
        guard let date else {
            return isEn ? "Never" : "从未更新"
        }
        let diff = max(0, Date().timeIntervalSince(date))
        if diff < 60 {
            return isEn ? "Just now" : "刚刚"
        } else if diff < 3600 {
            let mins = Int(diff / 60)
            return isEn ? "\(mins)m ago" : "\(mins) 分钟前"
        } else if diff < 86400 {
            let hours = Int(diff / 3600)
            return isEn ? "\(hours)h ago" : "\(hours) 小时前"
        } else {
            let days = Int(diff / 86400)
            return isEn ? "\(days)d ago" : "\(days) 天前"
        }
    }

    public static func formatDate(_ date: Date?) -> String {
        guard let date else { return "—" }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        return df.string(from: date)
    }

    public static func shellExportCommand(mixedPort: Int) -> String {
        let addr = "http://127.0.0.1:\(mixedPort)"
        let socks = "socks5://127.0.0.1:\(mixedPort)"
        return "export https_proxy=\(addr) http_proxy=\(addr) all_proxy=\(socks)"
    }
}
