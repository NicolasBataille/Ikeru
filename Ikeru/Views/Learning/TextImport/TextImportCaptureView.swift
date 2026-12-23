import SwiftUI
import UIKit
import PhotosUI
import AVFoundation
import IkeruCore

// MARK: - TextImportCaptureView

/// La première porte de « apporte ton propre texte » : coller, taper, ou
/// photographier.
///
/// ## Une seule zone de texte, jamais deux modes
///
/// Le texte reconnu par l'appareil photo atterrit dans **le même champ** que le
/// texte collé, et y reste éditable. La vision est explicite : « la correction
/// est un moment d'apprentissage, pas une corvée cachée ». Un écran « voici ce
/// que j'ai lu, valide ou recommence » ferait de la correction un mode à part ;
/// ici c'est une édition ordinaire.
///
/// ## L'OCR n'est pas fait ici
///
/// La reconnaissance est le chantier d'à côté. Cette vue prend une fermeture et
/// se contente d'afficher son résultat — ce qui garde `Vision` hors de ce
/// fichier et rend l'écran utilisable sans appareil photo.
struct TextImportCaptureView: View {

    @Bindable var viewModel: TextImportViewModel

    /// Reconnaît le japonais d'une image encodée (JPEG/PNG/HEIC).
    ///
    /// Contrat : renvoyer le texte lu tel quel, ou lever une
    /// `TextRecognitionError` — dont le `messageKey` est affiché à
    /// l'utilisateur. Une chaîne vide est traitée comme
    /// `.noHorizontalTextFound` : c'est la même chose vue de l'écran. Ne jamais
    /// renvoyer un texte inventé ou « corrigé » — ce qui sort d'ici devient le
    /// texte de l'utilisateur, et il en garde la main.
    ///
    /// Par défaut : le service embarqué (`TextRecognitionService`), 100 %
    /// hors ligne. Le paramètre existe pour l'injecter autrement — aperçus,
    /// tests, ou un moteur différent plus tard.
    ///
    /// Isolée sur le `MainActor` parce que l'appelant l'est : la fermeture peut
    /// capturer aussi bien un service `MainActor` qu'un acteur de fond, sans
    /// contrainte `Sendable` sur le site d'appel.
    /// Rend le texte retenu **et** le nombre de fragments écartés, pour que
    /// l'écran puisse dire qu'il n'a pas tout pris. Un filtre invisible est un
    /// filtre incorrigible.
    var onRecognizeImage: @MainActor (Data) async throws -> (text: String, discarded: Int)
        = TextImportCaptureView.recognizeOnDevice

    @State private var photoItem: PhotosPickerItem?
    @State private var showLibrary = false
    @State private var showCamera = false
    @State private var isRecognizing = false
    /// Clé de catalogue du dernier échec de reconnaissance, `nil` sinon.
    /// C'est `TextRecognitionError.messageKey` qui la fournit : le message sur
    /// le texte vertical appartient au service qui l'a mesuré, pas à l'écran.
    @State private var recognitionErrorKey: String?

    /// Combien de morceaux de texte la reconnaissance a écartés parce qu'ils
    /// n'étaient pas le sujet de la photo — chrome d'une app, légendes,
    /// vignettes. Zéro tant qu'aucune photo n'a été lue.
    @State private var discardedFragmentCount = 0
    @State private var pasteboardWasEmpty = false
    /// Vrai quand l'accès à l'appareil photo a été refusé (ou est restreint).
    /// `UIImagePickerController` ne prévient de rien dans ce cas : il se
    /// présente et affiche un aperçu noir. On l'intercepte avant.
    @State private var cameraAccessDenied = false
    @FocusState private var isEditing: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var trimmedDraft: String {
        viewModel.draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canAnalyze: Bool {
        !trimmedDraft.isEmpty && !viewModel.isAnalyzing && !isRecognizing
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: IkeruTheme.Spacing.lg) {
                header
                VStack(alignment: .leading, spacing: 12) {
                    editor
                    if !trimmedDraft.isEmpty { analyzeButton }
                    sourceButtons
                    statusMessages
                }
                if trimmedDraft.isEmpty { samples }
            }
            .padding(.horizontal, IkeruTheme.Spacing.lg)
            .padding(.bottom, 120)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: trimmedDraft.isEmpty)
        }
        .scrollDismissesKeyboard(.interactively)
        .photosPicker(isPresented: $showLibrary, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { await loadFromLibrary(item) }
        }
        .fullScreenCover(isPresented: $showCamera) {
            TextImportCameraPicker(
                onCapture: { data in
                    showCamera = false
                    Task { await recognize(data) }
                },
                onCancel: { showCamera = false }
            )
            .ignoresSafeArea()
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: IkeruTheme.Spacing.xs) {
            LivingLabel(.texts, "Study.Text", alignment: .leading, helpSize: 14)
                .font(.ikeruHeading1)
                .foregroundStyle(Color.ikeruTextPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Text.Capture.Intro")
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Editor

    /// The field is the draft's only truth: nothing rewrites it behind the
    /// learner's back, and recognised text is added to it, never swapped in.
    private var editor: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return ZStack(alignment: .topLeading) {
            TextEditor(text: $viewModel.draft)
                .font(.ikeruBodyLarge)
                .lineSpacing(5)
                .foregroundStyle(Color.ikeruTextPrimary)
                .scrollContentBackground(.hidden)
                // A ceiling as well as a floor: the field grows with its
                // content, and three thousand characters would push the way
                // forward far below the screen, or under the keyboard.
                .frame(minHeight: 118, maxHeight: isEditing ? 118 : 300)
                .padding(12)
                .focused($isEditing)
                .autocorrectionDisabled()
                .accessibilityLabel("TextImport.Capture.Field")
            if viewModel.draft.isEmpty {
                Text("TextImport.Capture.Placeholder")
                    .font(.ikeruBodyLarge)
                    .foregroundStyle(Color.ikeruTextSecondary)
                    .padding(.horizontal, 17)
                    .padding(.vertical, 20)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .background(Color.ikeruSurface, in: shape)
        .overlay(shape.strokeBorder(isEditing ? Color.ikeruPrimaryAccent : .ikeruHairline, lineWidth: isEditing ? 2 : 1))
    }

    // MARK: - Where the text comes from

    private var sourceButtons: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            sourceButton(icon: "doc.on.clipboard", label: "TextImport.Capture.Paste") {
                pasteFromClipboard()
            }
            sourceButton(icon: "photo", label: "Text.Capture.Photo") {
                showLibrary = true
            }
            // This tests the hardware, not the permission: see
            // `presentCameraIfAllowed`.
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                sourceButton(icon: "camera", label: "Text.Capture.Camera") {
                    Task { await presentCameraIfAllowed() }
                }
            }
        }
        .disabled(isRecognizing)
        .opacity(isRecognizing ? 0.5 : 1)
    }

    private func sourceButton(
        icon: String, label: LocalizedStringKey, action: @escaping () -> Void
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 15, weight: .medium))
                Text(label)
                    .font(.ikeruBody.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(Color.ikeruPrimaryAccent)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(Color.ikeruPrimaryAccent.opacity(0.09), in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Texts to try

    /// Someone who came to look, with nothing to paste, still gets to read.
    private var samples: some View {
        WordSection("Text.Samples") {
            VStack(spacing: 0) {
                ForEach(SampleText.all) { sample in
                    if sample.id != SampleText.all.first?.id { IkeruDivider() }
                    Button { viewModel.begin(with: sample.japanese, source: .paste) } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(sample.title)
                                    .font(.ikeruBodyLarge.weight(.semibold))
                                    .foregroundStyle(Color.ikeruTextPrimary)
                                Text(verbatim: sample.japanese)
                                    .font(.ikeruBody)
                                    .foregroundStyle(Color.ikeruTextSecondary)
                                    .lineLimit(1)
                            }
                            .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.up.left")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.ikeruTextTertiary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityHint(Text("Text.Samples.Hint"))
                    .accessibilityIdentifier("textImport.sample")
                }
            }
            .sheetSurface()
        }
    }

    // MARK: - Status

    @ViewBuilder
    private var statusMessages: some View {
        if isRecognizing {
            notice("TextImport.Capture.Recognizing", icon: "text.viewfinder", showsSpinner: true)
        }
        // Names the real limit (no vertical text) rather than « failed »: that
        // is what lets the learner decide to type it instead.
        if let recognitionErrorKey {
            notice(LocalizedStringKey(recognitionErrorKey), icon: "character.textbox", tint: .ikeruWarning)
        }
        // Without permission the camera shows a black preview and says nothing.
        if cameraAccessDenied {
            VStack(alignment: .leading, spacing: 0) {
                notice("Text.Capture.CameraDenied", icon: "camera", tint: .ikeruWarning)
                Button("Open Settings") { openSettings() }
                    .font(.ikeruBody.weight(.semibold))
                    .foregroundStyle(Color.ikeruPrimaryAccent)
                    .frame(minHeight: 44)
            }
        }
        // What was left out is said, so the learner can tell an interface that
        // was rightly dropped from a line that is missing.
        if discardedFragmentCount > 0 {
            notice("Text.Capture.Filtered \(discardedFragmentCount)", icon: "scissors")
        }
        if pasteboardWasEmpty {
            notice("Text.Capture.ClipboardEmpty", icon: "doc.on.clipboard")
        }
        // Only known after a try: `analyzeDraft()` is what asks the dictionary.
        if !viewModel.dictionaryAvailable {
            notice("Text.Capture.NoDictionary", icon: "exclamationmark.triangle", tint: .ikeruDanger)
        }
    }

    private func notice(
        _ message: LocalizedStringKey, icon: String, tint: Color = .ikeruTextSecondary, showsSpinner: Bool = false
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if showsSpinner {
                ProgressView().controlSize(.small).tint(tint)
            } else {
                Image(systemName: icon).font(.system(size: 14, weight: .medium)).foregroundStyle(tint)
            }
            Text(message)
                .font(.ikeruBody)
                .foregroundStyle(Color.ikeruTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Analyze

    private var analyzeButton: some View {
        Button {
            isEditing = false
            Task { await viewModel.analyzeDraft() }
        } label: {
            HStack(spacing: 8) {
                if viewModel.isAnalyzing { ProgressView().controlSize(.small).tint(Color.ikeruOnAccent) }
                if viewModel.isAnalyzing {
                    Text("TextImport.Capture.Analyzing")
                } else {
                    LivingLabel(.read, "TextImport.Capture.Analyze")
                }
            }
            .frame(maxWidth: .infinity)
        }
        .ikeruButtonStyle(.primary)
        .disabled(!canAnalyze)
        .accessibilityIdentifier("textImport.analyze")
    }

    // MARK: - Actions

    /// Ouvre l'appareil photo **seulement** si l'accès est accordé.
    ///
    /// `UIImagePickerController.isSourceTypeAvailable(.camera)` répond sur le
    /// matériel, pas sur l'autorisation : sur un téléphone où l'accès a été
    /// refusé, le bouton existe, la vue plein écran se présente, et
    /// l'utilisateur regarde un rectangle noir sans savoir pourquoi. Le refus
    /// est un état à nommer, pas un écran vide.
    private func presentCameraIfAllowed() async {
        cameraAccessDenied = false
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            showCamera = true
        case .notDetermined:
            // Demander nous-mêmes plutôt que de laisser le picker le faire :
            // sinon un refus au moment du prompt laisse le picker présenté sur
            // un aperçu noir.
            if await AVCaptureDevice.requestAccess(for: .video) {
                showCamera = true
            } else {
                cameraAccessDenied = true
            }
        default:
            cameraAccessDenied = true
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    /// Colle le presse-papiers. Quand le champ contient déjà quelque chose, le
    /// texte s'ajoute : effacer ce que l'utilisateur a tapé serait réécrire son
    /// texte, ce que cette feature ne fait jamais.
    private func pasteFromClipboard() {
        pasteboardWasEmpty = false
        recognitionErrorKey = nil
        cameraAccessDenied = false
        let clipboard = (UIPasteboard.general.string ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clipboard.isEmpty else {
            pasteboardWasEmpty = true
            return
        }
        viewModel.begin(with: merged(with: clipboard), source: .paste)
    }

    private func loadFromLibrary(_ item: PhotosPickerItem) async {
        photoItem = nil
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            recognitionErrorKey = TextRecognitionError.imageUnreadable.messageKey
            return
        }
        await recognize(data)
    }

    private func recognize(_ data: Data) async {
        pasteboardWasEmpty = false
        recognitionErrorKey = nil
        cameraAccessDenied = false
        discardedFragmentCount = 0
        isRecognizing = true
        defer { isRecognizing = false }

        do {
            let outcome = try await onRecognizeImage(data)
            let recognized = outcome.text.trimmingCharacters(in: .whitespacesAndNewlines)
            // Un résultat vide est la même chose que « rien reconnu » vue de
            // l'écran : on ne montre jamais un « résultat » vide.
            guard !recognized.isEmpty else {
                recognitionErrorKey = TextRecognitionError.noHorizontalTextFound.messageKey
                return
            }
            discardedFragmentCount = outcome.discarded
            viewModel.begin(with: merged(with: recognized), source: .photo)
        } catch let error as TextRecognitionError {
            recognitionErrorKey = error.messageKey
        } catch {
            recognitionErrorKey = TextRecognitionError.recognitionFailed("").messageKey
        }
    }

    // MARK: - Reconnaissance par défaut

    /// Adaptateur vers le service embarqué : lui passer les octets tels quels
    /// et le laisser faire le travail — y compris lire l'orientation EXIF du
    /// fichier et décider que « rien de lisible » se dit
    /// `noHorizontalTextFound`.
    ///
    /// L'orientation n'est pas cosmétique : `VNImageRequestHandler` reçoit un
    /// `CGImage` nu, sans EXIF, donc une photo prise en portrait arriverait
    /// couchée et ne serait pas lue — et l'écran accuserait « texte vertical »
    /// une page parfaitement horizontale. C'est exactement ce que la surcharge
    /// `recognizeText(in: Data)` prend en charge, en lisant le tag sur la
    /// source ImageIO. Passer par elle plutôt que de redresser ici évite en
    /// prime de redessiner une image de 12 Mpx sur le `MainActor`.
    static func recognizeOnDevice(_ data: Data) async throws -> (text: String, discarded: Int) {
        let recognized = try await TextRecognitionService().recognizeText(in: data)
        return (recognized.text, recognized.discardedFragmentCount)
    }

    /// Passer par `begin(with:source:)` plutôt que d'écrire `draft` directement :
    /// c'est lui qui porte la provenance. Sans ça, un texte photographié serait
    /// enregistré dans le journal comme collé.
    private func merged(with addition: String) -> String {
        trimmedDraft.isEmpty ? addition : viewModel.draft + "\n" + addition
    }
}

// MARK: - Texts to try

private struct SampleText: Identifiable {
    let id: Int
    let title: LocalizedStringKey
    let japanese: String

    static var all: [SampleText] { [
        SampleText(id: 0, title: "Text.Sample.Park", japanese: "今日はいい天気です。朝、公園へ行きました。犬が三匹いました。とてもかわいかったです。"),
        SampleText(id: 1, title: "Text.Sample.Station", japanese: "すみません、駅はどこですか。まっすぐ行って、右に曲がってください。"),
        SampleText(id: 2, title: "Text.Sample.Door", japanese: "本日はお休みです。明日は九時に開きます。"),
    ] }
}

// MARK: - TextImportCameraPicker

/// Pont minimal vers `UIImagePickerController` : SwiftUI n'expose pas de prise
/// de vue photo native en iOS 17, et `ShareSheet` est le précédent maison pour
/// ce genre d'enveloppe.
private struct TextImportCameraPicker: UIViewControllerRepresentable {

    let onCapture: (Data) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onCapture: onCapture, onCancel: onCancel)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {

        private let onCapture: (Data) -> Void
        private let onCancel: () -> Void

        init(onCapture: @escaping (Data) -> Void, onCancel: @escaping () -> Void) {
            self.onCapture = onCapture
            self.onCancel = onCancel
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            guard let image = info[.originalImage] as? UIImage,
                  let data = image.jpegData(compressionQuality: 0.9) else {
                onCancel()
                return
            }
            onCapture(data)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onCancel()
        }
    }
}
