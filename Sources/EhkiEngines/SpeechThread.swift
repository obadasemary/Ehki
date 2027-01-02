import Foundation

final class SpeechThread: SerialExecutor, @unchecked Sendable {
    private final class Inbox: @unchecked Sendable {
        private let condition = NSCondition()
        private var waiting: [@Sendable () -> Void] = []
        private var isClosed = false

        func add(_ work: @escaping @Sendable () -> Void) {
            condition.withLock { waiting.append(work) }
            condition.signal()
        }

        func close() {
            condition.withLock { isClosed = true }
            condition.signal()
        }

        func next() -> (@Sendable () -> Void)? {
            condition.withLock {
                while waiting.isEmpty, !isClosed { condition.wait() }
                return waiting.isEmpty ? nil : waiting.removeFirst()
            }
        }
    }

    private let inbox = Inbox()
    private let thread: Thread

    init() {
        thread = Thread { [inbox] in
            while let work = inbox.next() { autoreleasepool { work() } }
        }
        thread.name = "ehki.cohere"
        thread.stackSize = 8 << 20
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    deinit { inbox.close() }

    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        inbox.add { job.runSynchronously(on: self.asUnownedSerialExecutor()) }
    }

    func checkIsolated() {
        precondition(Thread.current === thread)
    }

    func run(waitingUpTo seconds: Double, _ work: @escaping @Sendable () -> Void) {
        let done = DispatchSemaphore(value: 0)
        inbox.add {
            work()
            done.signal()
        }
        _ = done.wait(timeout: .now() + seconds)
    }
}
