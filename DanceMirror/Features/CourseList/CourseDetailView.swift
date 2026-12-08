import SwiftUI
import AVKit
import SwiftData
import PhotosUI

@MainActor
struct CourseDetailView: View {
    let course: Course
    @Environment(\.modelContext) private var context

    @State private var playback = DualPlaybackController()
    @State private var track: PoseTrack?
    @State private var refTrack: PoseTrack?
    @State private var analysis: AnalysisResult?
    @State private var showSkeleton = true
    @State private var compareMode = false
    @State private var sectionCount = 3

    @State private var isWorking = false
    @State private var phaseText = ""
    @State private var progress: Double = 0
    @State private var errorMessage: String?
    @State private var referencePickerItem: PhotosPickerItem?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                playerArea
                controls
                info
                referenceSection
                scoreSection
            }
            .padding()
        }
        .navigationTitle(course.title)
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if isWorking { workingOverlay }
        }
        .task { await loadSavedData() }
        .onAppear {
            playback.load(myURL: course.videoURL, refURL: course.referenceVideoURL)
        }
        .onDisappear {
            playback.pause()
        }
        .onChange(of: referencePickerItem) { _, item in
            guard let item else { return }
            referencePickerItem = nil
            Task { await importReference(item) }
        }
        .alert("出错了", isPresented: errorBinding) {
            Button("好", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - 播放

    @ViewBuilder
    private var playerArea: some View {
        if compareMode, course.referenceVideoFileName != nil {
            DualPlayerView(playback: playback, myTrack: track, refTrack: refTrack)
        } else if let track, showSkeleton {
            PoseOverlayPlayer(player: playback.myPlayer, track: track)
                .frame(height: 320)
        } else {
            VideoPlayer(player: playback.myPlayer)
                .frame(height: 320)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            Button {
                playback.toggle()
            } label: {
                Label("播放 / 暂停", systemImage: "playpause.fill")
                    .font(.footnote)
            }
            .buttonStyle(.bordered)

            if track != nil {
                Button {
                    showSkeleton.toggle()
                } label: {
                    Label(showSkeleton ? "隐藏骨架" : "显示骨架",
                          systemImage: showSkeleton ? "eye.slash" : "eye")
                        .font(.footnote)
                }
                .buttonStyle(.bordered)
            }

            if course.referenceVideoFileName != nil {
                Button {
                    playback.pause()
                    compareMode.toggle()
                } label: {
                    Label(compareMode ? "单画面" : "对比",
                          systemImage: compareMode ? "rectangle" : "rectangle.split.1x2")
                        .font(.footnote)
                }
                .buttonStyle(.bordered)
            }

            Spacer()
        }
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(course.title)
                .font(.title3.weight(.semibold))
            Text("\(course.durationText) · \(course.sizeText)")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - 老师示范

    private var referenceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("老师示范")
                .font(.subheadline.weight(.semibold))

            HStack(spacing: 10) {
                PhotosPicker(selection: $referencePickerItem, matching: .videos) {
                    Label(course.referenceVideoFileName == nil ? "选择示范视频" : "更换示范视频",
                          systemImage: "person.crop.rectangle")
                        .font(.footnote)
                }
                .buttonStyle(.bordered)

                if course.referenceVideoFileName != nil {
                    Text("已添加")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text("建议用同一位老师、同一支舞的完整示范；长度不用和你的视频一致，会自动对齐。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - 评分

    @ViewBuilder
    private var scoreSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("舞段评分")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(sectionCount) 段")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Stepper("", value: $sectionCount, in: 1...10)
                    .labelsHidden()
            }

            if let analysis, !analysis.sections.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(Int(analysis.overallScore.rounded()))")
                        .font(.system(size: 40, weight: .semibold, design: .rounded))
                    Text("分")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                ScoreTimelineView(analysis: analysis) { seconds in
                    playback.seek(to: seconds)
                }

                Button {
                    Task { await generateAnalysis() }
                } label: {
                    Label("重新评分", systemImage: "arrow.clockwise")
                        .font(.footnote)
                }
                .buttonStyle(.bordered)
            } else {
                Text("选好老师示范后，点下面按钮开始对齐、划分舞段并逐段打分。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button {
                    Task { await generateAnalysis() }
                } label: {
                    Label("生成评分", systemImage: "chart.bar.xaxis")
                        .font(.footnote.weight(.medium))
                }
                .buttonStyle(.borderedProminent)
                .disabled(course.referenceVideoFileName == nil)
            }
        }
    }

    private var workingOverlay: some View {
        ZStack {
            Color.black.opacity(0.25).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView(value: progress)
                    .frame(width: 200)
                Text("\(phaseText) \(Int(progress * 100))%")
                    .font(.caption)
            }
            .padding(24)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { newValue in if !newValue { errorMessage = nil } }
        )
    }

    // MARK: - 数据

    @MainActor
    private func loadSavedData() async {
        if track == nil, let name = course.poseFileName {
            track = await Task.detached(priority: .userInitiated) { () -> PoseTrack? in
                try? PoseStore.loadPose(fileName: name)
            }.value
        }
        if refTrack == nil, let name = course.referencePoseFileName {
            refTrack = await Task.detached(priority: .userInitiated) { () -> PoseTrack? in
                try? PoseStore.loadPose(fileName: name)
            }.value
        }
        if analysis == nil, let name = course.analysisFileName {
            analysis = await Task.detached(priority: .userInitiated) { () -> AnalysisResult? in
                try? PoseStore.loadAnalysis(fileName: name)
            }.value
        }
        playback.alignment = analysis.flatMap { TimeAlignment(sections: $0.sections) }
    }

    // MARK: - 动作

    @MainActor
    private func importReference(_ item: PhotosPickerItem) async {
        guard !isWorking else { return }
        guard await PhotoLibraryAccess.ensureAuthorized() else {
            errorMessage = "需要相册权限才能导入示范视频"
            return
        }
        guard let identifier = item.itemIdentifier else {
            errorMessage = "无法读取该视频，可能来自共享相册"
            return
        }

        isWorking = true
        phaseText = "正在导入示范视频"
        progress = 0
        defer { isWorking = false }

        do {
            let imported = try await CourseImporter.shared.importVideo(identifier: identifier) { value in
                self.progress = value
            }
            course.referenceVideoFileName = imported.fileName
            course.referencePoseFileName = nil
            course.analysisFileName = nil
            try? context.save()

            playback.pause()
            playback.load(myURL: course.videoURL, refURL: course.referenceVideoURL)
            playback.alignment = nil
            analysis = nil
            refTrack = nil
            compareMode = false
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func generateAnalysis() async {
        guard !isWorking else { return }
        guard let referenceName = course.referenceVideoFileName else {
            errorMessage = "先添加老师示范视频"
            return
        }

        isWorking = true
        playback.pause()
        defer { isWorking = false }

        do {
            let myPoseName = course.videoFileName + ".pose"
            let myTrack = try await ensurePose(videoURL: course.videoURL,
                                               existingFileName: course.poseFileName,
                                               saveAs: myPoseName,
                                               phase: "识别你的动作")
            track = myTrack
            course.poseFileName = myPoseName

            let refPoseName = referenceName + ".pose"
            let refTrack = try await ensurePose(videoURL: ClipFileStore.url(for: referenceName),
                                                existingFileName: course.referencePoseFileName,
                                                saveAs: refPoseName,
                                                phase: "识别老师示范")
            self.refTrack = refTrack
            course.referencePoseFileName = refPoseName
            try? context.save()

            phaseText = "正在对齐并评分"
            progress = 0.95

            let count = sectionCount
            let result = await Task.detached(priority: .userInitiated) {
                ScoreEngine.analyze(my: myTrack, reference: refTrack, sectionCount: count)
            }.value

            let analysisName = course.videoFileName + ".analysis"
            try PoseStore.save(result, fileName: analysisName)
            course.analysisFileName = analysisName
            try? context.save()

            analysis = result
            playback.alignment = TimeAlignment(sections: result.sections)
            progress = 1
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func ensurePose(videoURL: URL,
                            existingFileName: String?,
                            saveAs fileName: String,
                            phase: String) async throws -> PoseTrack {
        if let existingFileName,
           let cached = try? PoseStore.loadPose(fileName: existingFileName) {
            return cached
        }

        phaseText = phase
        progress = 0
        let box = ProgressBox()

        let poller = Task { @MainActor in
            while !Task.isCancelled {
                progress = box.current
                try? await Task.sleep(nanoseconds: 150_000_000)
            }
        }

        let result = try await Task.detached(priority: .userInitiated) {
            try PoseExtractor.extract(url: videoURL, targetFPS: 10) { box.set($0) }
        }.value

        poller.cancel()
        try PoseStore.save(result, fileName: fileName)
        return result
    }
}
