import SwiftUI
import SwiftData

@main
struct DanceMirrorApp: App {
    var body: some Scene {
        WindowGroup {
            CourseListView()
        }
        .modelContainer(for: Course.self)
    }
}
