//
//  ImageMini_ProTests.swift
//  ImageMini ProTests
//
//  Created by zhihao li on 9/28/24.
//

import Testing
@testable import ImageMini_Pro
import AppKit
import ImageIO
import UniformTypeIdentifiers

struct ImageMini_ProTests {

    @Test func previewThumbnailRendererDownsamplesLargeImages() throws {
        let imageURL = try makeTestImage(width: 2400, height: 1600)
        defer { try? FileManager.default.removeItem(at: imageURL) }

        let thumbnail = PreviewThumbnailRenderer.makeThumbnail(for: imageURL, maxPixelSize: 320)

        #expect(thumbnail != nil)

        guard let thumbnail else {
            return
        }

        #expect(thumbnail.image.width <= 320)
        #expect(thumbnail.image.height <= 320)

        let aspectRatio = Double(thumbnail.image.width) / Double(thumbnail.image.height)
        #expect(abs(aspectRatio - 1.5) < 0.05)
    }

    @Test func previewThumbnailRendererReturnsNilForUnsupportedFiles() throws {
        let invalidURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("txt")

        try "not an image".write(to: invalidURL, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: invalidURL) }

        let thumbnail = PreviewThumbnailRenderer.makeThumbnail(for: invalidURL, maxPixelSize: 320)

        #expect(thumbnail == nil)
    }
}

private enum ThumbnailTestError: Error {
    case failedToCreateContext
    case failedToCreateImage
    case failedToCreateDestination
    case failedToFinalizeImage
}

private func makeTestImage(width: Int, height: Int) throws -> URL {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

    guard let context = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else {
        throw ThumbnailTestError.failedToCreateContext
    }

    context.setFillColor(NSColor.systemBlue.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    context.setFillColor(NSColor.systemPink.cgColor)
    context.fill(CGRect(x: width / 6, y: height / 6, width: width / 2, height: height / 2))

    guard let image = context.makeImage() else {
        throw ThumbnailTestError.failedToCreateImage
    }

    let destinationURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension("png")

    guard let destination = CGImageDestinationCreateWithURL(
        destinationURL as CFURL,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else {
        throw ThumbnailTestError.failedToCreateDestination
    }

    CGImageDestinationAddImage(destination, image, nil)

    guard CGImageDestinationFinalize(destination) else {
        throw ThumbnailTestError.failedToFinalizeImage
    }

    return destinationURL
}
