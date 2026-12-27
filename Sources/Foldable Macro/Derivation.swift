import Algebra_Shape_Syntax
public import SwiftSyntax
import SwiftSyntaxBuilder

public enum Derivation {}

extension Derivation {
    private struct Names {
        let type: String
        let parameter: String
        let folded: String
        let recursion: String
        let other: String

        init(type: String, parameter: String, declaration: some DeclGroupSyntax, avoiding: Set<String>) {
            self.type = type
            self.parameter = parameter
            folded = Algebra.Shape.Syntax.Member.unused("Folded", in: declaration, avoiding: avoiding)
            recursion = Algebra.Shape.Syntax.Member.unused("Recursion", in: declaration, avoiding: avoiding)
            other = Algebra.Shape.Syntax.Member.unused("other", in: declaration, avoiding: avoiding)
        }
    }

    private final class Recursive: SyntaxRewriter {
        let names: Names

        init(_ names: Names) {
            self.names = names
            super.init(viewMode: .sourceAccurate)
        }

        override func visit(_ node: IdentifierTypeSyntax) -> TypeSyntax {
            let arguments = node.genericArgumentClause?.arguments.map(\.argument.trimmedDescription)
            guard node.moduleSelector == nil,
                (node.name.text == "Self" && arguments == nil)
                    || (node.name.text == names.type && (arguments == nil || arguments == [names.parameter]))
            else { return super.visit(node) }
            return TypeSyntax(IdentifierTypeSyntax(name: .identifier(names.recursion)))
                .with(\.leadingTrivia, node.leadingTrivia)
                .with(\.trailingTrivia, node.trailingTrivia)
        }

        override func visit(_ node: MemberTypeSyntax) -> TypeSyntax { TypeSyntax(node) }
    }

    private final class Spelled: SyntaxVisitor {
        let parameters: Set<String>
        var found: String?

        init(_ parameters: Set<String>) {
            self.parameters = parameters
            super.init(viewMode: .sourceAccurate)
        }

        override func visit(_ node: IdentifierTypeSyntax) -> SyntaxVisitorContinueKind {
            if node.moduleSelector == nil, ["Array", "Optional"].contains(node.name.text),
                node.genericArgumentClause != nil,
                !Algebra.Shape.Syntax.Expression.references(in: TypeSyntax(node), parameters: parameters).isEmpty
            {
                found = node.trimmedDescription
            }
            return .visitChildren
        }
    }

    private static func expression(of type: TypeSyntax, names: Names) throws(Algebra.Shape.Failure) -> Algebra.Shape.Syntax.Expression {
        let parameters: Set<String> = [names.parameter, names.recursion]
        let rewritten = Recursive(names).visit(type)
        let spelled = Spelled(parameters)
        spelled.walk(rewritten)
        if let found = spelled.found {
            throw Algebra.Shape.Failure(
                "cannot tell that `\(found.replacing(names.recursion, with: names.type))` is the standard library's type; write `[…]`, `…?`, `Swift.Array` or `Swift.Optional`"
            )
        }
        let expression = Algebra.Shape.Syntax.Expression(rewritten, parameters: parameters)
        if let reason = expression.diagnostic { throw Algebra.Shape.Failure(reason) }
        return expression
    }

    private static func reduce(_ type: Algebra.Shape.Syntax.Expression, value: String, names: Names) throws(Algebra.Shape.Failure) -> String {
        do {
            return try Algebra.Shape.Syntax.Traversal.interpret(
                type,
                value: value,
                parameters: [names.parameter, names.recursion],
                constant: { _, _ in "" },
                transform: { parameter, value in
                    parameter == names.parameter ? "result = combine(result, \(value))" : "result = \(value).fold(result, combine)"
                },
                collection: { optional, value, binding, body in
                    if body.isEmpty { return "" }
                    return optional ? "if let \(binding) = \(value) { \(body) }" : "for \(binding) in \(value) { \(body) }"
                },
                product: { _, parts, _ in parts.map { $0.1 }.filter { !$0.isEmpty }.joined(separator: "\n") }
            )
        } catch {
            throw Algebra.Shape.Failure(String(describing: error))
        }
    }

    private static func replaced(_ type: Algebra.Shape.Syntax.Expression, names: Names) -> String {
        type.spelling(replacing: [names.parameter: names.folded, names.recursion: "\(names.type)<\(names.folded)>"])
    }

    private static func members(access: String, parameter: String, folded: String, body: [String]) -> [DeclSyntax] {
        [
            declaration(
                """
                \(access)func fold<\(folded)>(_ initial: \(folded), _ combine: (\(folded), \(parameter)) -> \(folded)) -> \(folded) {
                    \(body.joined(separator: "\n"))
                }
                """
            ),
            declaration(
                """
                \(access)func foldMap<\(folded)>(_ monoid: Algebra::Algebra.Monoid<\(folded)>, _ transform: (\(parameter)) -> \(folded)) -> \(folded) {
                    fold(monoid.identity) { monoid.combining($0, transform($1)) }
                }
                """
            ),
        ]
    }

    private static func declaration(_ source: String) -> DeclSyntax { DeclSyntax(stringLiteral: source) }

    private static func failure(_ error: Algebra.Shape.Failure) -> [DeclSyntax] {
        [declaration("#error(\(String(reflecting: String(describing: error))))")]
    }

    private static func requireType(_ clause: GenericParameterClauseSyntax?) throws(Algebra.Shape.Failure) {
        guard clause?.parameters.allSatisfy({ $0.specifier == nil }) ?? true else {
            throw Algebra.Shape.Failure("@Foldable does not support a parameter pack or a value parameter")
        }
    }

    private static func shape(of structure: StructDeclSyntax) throws(Algebra.Shape.Failure) -> Algebra.Shape.Syntax.Product {
        do {
            return try Algebra.Shape.Syntax.Product(structure, arity: Cardinal.one, memberwise: .waived)
        } catch {
            throw Algebra.Shape.Failure(String(describing: error))
        }
    }

    public static func expansion(of structure: StructDeclSyntax, avoiding: Set<String> = []) -> [DeclSyntax] {
        do throws(Algebra.Shape.Failure) {
            try requireType(structure.genericParameterClause)
            guard let parameter = structure.genericParameterClause?.parameters.first else {
                _ = try shape(of: structure)
                throw Algebra.Shape.Failure("@Foldable requires one unconstrained type parameter")
            }
            let names = Names(type: structure.name.text, parameter: parameter.name.text, declaration: structure, avoiding: avoiding)
            let shape = try shape(of: structure.with(\.memberBlock, Recursive(names).visit(structure.memberBlock)))
            var checks: [String] = []
            var steps: [String] = []
            for field in shape.properties.fields {
                let resolved = try Algebra.Shape.Syntax.Member.resolving(field.type, in: shape.declaration)
                let type = try expression(of: resolved, names: names)
                checks.append("let _: \(replaced(type, names: names)) = \(names.other).\(field.name)")
                steps.append(try reduce(type, value: "self.\(field.name)", names: names))
            }
            steps.removeAll(where: \.isEmpty)
            var body: [String] = []
            if !checks.isEmpty {
                body.append("_ = { (\(names.other): \(names.type)<\(names.folded)>) in \(checks.joined(separator: "\n")) }")
            }
            body += steps.isEmpty ? ["return initial"] : ["var result = initial"] + steps + ["return result"]
            return members(access: shape.access, parameter: names.parameter, folded: names.folded, body: body)
        } catch { return failure(error) }
    }

    public static func expansion(of enumeration: EnumDeclSyntax, avoiding: Set<String> = []) -> [DeclSyntax] {
        do throws(Algebra.Shape.Failure) {
            try requireType(enumeration.genericParameterClause)
            guard let clause = enumeration.genericParameterClause, clause.parameters.count == 1,
                let parameter = clause.parameters.first, parameter.inheritedType == nil, enumeration.genericWhereClause == nil
            else {
                throw Algebra.Shape.Failure("@Foldable requires one unconstrained type parameter")
            }
            guard !Algebra.Shape.Syntax.Recursion.hasConditionalCases(enumeration) else {
                throw Algebra.Shape.Failure("@Foldable does not support enum cases inside `#if`")
            }
            let cases = Algebra.Shape.Syntax.Recursion.elements(of: enumeration)
            guard Set(cases.map(\.name.text)).count == cases.count else {
                throw Algebra.Shape.Failure("@Foldable does not support two enum cases of one name")
            }
            let names = Names(type: enumeration.name.text, parameter: parameter.name.text, declaration: enumeration, avoiding: avoiding)
            var checks: [String] = []
            var arms: [String] = []
            var contributes = false
            for item in cases {
                var steps: [String] = []
                var bindings: [String] = []
                var others: [String] = []
                var expected: [String] = []
                for (offset, payload) in Algebra.Shape.Syntax.Recursion.parameters(of: item).enumerated() {
                    let resolved = try Algebra.Shape.Syntax.Member.resolving(payload.type, in: enumeration)
                    let type = try expression(of: resolved, names: names)
                    let step = try reduce(type, value: "value\(offset)", names: names)
                    bindings.append(step.isEmpty ? "_" : "let value\(offset)")
                    others.append("let \(names.other)\(offset)")
                    expected.append("let _: \(replaced(type, names: names)) = \(names.other)\(offset)")
                    steps.append(step)
                }
                steps.removeAll(where: \.isEmpty)
                if !expected.isEmpty {
                    checks.append(
                        "if case .\(item.name.text)(\(others.joined(separator: ", "))) = \(names.other) { \(expected.joined(separator: "\n")) }"
                    )
                }
                if steps.isEmpty {
                    arms.append("case .\(item.name.text): break")
                } else {
                    contributes = true
                    arms.append("case .\(item.name.text)(\(bindings.joined(separator: ", "))): \(steps.joined(separator: "\n"))")
                }
            }
            var body: [String] = []
            if !checks.isEmpty {
                body.append("_ = { (\(names.other): \(names.type)<\(names.folded)>) in \(checks.joined(separator: "\n")) }")
            }
            if cases.isEmpty {
                body.append("switch self {}")
            } else if contributes {
                body += ["var result = initial", "switch self { \(arms.joined(separator: "\n")) }", "return result"]
            } else {
                body.append("return initial")
            }
            return members(
                access: Algebra.Shape.Syntax.Recursion.access(of: enumeration),
                parameter: names.parameter,
                folded: names.folded,
                body: body
            )
        } catch { return failure(error) }
    }
}
