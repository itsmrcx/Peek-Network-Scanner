#!/usr/bin/env python3
"""Builds a LinuxMain-style entry point for the XCTest shim from the test sources.

Usage: generate-test-runner.py <tests-directory>
"""
import pathlib
import re
import sys

CLASS_RE = re.compile(r"^\s*(?:final\s+)?class\s+(\w+)\s*:\s*XCTestCase\b", re.M)
METHOD_RE = re.compile(r"^\s*func\s+(test\w+)\s*\(\s*\)", re.M)


def main() -> int:
    directory = pathlib.Path(sys.argv[1])
    suites = []
    for path in sorted(directory.glob("*.swift")):
        text = path.read_text(encoding="utf-8")
        matches = list(CLASS_RE.finditer(text))
        for index, match in enumerate(matches):
            end = matches[index + 1].start() if index + 1 < len(matches) else len(text)
            body = text[match.end():end]
            methods = METHOD_RE.findall(body)
            if methods:
                suites.append((match.group(1), methods))
    if not suites:
        print("// No test classes found", file=sys.stderr)
        return 1
    print("import XCTest")
    print("@testable import PeekCore")
    print("")
    print("XCTMain([")
    for name, methods in suites:
        entries = ", ".join(f'("{m}", {name}.{m})' for m in methods)
        print(f"    testCase([{entries}]),")
    print("])")
    print(f"// Generated: {len(suites)} suites, {sum(len(m) for _, m in suites)} tests", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
