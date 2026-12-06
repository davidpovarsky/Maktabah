import Foundation
import Dispatch

/// The original pure partition function is the only product called here.
/// Scroll views, native height measurement and live provider acceptance are not run.
@main
@MainActor
struct StudyColumnCostChecks {
    struct Failed: Error {}
    struct Input: Decodable {
        let schema: Int
        let cases: [Vector]
    }
    struct Vector: Decodable {
        let id: String
        let cohort: String
        let heights: [String]
        let spacing: String
        let columns: Int
        let exhaustive: Bool
        let nonempty: Bool
        let samples: Int
    }
    struct Outcome: Encodable {
        let id: String
        let cohort: String
        let ranges: [[Int]]
    }
    struct Measurement: Encodable {
        let id: String
        let fragments: Int
        let columns: Int
        let nanoseconds: [UInt64]
    }
    struct Observation: Encodable {
        let status: String
        let originalPartitionAssertions: Int
        let newAssertions: Int
        let vectorCount: Int
        let benchmarkCount: Int
        let failures: [String]
    }
    static var checks = 0
    static var failures: [String] = []

    static func require(_ value: @autoclosure () -> Bool, _ id: String) {
        checks += 1
        if !value() { failures.append(id) }
    }

    static func value(_ bits: String) throws -> Double {
        guard bits.count == 16, let raw = UInt64(bits, radix: 16) else { throw Failed() }
        return Double(bitPattern: raw)
    }

    static func write<T: Encodable>(_ value: T, to path: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(value).write(to: path, options: .atomic)
    }

    static func main() throws {
        guard CommandLine.arguments.count == 3 else { throw Failed() }
        let inputURL = URL(fileURLWithPath: CommandLine.arguments[1])
        let output = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        let inputs = try JSONDecoder().decode(Input.self, from: Data(contentsOf: inputURL))
        guard inputs.schema == 1, !inputs.cases.isEmpty,
              Set(inputs.cases.map(\.id)).count == inputs.cases.count else { throw Failed() }

        // Whole original test helpers/predicates. Only their original affected
        // partitions entry is called; adaptive/paragraph/RTL checks are not replayed.
        StudyColumnChecks.partitions()
        failures.append(contentsOf: StudyColumnChecks.failures.map { "original/" + $0 })
        var outcomes: [Outcome] = []
        outcomes.reserveCapacity(inputs.cases.count)
        var measurements: [Measurement] = []
        for vector in inputs.cases {
            let heights = try vector.heights.map(value)
            let gap = try value(vector.spacing)
            guard vector.samples == 1 || vector.samples == 3 else { throw Failed() }
            var actual: [Range<Int>] = []
            var elapsed: [UInt64] = []
            for sample in 0..<vector.samples {
                let start = DispatchTime.now().uptimeNanoseconds
                let ranges = LibraryStudyColumnPlan.partition(
                    heights: heights, columns: vector.columns, spacing: gap)
                let duration = DispatchTime.now().uptimeNanoseconds - start
                if sample == 0 { actual = ranges }
                else { require(ranges == actual, vector.id + "/same-native-range-sample-\(sample)") }
                if vector.samples > 1 { elapsed.append(duration) }
            }
            let expectedCount = heights.isEmpty ? 0 : max(1, min(vector.columns, heights.count))
            require(actual.count == expectedCount, vector.id + "/normalized-column-count")
            require(actual.allSatisfy { $0.lowerBound >= 0 && $0.upperBound <= heights.count }
                        && actual.flatMap(Array.init) == Array(heights.indices),
                    vector.id + "/original-order-exact-coverage")
            if vector.nonempty {
                require(actual.allSatisfy { !$0.isEmpty }, vector.id + "/nonempty-columns")
            }
            if vector.exhaustive && !heights.isEmpty {
                guard heights.count <= 9 else { throw Failed() }
                let minimum = StudyColumnChecks.exhaustiveMinimum(
                    heights, columns: expectedCount, spacing: gap)
                require(abs(StudyColumnChecks.cost(actual, heights: heights, spacing: gap) - minimum) < 0.000_01,
                        vector.id + "/independent-exhaustive-cost")
            }
            outcomes.append(Outcome(id: vector.id, cohort: vector.cohort,
                                    ranges: actual.map { [$0.lowerBound, $0.upperBound] }))
            if !elapsed.isEmpty {
                measurements.append(Measurement(id: vector.id, fragments: heights.count,
                                                columns: vector.columns, nanoseconds: elapsed))
            }
        }
        try write(outcomes, to: output.appendingPathComponent("RANGES.json"))
        try write(measurements, to: output.appendingPathComponent("MEASUREMENTS.json"))
        let observation = Observation(
            status: failures.isEmpty ? "PASS_EXACT_ORIGINAL_PARTITION_CONTROLS" : "FAIL",
            originalPartitionAssertions: StudyColumnChecks.assertions,
            newAssertions: checks, vectorCount: outcomes.count,
            benchmarkCount: measurements.count, failures: failures)
        try write(observation, to: output.appendingPathComponent("OBSERVATION.json"))
        print("vectors=\(outcomes.count) original=\(StudyColumnChecks.assertions) new=\(checks) failures=\(failures.count)")
        if !failures.isEmpty { throw Failed() }
    }
}
