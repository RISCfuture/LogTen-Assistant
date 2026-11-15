import Testing

@testable import LogTen_Assistant

struct AirmenLookupModelTests {
  @Test
  func matchesLeadingGivenNamesAndPaddedLastNameIgnoringCase() {
    let query = (firstName: "Timothy", lastName: "Morgan")
    #expect(AirmenLookupModel.matches(firstName: "TIMOTHY JOHN", lastName: "MORGAN ", query: query))
    #expect(AirmenLookupModel.matches(firstName: "TIMOTHY", lastName: "MORGAN", query: query))
    #expect(
      AirmenLookupModel.matches(
        firstName: "TIMOTHY JOHN",
        lastName: "MORGAN",
        query: (firstName: "timothy john", lastName: "morgan")
      )
    )
  }

  @Test
  func rejectsOtherGivenNamesPartialWordsAndOtherLastNames() {
    let query = (firstName: "Timothy", lastName: "Morgan")
    #expect(!AirmenLookupModel.matches(firstName: "JOHN TIMOTHY", lastName: "MORGAN", query: query))
    #expect(!AirmenLookupModel.matches(firstName: "TIMOTHYS", lastName: "MORGAN", query: query))
    #expect(!AirmenLookupModel.matches(firstName: "TIMOTHY", lastName: "MORGANS", query: query))
    #expect(!AirmenLookupModel.matches(firstName: "TIMOTHY", lastName: nil, query: query))
  }

  @Test
  func anEmptyFirstNameMatchesEveryoneWithTheLastName() {
    let query = (firstName: "", lastName: "Morgan")
    #expect(AirmenLookupModel.matches(firstName: "SUSAN", lastName: "MORGAN ", query: query))
    #expect(AirmenLookupModel.matches(firstName: nil, lastName: "MORGAN", query: query))
  }
}
