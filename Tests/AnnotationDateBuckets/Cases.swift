import Foundation

private struct BucketFixture {
    let name: String
    let instant: String
    let reference: String
    let calendar: Calendar
    let expected: DateBucket
}

@main
struct AnnotationDateBucketCases {
    static func main() throws {
        var fixtures: [BucketFixture] = []
        func add(
            _ name: String, _ instant: String, _ reference: String, _ expected: DateBucket,
            zone: String = "UTC", firstWeekday: Int = 2, minimumDays: Int = 4,
            identifier: Calendar.Identifier = .gregorian
        ) {
            var calendar = Calendar(identifier: identifier)
            calendar.locale = Locale(identifier: "en_US_POSIX")
            calendar.timeZone = TimeZone(identifier: zone)!
            calendar.firstWeekday = firstWeekday
            calendar.minimumDaysInFirstWeek = minimumDays
            fixtures.append(.init(name: name, instant: instant, reference: reference,
                                  calendar: calendar, expected: expected))
        }

        add("past reference today", "2020-06-17T06:00:00Z", "2020-06-17T12:00:00Z", .today)
        add("same reference day later instant", "2020-06-17T23:59:59Z", "2020-06-17T00:00:01Z", .today)
        add("past reference yesterday", "2020-06-16T23:59:59Z", "2020-06-17T00:00:01Z", .yesterday)
        add("future reference today", "2035-06-17T06:00:00Z", "2035-06-17T12:00:00Z", .today)
        add("future reference yesterday", "2035-06-16T12:00:00Z", "2035-06-17T12:00:00Z", .yesterday)
        add("same fixed week", "2020-06-15T12:00:00Z", "2020-06-18T12:00:00Z", .thisWeek)
        add("previous week same month", "2020-06-08T12:00:00Z", "2020-06-18T12:00:00Z", .thisMonth)
        add("previous calendar month", "2020-05-31T12:00:00Z", "2020-06-18T12:00:00Z", .lastMonth)
        add("older month", "2020-04-30T12:00:00Z", "2020-06-18T12:00:00Z", .older(year: 2020, month: 4))
        add("older year", "2019-06-18T12:00:00Z", "2020-06-18T12:00:00Z", .older(year: 2019, month: 6))

        add("yesterday across year boundary", "2020-12-31T12:00:00Z", "2021-01-01T12:00:00Z", .yesterday)
        add("today at year start", "2021-01-01T00:00:00Z", "2021-01-01T23:00:00Z", .today)
        add("Monday week spans December January", "2020-12-31T12:00:00Z", "2021-01-03T12:00:00Z", .thisWeek)
        add("start of cross-year Monday week", "2020-12-28T12:00:00Z", "2021-01-03T12:00:00Z", .thisWeek)
        add("Sunday week spans December January", "2020-12-31T12:00:00Z", "2021-01-02T12:00:00Z", .thisWeek,
            firstWeekday: 1, minimumDays: 1)
        add("Sunday first starts a new week", "2020-12-31T12:00:00Z", "2021-01-03T12:00:00Z", .lastMonth,
            firstWeekday: 1, minimumDays: 1)
        add("Monday first includes prior Friday", "2021-06-04T12:00:00Z", "2021-06-06T12:00:00Z", .thisWeek)
        add("Sunday first excludes prior Friday", "2021-06-04T12:00:00Z", "2021-06-06T12:00:00Z", .thisMonth,
            firstWeekday: 1, minimumDays: 1)
        add("ISO calendar cross-year week", "2020-12-31T12:00:00Z", "2021-01-03T12:00:00Z", .thisWeek,
            identifier: .iso8601)
        add("prior year month outside current week", "2020-12-15T12:00:00Z", "2021-01-03T12:00:00Z", .lastMonth)
        add("same week number in different year remains older", "2021-01-07T12:00:00Z", "2022-01-06T12:00:00Z",
            .older(year: 2021, month: 1))

        add("week wins over previous month", "2020-03-31T12:00:00Z", "2020-04-02T12:00:00Z", .thisWeek)
        add("same current month outside week", "2020-06-01T12:00:00Z", "2020-06-18T12:00:00Z", .thisMonth)
        add("leap day previous month", "2020-02-29T12:00:00Z", "2020-03-02T12:00:00Z", .lastMonth)
        add("leap day yesterday", "2020-02-29T12:00:00Z", "2020-03-01T12:00:00Z", .yesterday)
        add("January final day yesterday", "2020-01-31T12:00:00Z", "2020-02-01T12:00:00Z", .yesterday)
        add("old leap day", "2020-02-29T12:00:00Z", "2021-03-01T12:00:00Z", .older(year: 2020, month: 2))

        add("UTC day boundary", "2020-02-14T22:00:00Z", "2020-02-15T00:30:00Z", .yesterday)
        add("Jerusalem same local day", "2020-02-14T22:00:00Z", "2020-02-15T00:30:00Z", .today,
            zone: "Asia/Jerusalem")
        add("Los Angeles same local day", "2020-02-14T22:00:00Z", "2020-02-15T00:30:00Z", .today,
            zone: "America/Los_Angeles")
        add("Tokyo different local days", "2020-02-15T10:00:00Z", "2020-02-15T16:30:00Z", .yesterday,
            zone: "Asia/Tokyo")
        add("UTC same instants one local day", "2020-02-15T10:00:00Z", "2020-02-15T16:30:00Z", .today)
        add("New York 23-hour yesterday", "2024-03-10T05:30:00Z", "2024-03-11T04:30:00Z", .yesterday,
            zone: "America/New_York")
        add("New York two calendar days within 24 hours", "2024-03-10T04:30:00Z", "2024-03-11T04:15:00Z", .thisMonth,
            zone: "America/New_York")
        add("New York 25-hour yesterday", "2024-11-03T04:30:00Z", "2024-11-04T05:30:00Z", .yesterday,
            zone: "America/New_York")
        add("New York late fall-back yesterday", "2024-11-04T04:30:00Z", "2024-11-04T05:15:00Z", .yesterday,
            zone: "America/New_York")
        add("Hebrew calendar reference today", "2020-06-17T06:00:00Z", "2020-06-17T12:00:00Z", .today,
            identifier: .hebrew)
        add("Hebrew calendar reference yesterday", "2020-06-16T12:00:00Z", "2020-06-17T12:00:00Z", .yesterday,
            identifier: .hebrew)
        add("Hebrew calendar same week spans new year", "2019-09-29T12:00:00Z", "2019-10-02T12:00:00Z", .thisWeek,
            firstWeekday: 1, minimumDays: 1, identifier: .hebrew)

        let formatter = ISO8601DateFormatter()
        var checks: [[String: Any]] = []
        for fixture in fixtures {
            let date = formatter.date(from: fixture.instant)!
            let now = formatter.date(from: fixture.reference)!
            let actual = DateBucket.bucket(
                for: Int64(date.timeIntervalSince1970), relativeTo: now, calendar: fixture.calendar
            )
            checks.append([
                "name": fixture.name, "passed": actual == fixture.expected,
                "expected": String(describing: fixture.expected), "actual": String(describing: actual),
                "instant": fixture.instant, "reference": fixture.reference,
                "calendar": String(describing: fixture.calendar.identifier),
                "timeZone": fixture.calendar.timeZone.identifier,
                "firstWeekday": fixture.calendar.firstWeekday,
                "minimumDaysInFirstWeek": fixture.calendar.minimumDaysInFirstWeek
            ])
        }

        func check(_ name: String, _ result: Bool, actual: String = "", expected: String = "") {
            checks.append(["name": name, "passed": result, "actual": actual, "expected": expected])
        }
        let ordered: [DateBucket] = [
            .older(year: 2019, month: 12), .older(year: 2020, month: 1),
            .older(year: 2020, month: 2), .lastMonth, .thisMonth, .thisWeek, .yesterday, .today
        ]
        check("original chronological ascending order", Array(ordered.reversed()).sorted() == ordered)
        check("original chronological descending order", ordered.sorted(by: >) == Array(ordered.reversed()))
        for bucket in ordered {
            check("original strict self comparison \(bucket)", !(bucket < bucket))
        }
        check("original older month order", DateBucket.older(year: 2020, month: 1) < .older(year: 2020, month: 2))
        check("original older year order", DateBucket.older(year: 2019, month: 12) < .older(year: 2020, month: 1))

        // Keep the default-argument production path under the real current clock as a control.
        let actualNow = Date()
        let actualCalendar = Calendar.current
        check("default current-time path remains today",
              DateBucket.bucket(for: Int64(actualNow.timeIntervalSince1970)) == .today)
        let priorDay = actualCalendar.date(byAdding: .day, value: -1, to: actualNow)!
        check("default current-time path remains yesterday",
              DateBucket.bucket(for: Int64(priorDay.timeIntervalSince1970)) == .yesterday)

        let passed = checks.filter { $0["passed"] as? Bool == true }.count
        let result: [String: Any] = [
            "passed": passed, "failed": checks.count - passed, "checks": checks,
            "fixtureCount": fixtures.count,
            "qualification": "Full original AnnotationNode, Annotation and LibraryBackendModels with actual Foundation Calendar. Original catalog-generated symbols. No tree builder, storage, database, UI, SDK or application execution."
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        if passed != checks.count { exit(1) }
    }
}
