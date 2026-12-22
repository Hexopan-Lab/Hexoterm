import Foundation

public enum ByteFormat {
    /// A transfer rate such as "0 KB/s", "340 KB/s" or "1.2 MB/s".
    public static func rate(_ bytesPerSecond: Double) -> String {
        let value = max(0, bytesPerSecond)
        if value < 1_000_000 { return "\(Int((value / 1000).rounded())) KB/s" }
        if value < 1_000_000_000 { return String(format: "%.1f MB/s", value / 1_000_000) }
        return String(format: "%.2f GB/s", value / 1_000_000_000)
    }

    /// Memory in at most four characters and a unit: "85 MB", "1.4 GB".
    public static func memory(_ bytes: UInt64) -> String {
        let megabytes = Double(bytes) / 1_048_576
        return megabytes < 1000 ? "\(Int(megabytes.rounded())) MB" : String(format: "%.1f GB", megabytes / 1024)
    }

    /// Memory in binary gigabytes, as Activity Monitor shows it: "18.2 GB".
    public static func gigabytes(_ bytes: UInt64) -> String {
        String(format: "%.1f GB", Double(bytes) / 1_073_741_824)
    }
}
