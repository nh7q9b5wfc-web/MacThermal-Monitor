import Foundation

/// Localização das cadeias definidas no pacote (nomes de sensores, categorias, estados).
/// As chaves são identificadores estáveis; os textos estão em `Resources/<língua>.lproj`.
public enum L10n {
    /// Bundle de recursos do módulo (usado também pelos testes de cobertura de traduções).
    public static var bundle: Bundle { .module }

    /// Devolve a cadeia localizada para `key`, usando o recurso do módulo.
    public static func string(_ key: String) -> String {
        NSLocalizedString(key, tableName: nil, bundle: .module, value: key, comment: "")
    }

    /// Cadeia localizada com argumentos no formato `String(format:)`.
    public static func format(_ key: String, _ args: CVarArg...) -> String {
        String(format: string(key), locale: Locale.current, arguments: args)
    }
}
