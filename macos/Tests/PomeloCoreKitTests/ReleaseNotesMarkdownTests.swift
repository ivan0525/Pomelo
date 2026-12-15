import Foundation
import Testing
@testable import PomeloCoreKit

@Suite("ReleaseNotesMarkdownParser")
struct ReleaseNotesMarkdownParserTests {
    @Test("Parses Keep a Changelog GitHub release notes and trims outer dividers")
    func parsesChangelogReleaseNotes() {
        let input = """
        ## [1.1.3] - 2026-12-15\r
        \r
        ### Added\r
        - **macOS OTA**: Added `MacUpdateInstaller` support.\r
          Continues on the next indented line.\r
          - Nested bullet item\r
        \r
        ### Fixed\r
        1. Fixed hover state.\r
        2. Updated [docs](https://pomelo.pomelodo.com).\r
        \r
        ---\r
        """

        let blocks = ReleaseNotesMarkdownParser.parse(input)
        #expect(blocks == [
            .heading(level: 2, text: "[1.1.3] - 2026-12-15"),
            .heading(level: 3, text: "Added"),
            .bulletItem(indent: 0, text: "**macOS OTA**: Added `MacUpdateInstaller` support. Continues on the next indented line."),
            .bulletItem(indent: 1, text: "Nested bullet item"),
            .heading(level: 3, text: "Fixed"),
            .orderedItem(indent: 0, number: 1, text: "Fixed hover state."),
            .orderedItem(indent: 0, number: 2, text: "Updated [docs](https://pomelo.pomelodo.com)."),
        ])
    }

    @Test("Parses paragraphs, blockquotes, fenced code blocks, and interior dividers")
    func parsesRichBlocks() {
        let input = """
        ---
        # Overview

        First line
        Second line

        > Note one
        > Note two

        ---

        ```sh
        echo "hello"
        ```
        """

        let blocks = ReleaseNotesMarkdownParser.parse(input)
        #expect(blocks == [
            .heading(level: 1, text: "Overview"),
            .paragraph(text: "First line\nSecond line"),
            .blockquote(text: "Note one\nNote two"),
            .thematicBreak,
            .codeBlock(language: "sh", code: "echo \"hello\""),
        ])
    }

    @Test("Handles unclosed fences and non-heading hashes safely")
    func handlesEdgeCases() {
        let input = """
        ###NoSpace
        ## C##
        ## Title ##
        ```
        line1
        """

        let blocks = ReleaseNotesMarkdownParser.parse(input)
        #expect(blocks == [
            .paragraph(text: "###NoSpace"),
            .heading(level: 2, text: "C##"),
            .heading(level: 2, text: "Title"),
            .codeBlock(language: nil, code: "line1"),
        ])
    }
}
