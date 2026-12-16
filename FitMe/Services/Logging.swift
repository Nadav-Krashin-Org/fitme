import Foundation
import os

extension Logger {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "FitMe"

    static let settings = Logger(subsystem: subsystem, category: "settings")
    static let demoData = Logger(subsystem: subsystem, category: "demo-data")
    static let capture = Logger(subsystem: subsystem, category: "capture")
    static let imagePipeline = Logger(subsystem: subsystem, category: "image-pipeline")
    static let today = Logger(subsystem: subsystem, category: "today")
    static let trips = Logger(subsystem: subsystem, category: "trips")
    static let chat = Logger(subsystem: subsystem, category: "chat")
    static let storeCheck = Logger(subsystem: subsystem, category: "store-check")
    static let claude = Logger(subsystem: subsystem, category: "claude")
    static let studio = Logger(subsystem: subsystem, category: "studio")
    static let tryOn = Logger(subsystem: subsystem, category: "try-on")
}
