import Foldable
import Testing

@Foldable
private struct Generic<Result> {
    var value: Result
}

private struct Outer<Folded> {
    @Foldable
    struct Inner<Element> {
        var value: Element
        var other: Folded
    }
}

private struct Named<Result> {
    @Foldable
    struct Inner<Element> {
        var value: Element
        var other: Result
    }
}

@Foldable
private indirect enum Tree<Element> {
    case leaf(Element)
    case node(Tree, Tree<Element>)
}

@Foldable
private indirect enum List<Element> {
    case end
    case cons(Element, Self)
}

@Foldable
private struct Node<Element> {
    var value: Element
    var children: [Node]
    var next: [Node<Element>]?
    var unrelated: [Node<Int>]
}

@Foldable
private enum Aliased<Element> {
    typealias Values = [Element]
    case many(Values)
}

@Foldable
private struct Hidden<Element> {
    typealias Count = Int
    var count: Count
    var value: Element
}

@Foldable
private struct Tagged<Element> {
    var count: Int
}

@Foldable
private enum Empty<Element> {}

@Foldable
private enum Constants<Element> {
    case a(Int)
    case b
}

@Foldable
private struct Qualified<Element> {
    var a: Swift.Optional<Element>
    var b: Swift.Array<Element>
    var c: (Int, [String: Int], Element)
}

@Suite
struct `Repair Tests` {
    @Test
    func `a type parameter or an enclosing type's parameter does not collide with the method's`() {
        #expect(Generic(value: "a").fold("", +) == "a")
        #expect(Outer<Int>.Inner(value: "a", other: 1).fold("", +) == "a")
        #expect(Named<Int>.Inner(value: "a", other: 1).fold("", +) == "a")
    }

    @Test
    func `recursive positions are folded in order`() {
        #expect(Tree.node(.leaf("A"), .leaf("B")).fold("", +) == "AB")
        #expect(List.cons("A", .cons("B", .end)).fold("", +) == "AB")
        let leaf = Node(value: "B", children: [], next: nil, unrelated: [])
        let last = Node(value: "C", children: [], next: nil, unrelated: [])
        #expect(Node(value: "A", children: [leaf], next: [last], unrelated: []).fold("", +) == "ABC")
    }

    @Test
    func `a typealias of the declaration is followed`() {
        #expect(Aliased.many(["A", "B"]).fold("", +) == "AB")
        #expect(Hidden(count: 1, value: "a").fold("", +) == "a")
    }

    @Test
    func `a declaration that holds no element returns the initial value`() {
        #expect(Tagged<String>(count: 1).fold("start", +) == "start")
        #expect(Constants<String>.a(1).fold("start", +) == "start")
        #expect(Constants<String>.b.fold("start", +) == "start")
    }

    @Test
    func `qualified optional and array are folded`() {
        #expect(Qualified(a: "A", b: ["B"], c: (1, [:], "C")).fold("", +) == "ABC")
    }
}
