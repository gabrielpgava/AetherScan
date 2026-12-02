import Foundation

@main
enum ChannelAnalysisChecks {
    static func main() {
        let target = network("target", channel: 1)
        let sameChannel = network("same", channel: 1)
        let adjacent = network("adjacent", channel: 4)
        let distant = network("distant", channel: 6)
        let otherBand = network("otherBand", channel: 1, band: .six)
        precondition(ChannelDiagnostics.health(for: target, among: [target, adjacent, sameChannel]) == .coChannel)
        precondition(ChannelDiagnostics.health(for: target, among: [adjacent]) == .overlap)
        precondition(ChannelDiagnostics.health(for: target, among: [target, distant, otherBand]) == .clear)
        precondition(ChannelDiagnostics.health(for: network("unknown", channel: nil), among: []) == .unavailable)
        let channel11 = network("channel11", channel: 11)
        let channel14 = network("channel14", channel: 14)
        precondition(
            ChannelDiagnostics.health(for: channel11, among: [channel14]) == .clear,
            "Channels 11 and 14 are 22 MHz apart, even without stored frequencies."
        )

        let connected = network("connected", channel: 1, frequency: 2_412, isCurrent: true)
        let neighbor = network("neighbor", channel: 1, frequency: 2_412)
        let fiveGHz = network("five", channel: 36, band: .five, frequency: 5_180)
        precondition(ChannelRecommendation.best2_4GHz(in: [connected, otherBand]).channel == 1)
        precondition(ChannelRecommendation.best2_4GHz(in: [neighbor]).channel == 6)
        precondition(ChannelRecommendation.best2_4GHz(in: [neighbor]).estimatedLoad == 0)
        precondition(ChannelRecommendation.best5GHz(in: [], supportedChannels: []) == nil)
        precondition(ChannelRecommendation.best5GHz(in: [], supportedChannels: [44, 36, 44])?.channel == 36)
        precondition(ChannelRecommendation.best5GHz(in: [fiveGHz], supportedChannels: [36, 40])?.channel == 40)
        precondition(ChannelRecommendation.best5GHz(in: [fiveGHz], supportedChannels: [36])?.estimatedLoad == 100)

        print("Channel analysis checks passed")
    }

    private static func network(
        _ id: String,
        channel: Int?,
        band: WiFiBand = .twoFour,
        frequency: Int? = nil,
        isCurrent: Bool = false
    ) -> WiFiNetwork {
        WiFiNetwork(
            id: id, ssid: nil, bssid: nil, channel: channel, band: band,
            channelWidthMHz: 20, rssi: -60, frequencyMHz: frequency, isCurrent: isCurrent
        )
    }
}
