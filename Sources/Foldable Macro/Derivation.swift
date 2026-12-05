public import SwiftSyntax
import SwiftSyntaxBuilder
import Algebra_Shape_Macro_Support

public enum Derivation {}

extension Derivation {
    private static func reduce(_ type: Algebra.Shape.Syntax.Expression, value: String, parameter: String) throws(Algebra.Shape.Failure) -> String {
        do {
            return try Algebra.Shape.Syntax.Traversal.interpret(
                type,
                value: value,
                parameter: parameter,
                constant: { _, _ in "" },
                transform: { "result = combine(result, \($0))" },
                collection: { optional, value, binding, body in
                    optional ? "if let \(binding) = \(value) { \(body) }" : "for \(binding) in \(value) { \(body) }"
                },
                product: { _, parts, _ in parts.map { $0.1 }.joined(separator: "\n") }
            )
        } catch {
            throw Algebra.Shape.Failure(String(describing: error))
        }
    }
    private static func members(access: String, parameter: String, body: String) -> [DeclSyntax] {
        [
            DeclSyntax(
                stringLiteral: """
                    \(access)func fold<Result>(_ initial: Result, _ combine: (Result, \(parameter)) -> Result) -> Result {
                        var result = initial
                        \(body)
                        return result
                    }
                    """
            ),
            DeclSyntax(
                stringLiteral: """
                    \(access)func foldMap<Result>(_ monoid: Algebra::Algebra.Monoid<Result>, _ transform: (\(parameter)) -> Result) -> Result {
                        fold(monoid.identity) { monoid.combining($0, transform($1)) }
                    }
                    """
            ),
        ]
    }
    private static func failure(_ error: Algebra.Shape.Failure) -> [DeclSyntax] {
        [DeclSyntax(stringLiteral: "#error(\(String(reflecting: String(describing: error))))")]
    }
    private static func shape(of structure: StructDeclSyntax) throws(Algebra.Shape.Failure) -> Algebra.Shape.Syntax.Product {
        do {
            return try Algebra.Shape.Syntax.Product.init(structure, arity: Cardinal(1), memberwise: .waived)
        } catch {
            throw Algebra.Shape.Failure(String(describing: error))
        }
    }
    public static func expansion(of structure: StructDeclSyntax) -> [DeclSyntax] {
        do throws(Algebra.Shape.Failure) {
            let shape = try shape(of: structure)
            var parts: [String] = []
            for (offset, field) in shape.fields.enumerated() {
                parts.append(try reduce(field, value: "self.\(shape.properties.fields[offset].name)", parameter: shape.parameters[0]))
            }
            return members(access: shape.access, parameter: shape.parameters[0], body: parts.joined(separator: "\n"))
        } catch { return failure(error) }
    }
    public static func expansion(of enumeration: EnumDeclSyntax) -> [DeclSyntax] {
        do throws(Algebra.Shape.Failure) {
            guard let clause = enumeration.genericParameterClause, clause.parameters.count == 1,
                let parameter = clause.parameters.first, parameter.inheritedType == nil, enumeration.genericWhereClause == nil
            else {
                throw Algebra.Shape.Failure("@Foldable requires one unconstrained type parameter")
            }
            var arms: [String] = []
            for item in Algebra.Shape.Syntax.Recursion.elements(of: enumeration) {
                let payloads = Algebra.Shape.Syntax.Recursion.parameters(of: item)
                var parts: [String] = []
                for (offset, payload) in payloads.enumerated() {
                    parts.append(try reduce(Algebra.Shape.Syntax.Expression(payload.type, parameters: [parameter.name.text]), value: "value\(offset)", parameter: parameter.name.text))
                }
                let body = parts.filter { !$0.isEmpty }.joined(separator: "\n")
                let pattern = payloads.isEmpty ? ".\(item.name.text)" : "let .\(item.name.text)(\(payloads.indices.map { "value\($0)" }.joined(separator: ", ")))"
                let unused = payloads.enumerated().filter { Algebra.Shape.Syntax.Expression($0.element.type, parameters: [parameter.name.text]).polarity(of: parameter.name.text).isEmpty }.map {
                    "_ = value\($0.offset)"
                }.joined(separator: "\n")
                arms.append("case \(pattern): \(unused)\n\(body.isEmpty ? "break" : body)")
            }
            return members(access: Algebra.Shape.Syntax.Recursion.access(of: enumeration), parameter: parameter.name.text, body: "switch self { \(arms.joined(separator: "\n")) }")
        } catch { return failure(error) }
    }
}
