import SwiftUI

struct LoginView: View {
    @Environment(AppState.self) private var state
    @State private var server = UserDefaults.standard.string(forKey: "server") ?? ""
    @State private var username = ""
    @State private var password = ""
    @State private var loading = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Serveur (http://192.168.1.10:8096)", text: $server)
                        .keyboardType(.URL)
                    TextField("Utilisateur", text: $username)
                        .textContentType(.username)
                    SecureField("Mot de passe", text: $password)
                        .textContentType(.password)
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

                Section {
                    Button {
                        loading = true
                        Task {
                            await state.login(server: server, username: username, password: password)
                            loading = false
                        }
                    } label: {
                        if loading { ProgressView().frame(maxWidth: .infinity) }
                        else { Text("Connexion").frame(maxWidth: .infinity) }
                    }
                    .disabled(server.isEmpty || username.isEmpty || loading)
                } footer: {
                    if let error = state.error { Text(error).foregroundStyle(.red) }
                }
            }
            .navigationTitle("JellyRemote")
        }
    }
}
