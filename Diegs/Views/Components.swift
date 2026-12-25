import SwiftUI
import PhotosUI
import UIKit

/// Lets the user take a photo with the camera or pick one from the library.
struct PhotoInput: View {
    @Binding var data: Data?
    var placeholder: String = "Pievieno foto"
    var height: CGFloat = 240

    @State private var item: PhotosPickerItem?
    @State private var showCamera = false
    @State private var failed = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            PhotoTile(data: data, symbol: "camera", tint: Color(white: 0.91), radius: 22, maxSide: 1600)
                .frame(height: height)
                .frame(maxWidth: .infinity)
                .overlay {
                    if data == nil {
                        Text(placeholder)
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                            .offset(y: 30)
                    }
                }
            HStack(spacing: 8) {
                PhotosPicker(selection: $item, matching: .images) {
                    Image(systemName: "photo.on.rectangle")
                        .frame(width: 44, height: 44)
                        .background(.white, in: Circle())
                        .foregroundStyle(Theme.ink)
                }
                .accessibilityLabel("Izvēlēties no galerijas")
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { showCamera = true } label: {
                        Image(systemName: "camera.fill")
                            .frame(width: 44, height: 44)
                            .background(Theme.thread, in: Circle())
                            .foregroundStyle(.white)
                    }
                    .accessibilityLabel("Uzņemt foto")
                }
            }
            .padding(12)
        }
        .onChange(of: item) { _, newItem in
            guard let newItem else { return }
            Task {
                if let raw = try? await newItem.loadTransferable(type: Data.self),
                   let image = UIImage(data: raw) {
                    data = ImageUtil.jpeg(image)
                } else {
                    failed = true
                }
                item = nil
            }
        }
        .alert("Neizdevās ielādēt bildi", isPresented: $failed) {
            Button("Labi", role: .cancel) {}
        } message: {
            Text("Ja bilde glabājas iCloud, vajadzīgs internets. Pamēģini vēlreiz vai izvēlies citu.")
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                if let image { data = ImageUtil.jpeg(image) }
                showCamera = false
            }
            .ignoresSafeArea()
        }
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    let onFinish: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.onFinish(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onFinish(nil)
        }
    }
}

struct FieldLabel: View {
    let text: String
    var body: some View {
        Text(text).font(.footnote.weight(.bold)).foregroundStyle(Theme.ink)
    }
}

struct TextFieldBox: View {
    let label: String
    @Binding var text: String
    var prompt: String = ""
    var axis: Axis = .horizontal

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel(text: label)
            TextField(prompt, text: $text, axis: axis)
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(.white, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
        }
    }
}

/// A big −/+ control for metres, in 0.1 m steps.
struct MetersStepper: View {
    let label: String
    @Binding var value: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel(text: label)
            HStack {
                Button { value = max(0, ((value - 0.1) * 10).rounded() / 10) } label: {
                    Text("−").font(.title2).frame(width: 44, height: 44)
                        .background(Theme.ground, in: RoundedRectangle(cornerRadius: 10))
                }
                .accessibilityLabel("Mazāk par 0,1 metru")
                Spacer()
                Text("\(value.meters) m").font(Theme.title(24))
                Spacer()
                Button { value = ((value + 0.1) * 10).rounded() / 10 } label: {
                    Text("+").font(.title2).frame(width: 44, height: 44)
                        .background(Theme.ground, in: RoundedRectangle(cornerRadius: 10))
                }
                .accessibilityLabel("Vairāk par 0,1 metru")
            }
            .foregroundStyle(Theme.ink)
            .padding(6)
            .background(.white, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
        }
    }
}

struct ErrorBanner: View {
    let message: String
    var body: some View {
        Label(message, systemImage: "exclamationmark.triangle")
            .font(.subheadline)
            .foregroundStyle(Theme.thread)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Theme.threadSoft, in: RoundedRectangle(cornerRadius: 14))
    }
}
