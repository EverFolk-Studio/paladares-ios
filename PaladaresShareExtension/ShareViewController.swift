import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Share Extension entry point to save a shared restaurant link or text into Paladares.
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        handleSharedInput()
    }

    private func handleSharedInput() {
        guard let item = extensionContext?.inputItems.first as? NSExtensionItem,
              let providers = item.attachments, !providers.isEmpty else {
            finishExtension()
            return
        }

        Task {
            var extractedURL = ""
            var extractedText = item.attributedContentText?.string ?? ""

            for provider in providers {
                if extractedURL.isEmpty, provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    if let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL {
                        extractedURL = url.absoluteString
                    }
                }
                if extractedText.isEmpty, provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                    if let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String {
                        extractedText = text
                    }
                }
            }

            let cleanText = extractedText.trimmingCharacters(in: .whitespacesAndNewlines)
            let guessedName: String
            if !cleanText.isEmpty, !cleanText.lowercased().hasPrefix("http") {
                guessedName = String(cleanText.components(separatedBy: .newlines).first?.prefix(80) ?? "Nuevo sitio")
            } else if let host = URL(string: extractedURL)?.host {
                guessedName = host.replacingOccurrences(of: "www.", with: "")
            } else {
                guessedName = "Nuevo restaurante"
            }

            let pending = PendingSharedPlace(
                name: guessedName,
                websiteURL: extractedURL,
                notes: cleanText,
                createdAt: .now
            )
            SharedInboxStore.savePending(pending)

            await MainActor.run {
                showSavedAlert(name: guessedName)
            }
        }
    }

    private func showSavedAlert(name: String) {
        let alert = UIAlertController(
            title: "Guardado en Paladares",
            message: "Abre Paladares para completar y añadir «\(name)» a tu lista.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Listo", style: .default) { [weak self] _ in
            self?.finishExtension()
        })
        present(alert, animated: true)
    }

    private func finishExtension() {
        extensionContext?.completeRequest(returningItems: nil)
    }
}
