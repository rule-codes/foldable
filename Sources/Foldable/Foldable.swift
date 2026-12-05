@attached(member, names: arbitrary)
public macro Foldable() =
    #externalMacro(
        module: "Foldable_Macro",
        type: "Macro"
    )
