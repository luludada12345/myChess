import SwiftUI

struct ContentView: View {
    @State private var progress = ProgressStore()

    var body: some View {
        HomeView()
            .environment(progress)
            .preferredColorScheme(.light)
    }
}

#Preview {
    ContentView()
}
