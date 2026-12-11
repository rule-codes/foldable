import Foldable
import Testing

@Foldable
private struct Two<Element> {
    var first: Element
    var second: Element
}

@Foldable
private struct Nested<Element> {
    var list: [Element]
    var maybe: Element?
    var count: Int
    var name: String
    var pair: (Element, Element)
    var last: Element
}

@Foldable
private enum Tagged<Element> {
    case tagged(String, Element, Int)
}

private var concatenation: Algebra.Monoid<String> { Algebra.Monoid(identity: "", combining: { copy $0 + copy $1 }) }

@Test
func `derived fold preserves declaration order`() {
    let values = Two(first: "A", second: "B")

    #expect(values.fold("", +) == "AB")
}

@Test
func `arrays fold by index, optionals only when present, tuples left to right`() {
    let present = Nested(list: ["A", "B"], maybe: "C", count: 1, name: "x", pair: ("D", "E"), last: "F")
    let absent = Nested(list: [], maybe: nil, count: 1, name: "x", pair: ("D", "E"), last: "F")

    #expect(present.fold("", +) == "ABCDEF")
    #expect(absent.fold("", +) == "DEF")
}

@Test
func `a field or payload without the type parameter contributes nothing`() {
    let nested = Nested(list: ["A"], maybe: nil, count: 7, name: "ignored", pair: ("B", "C"), last: "D")

    #expect(nested.fold("", +) == "ABCD")
    #expect(Tagged.tagged("ignored", "A", 7).fold("", +) == "A")
}

@Test
func `foldMap equals fold from the monoid's identity with its combining`() {
    let nested = Nested(list: [1, 2], maybe: 3, count: 0, name: "", pair: (4, 5), last: 6)
    let transform: (Int) -> String = { "<\($0)>" }

    #expect(
        nested.foldMap(concatenation, transform)
            == nested.fold(concatenation.identity) { concatenation.combining($0, transform($1)) }
    )
}

@Test
func `foldMap does not depend on how the elements are grouped`() {
    let nested = Nested(list: ["A", "B"], maybe: "C", count: 0, name: "", pair: ("D", "E"), last: "F")
    let flat = Nested(list: ["A", "B", "C", "D", "E", "F"], maybe: nil, count: 0, name: "", pair: ("", ""), last: "")

    #expect(nested.foldMap(concatenation) { $0 } == "ABCDEF")
    #expect(flat.foldMap(concatenation) { $0 } == "ABCDEF")
}
