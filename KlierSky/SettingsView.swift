import SwiftUI

struct SettingsView: View {
    let model: WeatherModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("celsius") private var celsius = false
    @AppStorage("rainInches") private var rainInches = false
    @AppStorage("clock24") private var clock24 = false
    @AppStorage("locationMode") private var locationMode = "current"
    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance & units") {
                    Picker("Appearance", selection: $appearance) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                    Picker("Temperature & wind", selection: $celsius) {
                        Text("°F · mph").tag(false)
                        Text("°C · km/h").tag(true)
                    }
                    Picker("Rain", selection: $rainInches) {
                        Text("Millimeters").tag(false)
                        Text("Inches").tag(true)
                    }
                    Toggle("24-hour clock", isOn: $clock24)
                }
                Section("Locations") {
                    Picker("When KlierSky opens", selection: $locationMode) {
                        Text("Current location").tag("current")
                        Text("Last chosen city").tag("fixed")
                    }.onChange(of: locationMode) { if locationMode == "current" { model.useLocation() } }
                    NavigationLink("Saved locations map") {
                        SavedLocationsMap(usingCurrent: model.usingCurrentLocation, useCurrent: { model.useLocation() }) {
                            model.select($0)
                        }
                    }
                }
                Section {
                    NavigationLink("Notifications") { NotificationSettingsView(model: model) }
                    NavigationLink("Administration") { AdvancedSettingsView(model: model) }
                } footer: {
                    Text("Administration contains forecast sources, screen options.")
                }
                Section {
                    Text("Add KlierSky widgets from your Home Screen or Lock Screen. Touch and hold a widget to choose its location.").font(.footnote)
                } header: { Text("Widgets") }
            }
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}


struct AdvancedSettingsView: View {
    @Bindable var model: WeatherModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("celsius") private var celsius = false
    @AppStorage("rainInches") private var rainInches = false
    @AppStorage("clock24") private var clock24 = false
    @AppStorage("showWind") private var showWind = true
    @AppStorage("locationMode") private var locationMode = "current"
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("showDaily") private var showDaily = true
    @AppStorage("showDetails") private var showDetails = true
    @AppStorage("showComparison") private var showComparison = false
    @AppStorage("showHumidity") private var showHumidity = true
    @AppStorage("showPressure") private var showPressure = true
    @AppStorage("showVisibility") private var showVisibility = true
    @AppStorage("showSun") private var showSun = true
    @AppStorage("preferredProvider") private var preferred = "Foreca"
    @AppStorage("forecastMode") private var forecastMode = "blend"
    @AppStorage("modelFuturecast") private var modelFuturecast = true
    private var version: String { "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"))" }

    var body: some View {
        Form {
                Section {
                    LabeledContent("Showing now", value: model.providerStatus)
                    Text("The blend uses NWS, nearby DWD MOSMIX station forecasts, and any other feeds configured for this build. Coverage varies by location.").font(.footnote)
                } header: { Text("Forecast source") }
                Section("On the main screen") {
                    Toggle("Daily forecast", isOn: $showDaily)
                    Toggle("Current details", isOn: $showDetails)
                    Toggle("Compare forecast sources", isOn: $showComparison)
                    Toggle("Wind under the temperature", isOn: $showWind)
                    Toggle("Humidity & dew point", isOn: $showHumidity)
                    Toggle("Pressure", isOn: $showPressure)
                    Toggle("Visibility", isOn: $showVisibility)
                    Toggle("Sunrise & sunset", isOn: $showSun)
                }
                Section {
                    Text("Add KlierSky from the Home Screen or Lock Screen widget gallery, then edit the widget to use your location or a city.").font(.footnote)
                } header: { Text("Widgets") } footer: {
                    Text("Widgets fetch free forecast sources independently. iOS decides how often they update, so check the time shown on the widget.")
                }
                Section {
                    LabeledContent("Version", value: version)
                    Link("National Weather Service", destination: URL(string: "https://www.weather.gov/")!)
                } header: { Text("About KlierSky") } footer: {
                    Text("Public preview. Forecasts are model estimates. Official alerts are listed in the app but are not pushed to you.")
                }
            }
            .navigationTitle("Administration").navigationBarTitleDisplayMode(.inline)
    }
}
