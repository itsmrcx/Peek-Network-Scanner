import Foundation
import XCTest
@testable import PeekCore

final class MakerHintsTests: XCTestCase {
    func testRaspberryPiNamesAndModelsAreRecognised() {
        XCTAssertEqual(MakerHints.vendor(from: ["raspberrypi"]), "Raspberry Pi")
        XCTAssertEqual(MakerHints.vendor(from: ["raspberrypi.local"]), "Raspberry Pi")
        XCTAssertEqual(MakerHints.vendor(from: ["Raspberry Pi 4 Model B"]), "Raspberry Pi")
        XCTAssertEqual(MakerHints.vendor(from: ["rpi4"]), "Raspberry Pi")
        XCTAssertEqual(MakerHints.vendor(from: ["Raspbian GNU/Linux 12"]), "Raspberry Pi")
        XCTAssertNil(MakerHints.vendor(from: ["raspberry-pi-free-router"]), "hyphenated words are not a Pi hostname")
    }

    func testEspressifNamesAndModelsAreRecognised() {
        XCTAssertEqual(MakerHints.vendor(from: ["esp32-1A2B3C"]), "Espressif")
        XCTAssertEqual(MakerHints.vendor(from: ["ESP_7C9EBD"]), "Espressif")
        XCTAssertEqual(MakerHints.vendor(from: ["esp8266"]), "Espressif")
        XCTAssertEqual(MakerHints.vendor(from: ["ESPHome"]), "Espressif")
        XCTAssertEqual(MakerHints.vendor(from: ["Espressif Inc."]), "Espressif")
        XCTAssertEqual(MakerHints.vendor(from: ["esp32s3"]), "Espressif")
        XCTAssertEqual(MakerHints.vendor(from: ["esp-house"]), "Espressif")
        XCTAssertNil(MakerHints.vendor(from: ["espresso-machine"]), "an espresso machine is not an ESP chip")
        XCTAssertNil(MakerHints.vendor(from: ["Epson printer"]))
    }

    func testFirstClearHintWinsAndEmptyHintsAreIgnored() {
        XCTAssertNil(MakerHints.vendor(from: [nil, "", "Generic"]))
        XCTAssertEqual(MakerHints.vendor(from: [nil, "Living Room", "esp32-relay"]), "Espressif")
        XCTAssertEqual(MakerHints.vendor(from: ["OctoPrint", "raspberrypi"]), "Raspberry Pi")
    }

    func testMakerLineUsesNameHintsWhenNoVendorWasSaved() {
        var pi = LocalDevice(identityKey: "ip:192.168.0.30", ip: "192.168.0.30")
        pi.hostname = "raspberrypi"
        pi.kind = .unknown
        XCTAssertEqual(pi.makerLine, "Raspberry Pi")
        XCTAssertEqual(pi.resolvedName, "raspberrypi", "the hostname itself is the title")
        XCTAssertNil(pi.hostLine, "no need to repeat the hostname when it is already the title")

        var esp = LocalDevice(identityKey: "ip:192.168.0.31", ip: "192.168.0.31")
        esp.bonjourName = "Living Room Relay"
        esp.hostname = "esp32-1A2B3C"
        esp.kind = .iot
        XCTAssertEqual(esp.makerLine, "Espressif")
        XCTAssertEqual(esp.resolvedName, "Living Room Relay")
        XCTAssertEqual(esp.hostLine, "esp32-1A2B3C", "the hostname is shown as an extra line")

        var piWithModel = LocalDevice(identityKey: "ip:192.168.0.32", ip: "192.168.0.32")
        piWithModel.hostname = "octopi"
        piWithModel.model = "Raspberry Pi 5"
        XCTAssertEqual(piWithModel.makerLine, "Raspberry Pi")
    }
}
