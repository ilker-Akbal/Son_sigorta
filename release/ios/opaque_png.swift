import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
guard arguments.count == 3,
      let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: arguments[1]) as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
      let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
      let pixels = CGContext(
        data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: 0, space: colorSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
      ) else {
    fatalError("Use opaque_png input.png output.png with a readable PNG")
}

pixels.setFillColor(CGColor(red: 20.0 / 255, green: 39.0 / 255, blue: 33.0 / 255, alpha: 1))
pixels.fill(CGRect(x: 0, y: 0, width: image.width, height: image.height))
pixels.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
guard let opaque = pixels.makeImage(),
      let output = CGImageDestinationCreateWithURL(URL(fileURLWithPath: arguments[2]) as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    fatalError("Could not create the opaque PNG")
}
CGImageDestinationAddImage(output, opaque, nil)
guard CGImageDestinationFinalize(output) else { fatalError("Could not save the opaque PNG") }
