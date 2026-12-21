import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 238, ideal: 274, max: 340)
        } detail: {
            detailContent
        }
        .navigationSplitViewStyle(.balanced)
        .tint(Brand.accent)
        .sheet(isPresented: $model.isProviderManagerPresented) {
            ProviderManagerView()
                .environment(model)
        }
        .sheet(isPresented: $model.isNewProjectSheetPresented) {
            NewProjectSheet()
                .environment(model)
        }
        .sheet(isPresented: $model.isUsageDashboardPresented) {
            UsageDashboardView()
                .environment(model)
        }
        .alert(
            "AI Hub",
            isPresented: Binding(
                get: { model.alertMessage != nil },
                set: { if !$0 { model.alertMessage = nil } }
            )
        ) {
            Button("Понятно", role: .cancel) {}
        } message: {
            Text(model.alertMessage ?? "")
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        switch model.workspaceMode {
        case .chats:
            if let conversationID = model.selectedConversationID {
                ChatView(conversationID: conversationID)
                    .id(conversationID)
            } else {
                ZStack {
                    Color(nsColor: .textBackgroundColor)
                    ProgressView()
                }
                .ignoresSafeArea()
            }
        case .projects:
            if let projectID = model.selectedProjectID, model.project(id: projectID) != nil {
                ProjectView(projectID: projectID)
                    .id(projectID)
            } else {
                ProjectsEmptyView()
            }
        }
    }
}
