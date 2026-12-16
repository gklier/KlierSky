import SwiftUI

struct ContentView: View {
    let model: WeatherModel
    @State private var metric: HourlyMetric?
    @State private var sheet: Sheet?
    @State private var radar = false
    @State private var mapStatus = ""
    @State private var scrollTarget: String?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("celsius") private var celsius = false
    @AppStorage("rainInches") private var rainInches = false
    @AppStorage("clock24") private var clock24 = false
    @AppStorage("showWind") private var showWind = true
    @AppStorage("showDaily") private var showDaily = true
    @AppStorage("showDetails") private var showDetails = true
    @AppStorage("showComparison") private var showComparison = false
    @ScaledMetric(relativeTo: .largeTitle) private var temperatureSize: CGFloat = 72
    @ScaledMetric(relativeTo: .largeTitle) private var symbolSize: CGFloat = 42
    enum Sheet: String, Identifiable { case search, settings, alerts, adaptive, owner, lab, history, detailForecast, blend; var id: String { rawValue } }
    private var units: Units { Units(celsius: celsius, inches: rainInches, clock24: clock24) }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 20) {
                    if let forecast = model.forecast {
                        conditions(forecast)
                        notices
                        TrendSection(model: model).id("trend")
                        if model.hasSelectedLocation { mapPreview }
                        HourlySection(model: model).id("hourly")
                        if showDaily { DailyForecastSection(forecast: forecast).id("daily") }
                        if showDetails { WeatherStatistics(forecast: forecast, air: model.air, alerts: model.alerts, showAlerts: { sheet = .alerts }, showMetric: { metric = $0 }).id("details") }
                        PersonalStationCard(model: model)
                        Button { sheet = .history } label: { Label("History", systemImage: "clock.arrow.circlepath") }
                            .font(.subheadline).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                        if showComparison { ProviderComparison(forecasts: [forecast] + model.alternatives) }
                    } else if !model.hasSelectedLocation {
                        welcome
                    } else {
                        notices
                        if model.loading { LoadingPlaceholder() } else { mapPreview }
                    }
                    footer
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 28)
            }
            .onChange(of: scrollTarget) { if let scrollTarget { withAnimation { proxy.scrollTo(scrollTarget, anchor: .top) } } }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            header.padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 14)
                // Content fades out beneath the floating controls instead of colliding with them.
                .background {
                    LinearGradient(stops: [.init(color: Color(.systemBackground), location: 0), .init(color: Color(.systemBackground), location: 0.74), .init(color: Color(.systemBackground).opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea(edges: .top).allowsHitTesting(false)
                }
        }
        .background(Color(.systemBackground))
        .refreshable { await model.refresh() }
        .environment(\.units, units)
        .tint(Sky.accent)
        .task {
            debugLaunch()
            model.startOnce()
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(30)) } catch { return }
                if scenePhase == .active, !model.loading, Date().timeIntervalSince(model.updated ?? .distantPast) >= refreshInterval { await model.refresh() }
            }
        }
        .onChange(of: scenePhase) { if scenePhase == .background { BackgroundCollection.schedule() } }
        .onChange(of: scenePhase) { if scenePhase == .active, !model.loading, Date().timeIntervalSince(model.updated ?? .distantPast) > refreshInterval { Task { await model.refresh() } } }
        .fullScreenCover(isPresented: $radar) { RadarScreen(model: model).environment(\.units, units) }
        .sheet(item: $metric) { MetricDetails(model: model, metric: $0).environment(\.units, units) }
        .sheet(item: $sheet) { item in
            Group {
                switch item {
                case .search: LocationSearch(usingCurrent: model.usingCurrentLocation, useCurrent: { model.useLocation() }) { model.select($0) }
                case .settings: SettingsView(model: model)
                case .history: NavigationStack { if let forecast = model.forecast { WeatherHistoryView(place: model.place, forecast: forecast) } }.presentationDragIndicator(.visible)
                case .detailForecast: NavigationStack { DetailForecastView(model: model) }.presentationDragIndicator(.visible)
                case .alerts: AlertListView(feed: model.alerts, placeName: model.place.name, zone: model.zone)
                // Reached from Settings in normal use; direct entry exists for development screenshots.
                case .blend: BlendDetails(model: model)
                case .adaptive: NavigationStack { AccuracyPanel(model: model) }
                case .owner: NavigationStack { OwnerAdminView(model: model) }
                case .lab: NavigationStack { WeatherLabView(model: model) }
                }
            }.environment(\.units, units).tint(Sky.accent)
        }
        .onOpenURL { url in
            guard url.scheme == "kliersky", url.host == "weather", let c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
            let values = Dictionary(c.queryItems?.compactMap { item in item.value.map { (item.name, $0) } } ?? [], uniquingKeysWith: { _, newer in newer })
            if values["current"] == "1" { model.useLocation() }
            else if let lat = values["lat"].flatMap(Double.init), let lon = values["lon"].flatMap(Double.init), lat.isFinite, lon.isFinite, (-90...90).contains(lat), (-180...180).contains(lon) { model.select(Place(name: String((values["name"] ?? "Widget location").prefix(120)), latitude: lat, longitude: lon)) }
        }
    }
    private var refreshInterval: TimeInterval {
        let configured = UserDefaults.standard.integer(forKey: "refreshMinutes")
        return Double([5, 10, 30].contains(configured) ? configured : 10) * 60
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            GlassIconButton(symbol: "magnifyingglass", label: "Search locations") { sheet = .search }
            Spacer(minLength: 0)
            Button { sheet = .search } label: {
                HStack(spacing: 6) {
                    if model.usingCurrentLocation { Image(systemName: "location.fill").font(.caption2).foregroundStyle(Sky.accent).accessibilityLabel("Current location") }
                    Text(model.hasSelectedLocation ? model.place.name : "KlierSky").font(.subheadline.weight(.semibold)).lineLimit(1)
                    if model.loading { ProgressView().controlSize(.mini) }
                }
                .padding(.horizontal, 16).frame(minHeight: 44).contentShape(Capsule())
            }
            .buttonStyle(.plain).glass(interactive: true)
            .accessibilityHint("Choose a location")
            Spacer(minLength: 0)
            GlassIconButton(symbol: "slider.horizontal.3", label: "Settings") { sheet = .settings }
        }
    }

    // MARK: Current conditions

    private func conditions(_ f: Forecast) -> some View {
        let today = f.days.first
        let hour = model.hours.first
        return VStack(spacing: 4) {
            HStack(alignment: .center, spacing: 12) {
                WeatherSymbol(code: f.current.weather_code, day: f.current.is_day != 0).font(.system(size: symbolSize)).accessibilityHidden(true)
                Button { metric = .temperature } label: {
                    Text(units.temperature(f.current.temperature_2m)).font(.system(size: temperatureSize, weight: .medium))
                        .monospacedDigit().tracking(-2).minimumScaleFactor(0.6).lineLimit(1)
                }.buttonStyle(.plain).accessibilityLabel("Temperature \(units.temperature(f.current.temperature_2m))")
                    .accessibilityHint("Opens hourly detail")
            }
            Text(f.current.summary.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? WeatherCode.text(f.current.weather_code)).font(.title3.weight(.semibold))
            Text(["Feels \(units.temperature(f.current.apparent_temperature))", today?.high.map { "High \(units.temperature($0))" }, today?.low.map { "Low \(units.temperature($0))" }].compactMap { $0 }.joined(separator: "  ·  "))
                .font(.subheadline).foregroundStyle(.secondary)
            facts(f, hour).padding(.top, 4).frame(maxWidth: 350)
            let update = model.updated.map { " · updated \(units.clock($0, zone: .current))" } ?? ""
            if f.blend != nil {
                Button { sheet = .blend } label: {
                    Label("Blend · \(f.blend?.members.count ?? 0) sources", systemImage: "line.3.horizontal.decrease.circle")
                        .font(.caption2).foregroundStyle(Sky.accent).padding(.top, 6)
                }.buttonStyle(.plain).accessibilityValue(f.sourceLine + update).accessibilityHint("Shows the hourly blend and local accuracy")
            } else {
                Text("\(f.source ?? "Open-Meteo") model estimate" + update)
                    .font(.caption2).foregroundStyle(.secondary).padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }
    private struct Fact: Identifiable {
        let symbol: String
        let value: String
        let name: String
        let metric: HourlyMetric
        var id: HourlyMetric { metric }
    }
    private func facts(_ f: Forecast, _ hour: Hour?) -> some View {
        var items: [Fact] = []
        if showWind {
            let direction = (f.current.wind_direction_10m ?? hour?.windDirection).map { Units.compass($0) }
            items.append(Fact(symbol: "wind", value: [units.wind(f.current.wind_speed_10m), direction].compactMap { $0 }.joined(separator: " "), name: "Wind", metric: .wind))
            if let gust = f.current.wind_gusts_10m ?? hour?.gust {
                items.append(Fact(symbol: "wind", value: "Gust \(units.wind(gust))", name: "Gusts", metric: .gust))
            }
        }
        if let humidity = f.current.relative_humidity_2m ?? hour?.humidity { items.append(Fact(symbol: "humidity.fill", value: units.percent(humidity), name: "Humidity", metric: .humidity)) }
        if let dew = f.current.dew_point_2m ?? hour?.dewPoint { items.append(Fact(symbol: "drop.degreesign", value: units.temperature(dew), name: "Dew point", metric: .dewPoint)) }
        if let uv = hour?.uv { items.append(Fact(symbol: "sun.max", value: "UV \(Int(uv.rounded()))", name: "UV index", metric: .uv)) }
        let columns = typeSize.isAccessibilitySize ? 2 : 3
        let rows = stride(from: 0, to: items.count, by: columns).map {
            Array(items[$0..<min($0 + columns, items.count)])
        }
        return VStack(spacing: 0) {
            ForEach(Array(rows.indices), id: \.self) { index in
                HStack(spacing: 2) {
                    ForEach(rows[index]) { item in fact(item.symbol, item.value, item.name, item.metric) }
                }.frame(maxWidth: CGFloat(rows[index].count) * (typeSize.isAccessibilitySize ? 160 : 112))
            }
        }
    }
    private func fact(_ symbol: String, _ value: String, _ name: String, _ item: HourlyMetric) -> some View {
        Button { metric = item } label: { HStack(spacing: 5) {
            Image(systemName: symbol).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(value).monospacedDigit()
        }.font(.footnote.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
            .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
             .accessibilityLabel("\(name) \(value)").accessibilityHint("Opens hourly detail")
    }

    // MARK: Notices and alerts

    @ViewBuilder private var notices: some View {
        let current = model.alerts.current()
        if !current.isEmpty || model.error != nil || model.isStale || model.locationService.message != nil {
            VStack(spacing: 8) {
                ForEach(current.prefix(2)) { alert in AlertBanner(alert: alert, zone: model.zone, unverified: model.alerts.isStale()) { sheet = .alerts } }
                if current.count > 2 { Button("\(current.count - 2) more official alert\(current.count - 2 == 1 ? "" : "s")") { sheet = .alerts }.font(.footnote.weight(.semibold)) }
                if model.isStale, let updated = model.updated {
                    NoticeRow(symbol: "clock.arrow.circlepath", text: "Saved forecast from \(updated.formatted(date: .abbreviated, time: .shortened)). It may be out of date.", action: ("Refresh", { Task { await model.refresh() } }))
                }
                if let error = model.error { NoticeRow(symbol: "exclamationmark.triangle.fill", text: error) }
                if let message = model.locationService.message { NoticeRow(symbol: "location.slash.fill", text: message, action: ("Choose city", { sheet = .search })) }
            }
        }
    }

    // MARK: Map

    private var mapPreview: some View {
        ZStack(alignment: .bottom) {
            RadarMap(place: model.place, frames: Array(model.frames.suffix(1)), engine: nil, status: $mapStatus)
                .id(model.place.id).allowsHitTesting(false).accessibilityHidden(true)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Radar").font(.caption.weight(.semibold))
                    Group {
                        if let frame = model.frames.last { Text("Observed \(units.clock(frame.validTime, zone: model.zone))") }
                        else { Text(model.radarError == nil ? (model.loading ? "Loading observations…" : "No radar frames") : "Radar unavailable") }
                    }.font(.caption2).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12).padding(.vertical, 7).glass(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Spacer()
                Image(systemName: "arrow.up.left.and.arrow.down.right").font(.footnote.weight(.semibold)).frame(width: 36, height: 36).glass(in: Circle())
            }.padding(10)
        }
        .frame(height: 190)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Sky.hairline, lineWidth: 0.5))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onTapGesture { radar = true }
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel("Radar map. " + (model.frames.last.map { "Latest observation \(units.clock($0.validTime, zone: model.zone))." } ?? "No radar frames.") + " Opens the interactive map.")
    }

    // MARK: Empty and footer

    private var welcome: some View {
        VStack(spacing: 12) {
            Image(systemName: "location.circle").font(.system(size: 44)).foregroundStyle(Sky.accent)
            Text(model.awaitingLocation ? "Finding your local weather…" : "Weather where you are").font(.title3.weight(.semibold))
            Text("Use your location or pick a city.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { welcomeActions }
                VStack(spacing: 8) { welcomeActions }
            }.padding(.top, 4)
            Text("Location is rounded to about 1 km.").font(.caption).foregroundStyle(.secondary)
            if let message = model.locationService.message { Text(message).font(.footnote).foregroundStyle(Sky.caution).multilineTextAlignment(.center) }
        }.padding(.vertical, 24).frame(maxWidth: 340)
            .containerRelativeFrame(.vertical) { height, _ in max(height - 148, 300) }
            .frame(maxWidth: .infinity)
    }
    @ViewBuilder private var welcomeActions: some View {
        Button("Use my location") { model.useLocation() }.buttonStyle(.borderedProminent)
        Button("Choose a city") { sheet = .search }.buttonStyle(.bordered)
    }
    private var footer: some View {
        VStack(spacing: 6) {
            if model.forecast != nil, model.zone.secondsFromGMT() != TimeZone.current.secondsFromGMT() {
                Text("Forecast times are local to \(model.place.name) (\(model.zone.abbreviation() ?? model.zone.identifier)).").font(.caption2).foregroundStyle(.secondary)
            }
            if let blend = model.forecast?.blend {
                // Every member of the blend is credited, with its share of the near-term weight.
                Text("Weighted blend: \(blend.shares)").foregroundStyle(.secondary).multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    if blend.members.contains(where: { $0.source == "Foreca" }) { Link("Foreca", destination: URL(string: "https://www.foreca.com/")!) }
                    Link("Open-Meteo · CC BY 4.0", destination: URL(string: "https://open-meteo.com/")!)
                    if blend.members.contains(where: { $0.source == METNorway.name }) { Link("MET Norway · CC BY 4.0", destination: URL(string: "https://api.met.no/doc/License")!) }
                    if blend.members.contains(where: { $0.source == NWSHourly.name }) { Link("NWS", destination: URL(string: "https://www.weather.gov/")!) }
                }
                Link("Radar by RainViewer", destination: URL(string: "https://www.rainviewer.com/")!)
            } else {
                HStack(spacing: 6) {
                    if model.forecast?.source == "Foreca" { Link("Forecast by Foreca", destination: URL(string: "https://www.foreca.com/")!) }
                    else { Link("Forecast by Open-Meteo", destination: URL(string: "https://open-meteo.com/")!) }
                    Text("·").foregroundStyle(.secondary)
                    Link("Radar by RainViewer", destination: URL(string: "https://www.rainviewer.com/")!)
                }
                if model.alternatives.contains(where: { $0.source == "Open-Meteo" }) { Link("Comparison data: Open-Meteo · CC BY 4.0", destination: URL(string: "https://open-meteo.com/")!) }
            }
            HStack(spacing: 10) {
                Link("© OpenStreetMap", destination: URL(string: "https://www.openstreetmap.org/copyright")!)
                Link("OpenMapTiles", destination: URL(string: "https://openmaptiles.org/")!)
                Link("OpenFreeMap", destination: URL(string: "https://openfreemap.org/")!)
            }
        }.font(.caption2).frame(maxWidth: .infinity).padding(.top, 4)
    }

    /// Launch arguments used only to capture real screens during development.
    private func debugLaunch() {
#if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        func value(_ name: String) -> String? { arguments.firstIndex(of: name).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil } }
        if let text = value("--place") {
            let parts = text.split(separator: ",", maxSplits: 2).map(String.init)
            if parts.count == 3, let lat = Double(parts[0]), let lon = Double(parts[1]) { model.select(Place(name: parts[2], latitude: lat, longitude: lon)) }
        }
        if arguments.contains("--radar") { radar = true }
        if let name = value("--sheet"), let item = Sheet(rawValue: name) { sheet = item }
        if let target = value("--scroll") { Task { try? await Task.sleep(for: .seconds(4)); scrollTarget = target } }
#endif
    }
}

struct LoadingPlaceholder: View {
    var body: some View {
        VStack(spacing: 18) {
            RoundedRectangle(cornerRadius: 12).fill(Sky.track).frame(width: 190, height: 84)
            RoundedRectangle(cornerRadius: 6).fill(Sky.track).frame(width: 220, height: 16)
            RoundedRectangle(cornerRadius: 18).fill(Sky.track).frame(height: 190)
            ForEach(0..<4, id: \.self) { _ in RoundedRectangle(cornerRadius: 6).fill(Sky.track).frame(height: 26) }
        }
        .frame(maxWidth: .infinity).padding(.top, 8)
        .accessibilityElement(children: .ignore).accessibilityLabel("Loading forecast")
    }
}
