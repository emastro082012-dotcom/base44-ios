import WidgetKit
import SwiftUI

struct RideEntry: TimelineEntry {
    let date: Date
    let rideScore: Int
    let statusText: String
    let batteryPercent: Int
    let tempF: Int
    let windMph: Int
    let conditionSymbol: String
}

struct WeatherResponse: Decodable {
    struct Current: Decodable {
        let temperature_2m: Double
        let wind_speed_10m: Double
        let precipitation: Double
        let weather_code: Int
    }
    let current: Current
}

struct Provider: TimelineProvider {
    // Set your coordinates here (Default: Fort Lee, VA)
    let latitude = 37.2435
    let longitude = -77.3391
    let scooterBattery = 85

    func placeholder(in context: Context) -> RideEntry {
        RideEntry(date: Date(), rideScore: 92, statusText: "Prime Ride", batteryPercent: 85, tempF: 72, windMph: 6, conditionSymbol: "sun.max.fill")
    }

    func getSnapshot(in context: Context, completion: @escaping (RideEntry) -> ()) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RideEntry>) -> ()) {
        let urlString = "https://open-meteo.com"

        guard let url = URL(string: urlString) else {
            let timeline = Timeline(entries: [placeholder(in: context)], policy: .after(Date().addingTimeInterval(900)))
            completion(timeline)
            return
        }

        URLSession.shared.dataTask(with: url) { data, _, _ in
            var entry = placeholder(in: context)

            if let data = data, let decoded = try? JSONDecoder().decode(WeatherResponse.self, from: data) {
                let temp = Int(decoded.current.temperature_2m.rounded())
                let wind = Int(decoded.current.wind_speed_10m.rounded())
                let precip = decoded.current.precipitation
                let code = decoded.current.weather_code

                // Calculate 0-100 Ride Rating Score
                var score = 100
                if precip > 0 || code >= 51 { score -= 45 }
                if wind > 15 { score -= (wind - 15) * 3 }
                if temp < 50 { score -= (50 - temp) * 2 }
                if temp > 90 { score -= (temp - 90) * 2 }
                score = max(0, min(100, score))

                let status = score >= 80 ? "Great Ride" : (score >= 50 ? "Fair Ride" : "Poor Ride")
                let symbol = (precip > 0 || code >= 51) ? "cloud.rain.fill" : (code >= 2 ? "cloud.sun.fill" : "sun.max.fill")

                entry = RideEntry(
                    date: Date(),
                    rideScore: score,
                    statusText: status,
                    batteryPercent: scooterBattery,
                    tempF: temp,
                    windMph: wind,
                    conditionSymbol: symbol
                )
            }

            let nextUpdate = Calendar.current.date(byAdding: .minute, value: 15, to: Date())!
            completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
        }.resume()
    }
}

struct ScootWidgetEntryView: View {
    var entry: Provider.Entry
    @Environment(\.widgetFamily) var family

    var scoreColor: Color {
        if entry.rideScore >= 80 { return .green }
        if entry.rideScore >= 50 { return .orange }
        return .red
    }

    var body: some View {
        switch family {
        case .accessoryRectangular:
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("RIDE \(entry.rideScore)/100")
                        .font(.headline)
                    Text("\(entry.tempF)° • \(entry.windMph)mph • \(entry.batteryPercent)%")
                        .font(.caption)
                }
                Spacer()
                Image(systemName: "scooter")
                    .font(.title2)
            }
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Text("\(entry.rideScore)")
                        .font(.headline)
                    Text("\(entry.batteryPercent)%")
                        .font(.caption2)
                }
            }
        case .accessoryInline:
            Label("Ride \(entry.rideScore) • \(entry.batteryPercent)% • \(entry.tempF)°", systemImage: "scooter")
        case .systemSmall:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("\(entry.rideScore)")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundColor(scoreColor)
                    Spacer()
                    Image(systemName: entry.conditionSymbol)
                        .font(.title2)
                        .foregroundColor(.yellow)
                }
                Text(entry.statusText)
                    .font(.caption.bold())
                Spacer()
                HStack {
                    Label("\(entry.batteryPercent)%", systemImage: "battery.75")
                    Spacer()
                    Text("\(entry.tempF)°F")
                }
                .font(.caption2)
                .foregroundColor(.secondary)
            }
            .padding()
        default:
            // Medium (4x2) Layout
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("RIDE SCORE")
                        .font(.caption2.bold())
                        .foregroundColor(.secondary)
                    Text("\(entry.rideScore)")
                        .font(.system(size: 42, weight: .heavy, design: .rounded))
                        .foregroundColor(scoreColor)
                    Text(entry.statusText)
                        .font(.subheadline.bold())
                }
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    Label("Scooter: \(entry.batteryPercent)%", systemImage: "battery.75")
                        .font(.subheadline.bold())
                        .foregroundColor(.green)
                    Label("\(entry.tempF)°F Outside", systemImage: entry.conditionSymbol)
                        .font(.subheadline)
                    Label("Wind: \(entry.windMph) mph", systemImage: "wind")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                Spacer()
            }
            .padding()
        }
    }
}

@main
struct ScootWidget: Widget {
    let kind: String = "ScootWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            if #available(iOS 17.0, *) {
                ScootWidgetEntryView(entry: entry)
                    .containerBackground(.fill.tertiary, for: .widget)
            } else {
                ScootWidgetEntryView(entry: entry)
                    .padding()
                    .background()
            }
        }
        .configurationDisplayName("Scooter Ride Forecast")
        .description("Shows your ride rating score, scooter battery %, and weather.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryRectangular,
            .accessoryCircular,
            .accessoryInline
        ])
    }
}
