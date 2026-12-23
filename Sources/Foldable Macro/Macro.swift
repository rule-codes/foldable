public import SwiftSyntax
public import SwiftSyntaxMacros

public struct Macro: MemberMacro {}

extension Macro {
    public static func expansion(
        of _: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo _: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws(MacroExpansionErrorMessage) -> [DeclSyntax] {
        let enclosing = Set(context.lexicalContext.flatMap { $0.tokens(viewMode: .sourceAccurate).map(\.text) })
        if let enumeration = declaration.as(EnumDeclSyntax.self) {
            return Derivation.expansion(of: enumeration, avoiding: enclosing)
        }
        guard let declaration = declaration.as(StructDeclSyntax.self) else {
            throw MacroExpansionErrorMessage(
                "@Foldable applies to a generic struct or enum declaration."
            )
        }
        return Derivation.expansion(of: declaration, avoiding: enclosing)
    }
}
