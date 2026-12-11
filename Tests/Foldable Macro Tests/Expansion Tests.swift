import Foldable_Macro
import SwiftParser
import SwiftSyntax
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacrosGenericTestSupport
import Testing

enum `Expansion Tests` {}

extension `Expansion Tests` {
    static func refused(_ source: String) -> Bool {
        let statement = Parser.parse(source: source).statements.first?.item
        let expansion: [DeclSyntax]
        if let structure = statement?.as(StructDeclSyntax.self) {
            expansion = Derivation.expansion(of: structure)
        } else if let enumeration = statement?.as(EnumDeclSyntax.self) {
            expansion = Derivation.expansion(of: enumeration)
        } else {
            return false
        }
        return expansion.count == 1 && expansion[0].as(MacroExpansionDeclSyntax.self)?.macroName.text == "error"
    }
}

extension `Expansion Tests` {
    @Suite
    struct `Foldable refusals` {
        @Test
        func `a declaration that is not a struct or enum is refused at the attribute`() {
            assertMacroExpansion(
                """
                @Foldable
                class Box<Element> {}
                """,
                expandedSource: """
                    class Box<Element> {}
                    """,
                diagnostics: [
                    DiagnosticSpec(message: "@Foldable applies to a generic struct or enum declaration.", line: 1, column: 1)
                ],
                macroSpecs: ["Foldable": MacroSpec(type: Foldable_Macro::Macro.self)],
                failureHandler: { failure in Issue.record(Comment(rawValue: failure.message)) }
            )
        }

        @Test
        func `a declaration without exactly one type parameter is refused`() {
            #expect(`Expansion Tests`.refused("struct None { var value: Int }"))
            #expect(`Expansion Tests`.refused("struct Two<A, B> { var a: A; var b: B }"))
            #expect(`Expansion Tests`.refused("enum None { case value(Int) }"))
            #expect(`Expansion Tests`.refused("enum Two<A, B> { case a(A), b(B) }"))
        }

        @Test
        func `a constrained type parameter or a where clause is refused`() {
            #expect(`Expansion Tests`.refused("struct Box<Element: Hashable> { var value: Element }"))
            #expect(`Expansion Tests`.refused("struct Box<Element> where Element: Hashable { var value: Element }"))
            #expect(`Expansion Tests`.refused("enum Box<Element: Hashable> { case value(Element) }"))
            #expect(`Expansion Tests`.refused("enum Box<Element> where Element: Hashable { case value(Element) }"))
        }

        @Test
        func `the type parameter outside an array, optional or tuple is refused`() {
            #expect(`Expansion Tests`.refused("struct Box<Element> { var values: Set<Element> }"))
            #expect(`Expansion Tests`.refused("struct Box<Element> { var make: () -> Element }"))
            #expect(`Expansion Tests`.refused("enum Box<Element> { case values([String: Element]) }"))
        }

        @Test
        func `the type parameter directly, in an array, an optional or a tuple is accepted`() {
            #expect(!`Expansion Tests`.refused("struct Box<Element> { var a: Element; var b: [Element]; var c: Element?; var d: (Element, Int) }"))
            #expect(!`Expansion Tests`.refused("enum Box<Element> { case a(Element), b([Element]), c(Element?), d((Element, Int)) }"))
        }
    }
}
