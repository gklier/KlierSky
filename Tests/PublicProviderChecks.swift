import Foundation

@main struct PublicProviderChecks {
    static func main() async throws {
        let fixture = Data(#"{"sources":[{"id":12,"observation_type":"forecast"},{"id":13,"observation_type":"historical"}],"weather":[{"timestamp":"2026-12-17T00:00:00+00:00","source_id":12,"temperature":0,"wind_speed":16.09344,"precipitation":null,"icon":"snow"},{"timestamp":"2026-12-17T01:00:00+00:00","source_id":13,"temperature":1,"wind_speed":30,"precipitation":9,"icon":"rain"}]}"#.utf8)
        let dwd = try BrightSkyMOSMIX.decode(fixture)
        precondition(dwd.hours.count == 1, "Never substitute a historical station observation for a forecast.")
        let row = dwd.hours.values.first!
        precondition(row.temperature == 32 && abs((row.wind ?? 0) - 10) < 0.001 && row.code == 73)
        precondition(row.chance == nil && row.rain == nil && row.gust == nil, "Do not use incompatible precip intervals or confuse missing values with zero.")
        let testDate = dwd.hours.keys.first!
        let single = FreeSources.withForecastEstimate(dwd, now: testDate)
        let weights = Blend.startingWeights([dwd.source])
        precondition(Blend.combine([single], weights: { _ in weights }, now: testDate)?.source == dwd.source)
        var one = single
        for i in 1..<24 { one.hours[testDate.addingTimeInterval(Double(i) * 3600)] = row }
        let partialForecast = try Blend.combine([one], weights: { _ in weights }, now: testDate)!.validated(now: testDate, allowPartial: true)
        precondition(partialForecast.hours(relativeTo: testDate, allowPartial: true).count == 24)
        precondition(partialForecast.hours(relativeTo: testDate, allowPartial: true).allSatisfy { !$0.rain.isFinite && !$0.chance.isFinite })
        let midnight = Calendar(identifier: .gregorian).startOfDay(for: testDate)
        let zone = Calendar(identifier: .gregorian).timeZone
        let rows = (0..<24).map { (midnight.addingTimeInterval(Double($0) * 3600), Double($0)) }
        let days = Blend.completeDayTemperatures(hours: rows, zone: zone, source: "NWS")
        precondition(days.count == 1 && days.first?.low == 0 && days.first?.high == 23 && days.first?.rain == nil && days.first?.chance == nil)
        precondition(Blend.completeDayTemperatures(hours: Array(rows.dropLast()), zone: zone, source: "NWS").isEmpty)
        print("PASS: DWD station forecast decoding, exclusion of observations, unit conversions and single-source fallback")

        if CommandLine.arguments.contains("--live") {
            let place = Place.presets.first { $0.name == "Milwaukee" }!
            let sources = await FreeSources.load(place)
            for source in sources { print("\(source.source): \(source.hours.count) hours") }
            precondition(Set(sources.map(\.source)).isSuperset(of: ["NWS", BrightSkyMOSMIX.name]), "Expected NWS and DWD forecasts in Milwaukee.")
            let weights = Blend.startingWeights(sources.map(\.source))
            guard let combined = Blend.combine(sources, weights: { _ in weights }), let blend = combined.blend else { fatalError("No actual blend") }
            _ = try combined.validated(allowPartial: true)
            print("PASS: Valid Milwaukee blend of \(blend.names)")
        }
    }
}
