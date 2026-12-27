import PocketShelfCore
import SwiftUI

@MainActor
final class SignInModel: ObservableObject {
    enum Phase: Equatable { case credentials, working, code(isRetry: Bool) }

    @Published var email = ""
    @Published var password = ""
    @Published var code = ""
    @Published private(set) var phase = Phase.credentials
    @Published private(set) var error: String?
    private var task: Task<Void, Never>?
    private var codeRequest: CheckedContinuation<String, any Error>?

    func submit(engine: Engine, completion: @escaping (Account) -> Void) {
        phase = .working
        error = nil
        let email = email.trimmingCharacters(in: .whitespaces)
        let password = password
        task = Task {
            do {
                let account = try await engine.signIn(email: email, password: password) { isRetry in
                    try await self.requestCode(isRetry: isRetry)
                }
                self.password = ""
                completion(account)
            } catch is CancellationError {
                phase = .credentials
            } catch {
                self.error = error.localizedDescription
                phase = .credentials
            }
        }
    }

    func submitCode() {
        phase = .working
        codeRequest?.resume(returning: code.filter(\.isNumber))
        codeRequest = nil
        code = ""
    }

    func cancel() {
        task?.cancel()
        codeRequest?.resume(throwing: CancellationError())
        codeRequest = nil
        password = ""
    }

    private func requestCode(isRetry: Bool) async throws -> String {
        try Task.checkCancellation()
        phase = .code(isRetry: isRetry)
        return try await withCheckedThrowingContinuation { codeRequest = $0 }
    }
}

struct SignInView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.presentationMode) private var presentation
    @StateObject private var signIn = SignInModel()
    let engine: Engine

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "person.crop.circle").font(.system(size: 44)).foregroundColor(.accentColor)
            Text("Sign in with your Apple Account").font(.title2.bold())
            switch signIn.phase {
            case .credentials: CredentialsForm(signIn: signIn)
            case .working: ProgressView("Contacting Apple. The first sign-in can take a few minutes.").frame(height: 110)
            case .code(let isRetry): CodeForm(signIn: signIn, isRetry: isRetry)
            }
            HStack {
                Button("Cancel") { presentation.wrappedValue.dismiss() }
                    .keyboardShortcut(.cancelAction).secondaryButton()
                Spacer()
                switch signIn.phase {
                case .credentials:
                    Button("Sign In") { signIn.submit(engine: engine) { model.signedIn(as: $0) } }
                        .keyboardShortcut(.defaultAction).primaryButton()
                        .disabled(signIn.email.isEmpty || signIn.password.isEmpty)
                case .code:
                    Button("Continue") { signIn.submitCode() }
                        .keyboardShortcut(.defaultAction).primaryButton()
                        .disabled(signIn.code.filter(\.isNumber).count != 6)
                case .working:
                    EmptyView()
                }
            }
        }
        .padding(24)
        .frame(width: 420)
        .onDisappear { signIn.cancel() }
    }
}

struct CredentialsForm: View {
    @ObservedObject var signIn: SignInModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Email or phone number", text: $signIn.email).textContentType(.username)
            SecureField("Password", text: $signIn.password).textContentType(.password)
            if let error = signIn.error {
                Text(verbatim: error).font(.callout).foregroundColor(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("ipatool, a third-party open-source tool, sends your password to Apple and saves your sign-in, including the password, in this Mac's keychain. Getting a free app adds it to your account and accepts Apple's current App Store terms.")
                .font(.caption).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .textFieldStyle(RoundedBorderTextFieldStyle())
    }
}

struct CodeForm: View {
    @ObservedObject var signIn: SignInModel
    let isRetry: Bool

    var body: some View {
        VStack(spacing: 10) {
            Text(isRetry ? "That code didn't work. Enter a new one." : "Enter the six-digit code from your other Apple device.")
                .foregroundColor(isRetry ? .red : .secondary)
            TextField("Code", text: $signIn.code)
                .textContentType(.oneTimeCode)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .font(Font.title2.monospacedDigit())
                .multilineTextAlignment(.center)
                .frame(width: 140)
        }
    }
}
