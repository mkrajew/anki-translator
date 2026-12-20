import SwiftUI

/// Progress bar + title for the first launch steps.
struct OnboardingHeader: View {
    let step: Int
    let title: LocalizedStringKey
    let message: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                ForEach(1...3, id: \.self) { index in
                    Capsule()
                        .fill(index <= step ? Color.accentColor : Color(.systemFill))
                        .frame(height: 4)
                }
            }
            Text("Krok \(step) z 3").font(.footnote).foregroundStyle(.secondary)
            Text(title).font(.title.bold())
            Text(message).font(.body).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Step 1: AnkiWeb login.
struct AnkiLoginStep: View {
    @State private var viewModel: AccountViewModel
    @FocusState private var focus: Field?
    private enum Field { case email, password }

    init(services: any AppServices) {
        _viewModel = State(initialValue: AccountViewModel(services: services))
    }

    var body: some View {
        Form {
            Section {
                OnboardingHeader(
                    step: 1,
                    title: "Połącz z AnkiWeb",
                    message: "Zaloguj się kontem AnkiWeb, aby aplikacja widziała Twoje talie i mogła dodawać do nich słówka."
                )
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            Section {
                TextField("E-mail", text: $viewModel.email)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .email)
                    .submitLabel(.next)
                    .onSubmit { focus = .password }
                SecureField("Hasło", text: $viewModel.password)
                    .textContentType(.password)
                    .focused($focus, equals: .password)
                    .submitLabel(.go)
                    .onSubmit(signIn)
            } footer: {
                Label("Dane logowania zostają w pęku kluczy (Keychain) na tym iPhonie i są wysyłane tylko do AnkiWeb.", systemImage: "lock")
            }
            if let message = viewModel.errorMessage {
                Section {
                    Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                }
            }
            Section {
                Button(action: signIn) {
                    Group {
                        if viewModel.isBusy { ProgressView() } else { Text("Zaloguj i przejdź dalej") }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!viewModel.canSignIn)
            }
            .listRowBackground(Color.clear)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func signIn() {
        Task { await viewModel.signIn() }
    }
}

/// Step 2: OpenAI key.
struct OpenAIKeyStep: View {
    @State private var viewModel: AccountViewModel

    init(services: any AppServices) {
        _viewModel = State(initialValue: AccountViewModel(services: services))
    }

    var body: some View {
        Form {
            Section {
                OnboardingHeader(
                    step: 2,
                    title: "Klucz OpenAI",
                    message: "Tłumaczenia wykonuje OpenAI na Twój koszt. Wklej własny klucz API."
                )
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            Section {
                SecureField("sk-…", text: $viewModel.apiKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onSubmit { Task { await viewModel.saveKey() } }
            } footer: {
                Label("Klucz zostaje w pęku kluczy (Keychain) na tym iPhonie i jest wysyłany tylko do OpenAI.", systemImage: "lock")
            }
            if let message = viewModel.errorMessage {
                Section {
                    Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                }
            }
            Section {
                Button { Task { await viewModel.saveKey() } } label: {
                    Group {
                        if viewModel.isBusy {
                            ProgressView()
                        } else {
                            Text("Zapisz i przejdź dalej")
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!viewModel.canSaveKey)
            }
            .listRowBackground(Color.clear)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}
