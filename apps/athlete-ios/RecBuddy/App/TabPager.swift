import SwiftUI

/// The tabs side by side, swiped like pages. Every page stays loaded, so
/// switching never refetches and chat keeps its live connection.
struct TabPager<Page: View>: View {
    let tabs: [AppTab]
    @Binding var tab: AppTab
    /// False on a pushed screen, where a swipe from the edge goes back instead.
    let canSwipe: Bool
    @ViewBuilder let page: (AppTab) -> Page
    /// Set once the pages are laid out: a scroll view ignores a starting
    /// position it's given before that.
    @State private var position: AppTab?

    var body: some View {
        // The keyboard shrinks `space`, and pages take their height from it.
        // The scroll view itself ignores the keyboard: otherwise a page's
        // NavigationStack stretches back under it and hides the message box.
        GeometryReader { space in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(tabs, id: \.self) { t in
                        page(t)
                            .frame(width: space.size.width, height: space.size.height)
                            .accessibilityHidden(t != tab)
                    }
                }
                .scrollTargetLayout()
                .frame(maxHeight: .infinity, alignment: .top)
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $position)
            .scrollIndicators(.hidden)
            .scrollDisabled(!canSwipe)
            .ignoresSafeArea(.keyboard)
        }
        .onAppear { position = tab }
        .onChange(of: position) { _, p in if let p, p != tab { tab = p } }
        .onChange(of: tab) { _, t in if t != position { position = t } }
    }
}
