import SwiftUI

@main
struct TodoApp: App {
    @State private var model = TodoListModel(
        client: APIClient(baseURL: APIConfig.baseURL(environment: ProcessInfo.processInfo.environment))
    )

    var body: some Scene {
        WindowGroup {
            TodoListView(model: model)
                .task { await model.loadOnLaunch() }
        }
    }
}
