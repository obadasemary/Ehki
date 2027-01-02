import Foundation

struct Memory {
    var used: Double
    var free: Double
    var peak: Double

    static func read() -> Memory {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return Memory(used: 0, free: 0, peak: 0) }
        var free = Double(info.limit_bytes_remaining)
        #if os(iOS)
        let available = Double(os_proc_available_memory())
        if available > 0 { free = available }
        #endif
        let unit = 1_048_576.0
        return Memory(used: Double(info.phys_footprint) / unit, free: free / unit, peak: Double(info.ledger_phys_footprint_peak) / unit)
    }

    var line: String { String(format: "used=%.1f free=%.1f limit=%.1f lifetimePeak=%.1f", used, free, used + free, peak) }
}

final class Probe {
    static let shared = Probe()
    private let queue = DispatchQueue(label: "trial.probe", qos: .userInteractive)
    private var timer: DispatchSourceTimer?
    private var highest = 0.0
    private var lowest = Double.infinity
    private var written = 0.0
    private var label = ""
    private var heap = ""

    func start() {
        queue.sync {
            guard timer == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now(), repeating: .milliseconds(10), leeway: .milliseconds(1))
            timer.setEventHandler { [unowned self] in sample() }
            timer.resume()
            self.timer = timer
        }
    }

    func stop() {
        queue.sync {
            timer?.cancel()
            timer = nil
        }
    }

    func mark(_ label: String) {
        queue.sync {
            self.label = label
            highest = 0
            lowest = .infinity
            written = 0
            sample()
        }
    }

    func result() -> (peak: Double, free: Double, heap: String) {
        queue.sync {
            sample()
            return (highest, lowest, heap)
        }
    }

    private func sample() {
        let now = Memory.read()
        if now.used > highest {
            highest = now.used
            var statistics = malloc_statistics_t()
            malloc_zone_statistics(nil, &statistics)
            heap = String(format: "heapUsed=%.1f heapHeld=%.1f", Double(statistics.size_in_use) / 1_048_576, Double(statistics.size_allocated) / 1_048_576)
        }
        lowest = min(lowest, now.free)
        if highest > written + 3 {
            written = highest
            Journal.shared.note(String(format: "%@ used=%.1f free=%.1f", label, highest, lowest))
        }
    }
}
