import SwiftUI
import SwiftData
import PhotosUI

@MainActor
struct CourseListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Course.createdAt, order: .reverse) private var courses: [Course]

    @State private var presenter = ImportViewModel()
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showDeleteOriginalsPrompt = false

    var body: some View {
        NavigationStack {
            courseList
                .navigationTitle("舞蹈课")
                .toolbar { addButtonItem }
                .overlay { importOverlay }
                .onChange(of: pickerItems) { _, items in
                    handlePicked(items)
                }
                .confirmationDialog("已导入完成，是否删除相册里的原片？",
                                    isPresented: $showDeleteOriginalsPrompt,
                                    titleVisibility: .visible) {
                    deleteOriginalButtons
                } message: {
                    Text("压缩版已保存在 App 内，删除后不影响查看。")
                }
                .alert("出错了", isPresented: errorBinding) {
                    Button("好", role: .cancel) { presenter.errorMessage = nil }
                } message: {
                    Text(presenter.errorMessage ?? "")
                }
        }
    }

    // MARK: - Subviews

    private var courseList: some View {
        List {
            Section {
                storageSummary
            }

            Section("我的课程") {
                courseRows
            }
        }
    }

    @ViewBuilder
    private var courseRows: some View {
        if courses.isEmpty {
            Text("点右上角 ＋，从相册选一段上课视频")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }

        ForEach(courses) { course in
            NavigationLink {
                CourseDetailView(course: course)
            } label: {
                CourseRowView(course: course)
            }
        }
        .onDelete(perform: deleteCourses)
    }

    @ToolbarContentBuilder
    private var addButtonItem: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            PhotosPicker(selection: $pickerItems,
                         maxSelectionCount: 10,
                         matching: .videos) {
                Image(systemName: "plus")
            }
        }
    }

    @ViewBuilder
    private var importOverlay: some View {
        if presenter.isImporting {
            importingOverlay
        }
    }

    @ViewBuilder
    private var deleteOriginalButtons: some View {
        Button("删除原片，释放空间", role: .destructive) {
            Task { await presenter.deleteOriginals() }
        }
        Button("稍后再说", role: .cancel) {}
    }

    private var storageSummary: some View {
        let totalBytes = courses.reduce(Int64(0)) { $0 + $1.fileSize }
        return VStack(alignment: .leading, spacing: 4) {
            Text(ClipFileStore.formatted(totalBytes))
                .font(.title2.weight(.semibold))
            Text("\(courses.count) 节课 · 压缩版已存本地")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private var importingOverlay: some View {
        ZStack {
            Color.black.opacity(0.25).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView(value: presenter.overallProgress)
                    .frame(width: 200)
                Text(presenter.statusText)
                    .font(.caption)
            }
            .padding(24)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { presenter.errorMessage != nil },
            set: { newValue in if !newValue { presenter.errorMessage = nil } }
        )
    }

    // MARK: - Actions

    private func handlePicked(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        let picked = items
        pickerItems = []
        Task {
            await presenter.importItems(picked, context: context)
            showDeleteOriginalsPrompt = !presenter.importedAssetIDs.isEmpty
        }
    }

    private func deleteCourses(_ offsets: IndexSet) {
        for index in offsets {
            let course = courses[index]
            ClipFileStore.delete(course.videoFileName)
            if let name = course.referenceVideoFileName {
                ClipFileStore.delete(name)
            }
            for name in [course.poseFileName, course.referencePoseFileName, course.analysisFileName] {
                if let name { PoseStore.delete(fileName: name) }
            }
            context.delete(course)
        }
        try? context.save()
    }
}

#Preview {
    CourseListView()
        .modelContainer(for: Course.self, inMemory: true)
}
