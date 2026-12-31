// A tiny stand-in for Apple's XCTest, used only by Tools/run-tests.sh on machines that have
// Command Line Tools without Xcode (and therefore without XCTest.framework).
// It implements just enough of the API for PeekTests to compile and run unchanged.
import Foundation

public final class ShimReport {
    public static let shared = ShimReport()
    public private(set) var passed = 0
    public private(set) var failed = 0
    public private(set) var failures: [String] = []

    func pass() { passed += 1 }

    func fail(_ message: String, file: StaticString, line: UInt) {
        failed += 1
        let text = "\(URL(fileURLWithPath: "\(file)").lastPathComponent):\(line): \(message)"
        failures.append(text)
        print("  ✗ \(text)")
    }
}

open class XCTestCase: NSObject {
    public required override init() { super.init() }
    open func setUp() {}
    open func tearDown() {}
}

public struct XCTestCaseEntry {
    let name: String
    let run: () throws -> Void
}

public func testCase<T: XCTestCase>(_ tests: [(String, (T) -> () throws -> Void)]) -> XCTestCaseEntry {
    XCTestCaseEntry(name: String(describing: T.self)) {
        for (methodName, method) in tests {
            print("  … \(methodName)")
            fflush(stdout)
            let instance = T()
            instance.setUp()
            do {
                try method(instance)()
                ShimReport.shared.pass()
                print("  ✓ \(methodName)")
            } catch {
                ShimReport.shared.fail("threw error: \(error)", file: #file, line: #line)
            }
            instance.tearDown()
        }
    }
}

public func XCTAssert(_ expression: @autoclosure () throws -> Bool, _ message: @autoclosure () -> String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        if try !expression() { ShimReport.shared.fail(message().isEmpty ? "XCTAssert failed" : message(), file: file, line: line) }
    } catch {
        ShimReport.shared.fail("threw error: \(error)", file: file, line: line)
    }
}

public func XCTAssertTrue(_ expression: @autoclosure () throws -> Bool, _ message: @autoclosure () -> String = "", file: StaticString = #file, line: UInt = #line) {
    XCTAssert(try expression(), message(), file: file, line: line)
}

public func XCTAssertFalse(_ expression: @autoclosure () throws -> Bool, _ message: @autoclosure () -> String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        if try expression() { ShimReport.shared.fail(message().isEmpty ? "XCTAssertFalse failed" : message(), file: file, line: line) }
    } catch {
        ShimReport.shared.fail("threw error: \(error)", file: file, line: line)
    }
}

public func XCTAssertEqual<T: Equatable>(_ expression1: @autoclosure () throws -> T, _ expression2: @autoclosure () throws -> T, _ message: @autoclosure () -> String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        let a = try expression1()
        let b = try expression2()
        if a != b {
            let detail = message().isEmpty ? "XCTAssertEqual failed: \"\(a)\" is not equal to \"\(b)\"" : "\(message()): \"\(a)\" != \"\(b)\""
            ShimReport.shared.fail(detail, file: file, line: line)
        }
    } catch {
        ShimReport.shared.fail("threw error: \(error)", file: file, line: line)
    }
}

public func XCTAssertEqual<T: Equatable>(_ expression1: @autoclosure () throws -> T?, _ expression2: @autoclosure () throws -> T?, _ message: @autoclosure () -> String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        let a = try expression1()
        let b = try expression2()
        if a != b {
            let detail = message().isEmpty ? "XCTAssertEqual failed: \"\(String(describing: a))\" is not equal to \"\(String(describing: b))\"" : message()
            ShimReport.shared.fail(detail, file: file, line: line)
        }
    } catch {
        ShimReport.shared.fail("threw error: \(error)", file: file, line: line)
    }
}

public func XCTAssertNotEqual<T: Equatable>(_ expression1: @autoclosure () throws -> T, _ expression2: @autoclosure () throws -> T, _ message: @autoclosure () -> String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        if try expression1() == expression2() { ShimReport.shared.fail(message().isEmpty ? "XCTAssertNotEqual failed" : message(), file: file, line: line) }
    } catch {
        ShimReport.shared.fail("threw error: \(error)", file: file, line: line)
    }
}

public func XCTAssertEqual(_ expression1: @autoclosure () throws -> Double, _ expression2: @autoclosure () throws -> Double, accuracy: Double, _ message: @autoclosure () -> String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        let a = try expression1()
        let b = try expression2()
        if abs(a - b) > accuracy || a.isNaN || b.isNaN {
            ShimReport.shared.fail(message().isEmpty ? "XCTAssertEqual failed: \(a) != \(b) (±\(accuracy))" : message(), file: file, line: line)
        }
    } catch {
        ShimReport.shared.fail("threw error: \(error)", file: file, line: line)
    }
}

public func XCTAssertEqual(_ expression1: @autoclosure () throws -> Int, _ expression2: @autoclosure () throws -> Int, accuracy: Int, _ message: @autoclosure () -> String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        if abs(try expression1() - expression2()) > accuracy { ShimReport.shared.fail(message().isEmpty ? "XCTAssertEqual failed with accuracy \(accuracy)" : message(), file: file, line: line) }
    } catch {
        ShimReport.shared.fail("threw error: \(error)", file: file, line: line)
    }
}

public func XCTAssertNil(_ expression: @autoclosure () throws -> Any?, _ message: @autoclosure () -> String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        if let value = try expression() { ShimReport.shared.fail(message().isEmpty ? "XCTAssertNil failed: got \(value)" : "\(message()): got \(value)", file: file, line: line) }
    } catch {
        ShimReport.shared.fail("threw error: \(error)", file: file, line: line)
    }
}

public func XCTAssertNotNil(_ expression: @autoclosure () throws -> Any?, _ message: @autoclosure () -> String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        if try expression() == nil { ShimReport.shared.fail(message().isEmpty ? "XCTAssertNotNil failed: got nil" : message(), file: file, line: line) }
    } catch {
        ShimReport.shared.fail("threw error: \(error)", file: file, line: line)
    }
}

public func XCTAssertGreaterThan<T: Comparable>(_ expression1: @autoclosure () throws -> T, _ expression2: @autoclosure () throws -> T, _ message: @autoclosure () -> String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        let a = try expression1(), b = try expression2()
        if !(a > b) { ShimReport.shared.fail(message().isEmpty ? "XCTAssertGreaterThan failed: \(a) <= \(b)" : message(), file: file, line: line) }
    } catch {
        ShimReport.shared.fail("threw error: \(error)", file: file, line: line)
    }
}

public func XCTAssertGreaterThanOrEqual<T: Comparable>(_ expression1: @autoclosure () throws -> T, _ expression2: @autoclosure () throws -> T, _ message: @autoclosure () -> String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        let a = try expression1(), b = try expression2()
        if !(a >= b) { ShimReport.shared.fail(message().isEmpty ? "XCTAssertGreaterThanOrEqual failed: \(a) < \(b)" : message(), file: file, line: line) }
    } catch {
        ShimReport.shared.fail("threw error: \(error)", file: file, line: line)
    }
}

public func XCTAssertLessThan<T: Comparable>(_ expression1: @autoclosure () throws -> T, _ expression2: @autoclosure () throws -> T, _ message: @autoclosure () -> String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        let a = try expression1(), b = try expression2()
        if !(a < b) { ShimReport.shared.fail(message().isEmpty ? "XCTAssertLessThan failed: \(a) >= \(b)" : message(), file: file, line: line) }
    } catch {
        ShimReport.shared.fail("threw error: \(error)", file: file, line: line)
    }
}

public func XCTAssertLessThanOrEqual<T: Comparable>(_ expression1: @autoclosure () throws -> T, _ expression2: @autoclosure () throws -> T, _ message: @autoclosure () -> String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        let a = try expression1(), b = try expression2()
        if !(a <= b) { ShimReport.shared.fail(message().isEmpty ? "XCTAssertLessThanOrEqual failed: \(a) > \(b)" : message(), file: file, line: line) }
    } catch {
        ShimReport.shared.fail("threw error: \(error)", file: file, line: line)
    }
}

public func XCTFail(_ message: String = "", file: StaticString = #file, line: UInt = #line) {
    ShimReport.shared.fail(message.isEmpty ? "XCTFail" : message, file: file, line: line)
}

public func XCTUnwrap<T>(_ expression: @autoclosure () throws -> T?, _ message: @autoclosure () -> String = "", file: StaticString = #file, line: UInt = #line) throws -> T {
    if let value = try expression() { return value }
    ShimReport.shared.fail(message().isEmpty ? "XCTUnwrap failed: got nil" : message(), file: file, line: line)
    throw NSError(domain: "XCTestShim", code: 1, userInfo: [NSLocalizedDescriptionKey: message()])
}

/// Runs the given suites and exits non-zero when anything failed.
public func XCTMain(_ entries: [XCTestCaseEntry]) -> Never {
    for entry in entries {
        print(entry.name)
        do { try entry.run() } catch { ShimReport.shared.fail("suite threw: \(error)", file: #file, line: #line) }
    }
    let report = ShimReport.shared
    print("")
    print("Checks passed: \(report.passed), failed assertions: \(report.failed)")
    if report.failed > 0 {
        print("FAILED")
        exit(1)
    }
    print("ALL TESTS PASSED")
    exit(0)
}
