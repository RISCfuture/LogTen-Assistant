import Foundation
import Testing

@testable import LogTen_Assistant

struct CrashReportingConsentTests {
  private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
    let suite = "CrashReportingConsentTests-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    try body(defaults)
  }

  @Test(
    arguments: [
      (nil, CrashReporting.Consent.undecided),
      (true, .granted),
      (false, .declined)
    ]
  )
  func `reads the stored answer as consent`(
    stored: Bool?,
    expected: CrashReporting.Consent
  ) throws {
    try withDefaults { defaults in
      if let stored { defaults.set(stored, forKey: CrashReporting.consentKey) }
      #expect(CrashReporting.consent(in: defaults) == expected)
    }
  }

  @Test
  func `keeps the installation identifier it first minted`() throws {
    try withDefaults { defaults in
      let first = CrashReporting.installationIdentifier(in: defaults)
      #expect(UUID(uuidString: first) != nil)
      #expect(CrashReporting.installationIdentifier(in: defaults) == first)
    }
  }
}
