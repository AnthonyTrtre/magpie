import Foundation
import SocleCore

/// Historique dans `~/Library/Application Support/fr.anthony.magpie/` : un JSON lisible seulement par son propriétaire
/// et un dossier d'images PNG. Rien ne sort du Mac.
struct Stockage: Sendable {
    let dossier: URL

    static let standard: Stockage = {
        let dossier = URL.applicationSupportDirectory.appending(path: "fr.anthony.magpie")
        // L'app s'appelait Coffret : on reprend son historique au premier lancement.
        let ancien = URL.applicationSupportDirectory.appending(path: "fr.anthony.coffret")
        if !FileManager.default.fileExists(atPath: dossier.path), FileManager.default.fileExists(atPath: ancien.path) {
            try? FileManager.default.moveItem(at: ancien, to: dossier)
        }
        return Stockage(dossier: dossier)
    }()

    var fichierHistorique: URL { dossier.appending(path: "historique.json") }
    var dossierImages: URL { dossier.appending(path: "images") }

    func urlImage(_ nom: String) -> URL { dossierImages.appending(path: nom) }

    /// Un nom d'image lu dans le JSON ne doit jamais sortir du dossier images.
    static func nomSur(_ nom: String) -> Bool { !nom.isEmpty && !nom.contains("/") && !nom.hasPrefix(".") }

    func charger() -> Historique {
        guard FileManager.default.fileExists(atPath: fichierHistorique.path) else { return Historique() }
        do {
            return try JSONDecoder().decode(Historique.self, from: Data(contentsOf: fichierHistorique))
        } catch {
            // On met le fichier de côté (nom horodaté, jamais écrasé) avant que l'historique vide ne le remplace.
            let date = Date.now.formatted(.iso8601).replacingOccurrences(of: ":", with: "-")
            Journal.app.error("Historique illisible, mis de côté (\(date, privacy: .public)) : \(error.localizedDescription, privacy: .public)")
            try? FileManager.default.moveItem(at: fichierHistorique, to: dossier.appending(path: "historique-illisible-\(date).json"))
            return Historique()
        }
    }

    func enregistrer(_ historique: Historique) throws {
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        try JSONEncoder().encode(historique).write(to: fichierHistorique, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fichierHistorique.path)
    }

    func ecrireImage(_ png: Data) throws -> String {
        try FileManager.default.createDirectory(at: dossierImages, withIntermediateDirectories: true)
        let nom = UUID().uuidString + ".png"
        try png.write(to: urlImage(nom), options: .atomic)
        return nom
    }

    /// Efface les images des éléments retirés de l'historique.
    func nettoyer(_ elements: [Element]) {
        for nom in elements.compactMap(\.fichierImage) where Self.nomSur(nom) {
            try? FileManager.default.removeItem(at: urlImage(nom))
        }
    }

    /// Efface les images que plus aucun élément ne référence (historique mis de côté, écriture interrompue).
    func nettoyerOrphelines(_ gardees: [Element]) {
        let references = Set(gardees.compactMap(\.fichierImage))
        for nom in (try? FileManager.default.contentsOfDirectory(atPath: dossierImages.path)) ?? [] where !references.contains(nom) {
            try? FileManager.default.removeItem(at: urlImage(nom))
        }
    }

    /// « Vider l'historique » : aussi les images et les historiques mis de côté.
    func toutEffacer() {
        try? FileManager.default.removeItem(at: dossierImages)
        for nom in (try? FileManager.default.contentsOfDirectory(atPath: dossier.path)) ?? [] where nom.hasPrefix("historique-illisible") {
            try? FileManager.default.removeItem(at: dossier.appending(path: nom))
        }
    }
}
