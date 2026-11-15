import Testing

@testable import LogTen_Assistant

struct TimeZoneCityTests {
  @Test
  func listsCitiesThatStartWithTheQueryBeforeThoseThatContainIt() {
    let cities = TimeZoneCity.matching("an", limit: .max)
    let startsWithQuery = cities.map { $0.name.lowercased().hasPrefix("an") }
    #expect(cities.first?.name == "Anadyr")
    #expect(cities.contains { $0.name == "Bangkok" })
    #expect(startsWithQuery.drop(while: \.self).allSatisfy { !$0 })
  }

  @Test
  func findsACityByItsNameIgnoringCaseAndUnderscores() {
    #expect(TimeZoneCity.named("buenos aires")?.id.hasSuffix("Buenos_Aires") == true)
    #expect(TimeZoneCity.named("Atlantis") == nil)
  }
}
