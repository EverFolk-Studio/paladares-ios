import CoreSpotlight
import SwiftUI

private enum AppTab: Hashable {
    case list
    case map
    case ranking
}

/// Root tab container switching between the restaurant list and interactive map.
struct ContentView: View {
    @State private var selectedTab: AppTab = .list
    @State private var spotlightRestaurantID: UUID?
    @State private var catalog = RestaurantCatalog()

    var body: some View {
        TabView(selection: $selectedTab) {
            RestaurantListView(spotlightRestaurantID: $spotlightRestaurantID)
                .tabItem {
                    Label("Restaurantes", systemImage: "fork.knife")
                }
                .tag(AppTab.list)

            RestaurantMapView()
                .tabItem {
                    Label("Mapa", systemImage: "map")
                }
                .tag(AppTab.map)

            RankingView()
                .tabItem {
                    Label("Clasificación", systemImage: "trophy")
                }
                .tag(AppTab.ranking)
        }
        .tint(.accentColor)
        .environment(catalog)
        .onContinueUserActivity(CSSearchableItemActionType) { userActivity in
            guard let identifier = userActivity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
                  let uuid = UUID(uuidString: identifier) else {
                return
            }
            selectedTab = .list
            spotlightRestaurantID = uuid
        }
        .onOpenURL { url in
            guard url.scheme == "paladares",
                  url.host == "restaurant",
                  let uuidString = url.pathComponents.dropFirst().first,
                  let uuid = UUID(uuidString: uuidString) else {
                return
            }
            selectedTab = .list
            spotlightRestaurantID = uuid
        }
    }
}

#Preview {
    ContentView()
        .environment(UserLocationProvider())
        .environment(AuthSessionStore())
        .environment(RankingService.shared)
        .modelContainer(for: [Restaurant.self, VisitLog.self], inMemory: true)
}
