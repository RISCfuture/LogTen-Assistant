import Credentials
import FlightSources
import Foundation
import References

extension AccountsModel {
  /// Where this launch keeps account secrets: the Keychain, or a FlySto token held in memory when
  /// the launch stubs FlySto.
  static var launchSecrets: any SecretStore {
    SessionServices.stubsFlySto ? InMemorySecretStore([.flyStoAPIToken: "ui-test"]) : Keychain()
  }
}

nonisolated extension SessionServices {
  private static let stubsArgument = "UITestStubs"
  private static let flyStoStubName = "flysto"
  private static let offlineFlyStoStubName = "flysto-offline"

  /// Whether a debug build was launched with `-UITestStubs flysto` or `-UITestStubs
  /// flysto-offline`.
  static var stubsFlySto: Bool {
    #if DEBUG
      [flyStoStubName, offlineFlyStoStubName].contains(
        UserDefaults.standard.string(forKey: stubsArgument)
      )
    #else
      false
    #endif
  }

  /// The services for this launch: stubs when a debug build is launched with
  /// `-UITestStubs flysto` or `-UITestStubs flysto-offline`, otherwise the live services.
  static var current: Self {
    #if DEBUG
      if stubsFlySto { return stubbed }
    #endif
    return live
  }

  #if DEBUG
    /// Services that answer FlySto syncs with the sample logbook's flight, or fail them when the
    /// launch is offline, and keep downloads in a temporary folder, so UI tests never reach the
    /// network.
    private static var stubbed: Self {
      let isOffline = UserDefaults.standard.string(forKey: stubsArgument) == offlineFlyStoStubName
      var services = withoutDownloads
      services.flySto = {
        FlyStoClient(token: { "ui-test" }, transport: SampleFlySto(isOffline: isOffline))
      }
      services.hasFlyStoToken = { true }
      services.adsb = ADSBLolClient(transport: SampleFlySto())
      return services
    }
  #endif
}

#if DEBUG
  /**
   A FlySto API for UI tests. Every log list holds one log of the sample logbook's Monterey
   flight, with brakes on ten minutes after the time the logbook records; every other request
   fails, and so does every request while offline.
   */
  nonisolated struct SampleFlySto: HTTPTransport {
    private static let logsPath = "/public-api/logs"
    private static let page = #"""
      {
        "logs": [{
          "id": "sample-log-002",
          "url": "https://www.flysto.net/logs/sample-log-002",
          "date": "1 Mar 2026",
          "aircraft": "N4321K",
          "from": "KPAO",
          "to": "KMRY",
          "parameters": [
            { "name": "Brakes off", "value": "2026-03-01T19:00:00Z" },
            { "name": "Takeoff time", "value": "2026-03-01T19:10:00Z" },
            { "name": "Landing time", "value": "2026-03-01T20:25:00Z" },
            { "name": "Brakes on", "value": "2026-03-01T20:40:00Z" }
          ]
        }],
        "timestamp": "1772400000"
      }
      """#

    /// Whether every request fails as it would without a network connection.
    var isOffline = false

    func data(for request: URLRequest) throws -> (Data, HTTPURLResponse) {
      guard !isOffline else { throw URLError(.notConnectedToInternet) }
      guard let url = request.url, url.path() == Self.logsPath,
        let response = HTTPURLResponse(
          url: url,
          statusCode: 200,
          httpVersion: nil,
          headerFields: nil
        )
      else { throw URLError(.cannotConnectToHost) }
      return (Data(Self.page.utf8), response)
    }

    func stream(for _: URLRequest) throws -> (
      AsyncThrowingStream<Data, any Error>, HTTPURLResponse
    ) {
      throw URLError(.cannotConnectToHost)
    }
  }
#endif
