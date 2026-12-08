import SwiftUI
import AVFoundation
import UIKit

struct CourseRowView: View {
    let course: Course

    var body: some View {
        HStack(spacing: 12) {
            CourseThumbnailView(fileName: course.videoFileName)
                .frame(width: 72, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 4) {
                Text(course.title)
                    .font(.headline)
                Text(course.createdAt, format: .dateTime.month().day().hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("\(course.durationText) · \(course.sizeText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }
}

struct CourseThumbnailView: View {
    let fileName: String
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color(uiColor: .secondarySystemBackground)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "figure.dance")
                    .foregroundStyle(.secondary)
            }
        }
        .task(id: fileName) {
            await load()
        }
    }

    private func load() async {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: ClipFileStore.url(for: fileName)))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 240, height: 320)
        if let cgImage = try? await generator.image(at: .zero).image {
            image = UIImage(cgImage: cgImage)
        }
    }
}
