import JavaScriptCore
import XCTest
@testable import HelpyCore

final class ObsidianAppTests: XCTestCase {
    static let task = "---\nname: Shim\nstatus: todo\ncontexts:\n  - \"[[Dev]]\"\n---\nBody\n"

    /// One boot of the shim over a vault, as one tap does it.
    struct Boot {
        let context: JSContext
        let obsidian: ObsidianApp

        init(root: URL, cacheFolder: URL) throws {
            let context: JSContext = JSContext()
            // As TaskBridge does before Helpy's code reads a note: the shim parses with the bundle's yaml.
            context.evaluateScript(Fixtures.bridge)
            try HelpyRuntime.rethrowException(in: context)
            obsidian = try ObsidianApp(files: VaultFiles(root: root), cache: FrontmatterCache(folder: cacheFolder), in: context)
            self.context = context
        }

        /// Runs `async (app, require) => …` against the shim and returns what it resolves to.
        func run(_ function: String) throws -> JSValue {
            let app: JSValue = obsidian.shim.forProperty("app")
            let require: JSValue = obsidian.shim.forProperty("require")
            let promise = context.evaluateScript("(\(function))")?.call(withArguments: [app, require])
            return try HelpyRuntime.settle(promise, in: context)
        }
    }

    var root: URL!
    var cacheFolder: URL!

    override func setUpWithError() throws {
        root = try Fixtures.vault([
            "Tâches/a.md": Self.task,
            "Projets/HelpyiOS.md": "---\ntype: project\n---\n",
            "Archive/HelpyiOS.md": "---\ntype: project\n---\n",
            "Bad.md": "---\ntype: a\ntype: b\n---\n",
        ]).1
        cacheFolder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: cacheFolder, withIntermediateDirectories: true)
    }

    func boot() throws -> Boot {
        try Boot(root: root, cacheFolder: cacheFolder)
    }

    func onDisk(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func testFileCacheHandsHelpyTheParsedFrontmatter() throws {
        let frontmatter = try boot().run(#"""
        async (app) => JSON.stringify(app.metadataCache.getFileCache(app.vault.getAbstractFileByPath("Tâches/a.md")).frontmatter)
        """#)
        XCTAssertEqual(frontmatter.toString(), #"{"name":"Shim","status":"todo","contexts":["[[Dev]]"]}"#)
    }

    func testANoteWhoseYAMLDoesNotParseReadsAsNoFrontmatterButRefusesAWrite() throws {
        let shim = try boot()
        let cache = try shim.run(#"async (app) => JSON.stringify(app.metadataCache.getFileCache(app.vault.getAbstractFileByPath("Bad.md")))"#)
        XCTAssertEqual(cache.toString(), "{}")
        XCTAssertThrowsError(try shim.run(#"""
        async (app) => app.fileManager.processFrontMatter(app.vault.getAbstractFileByPath("Bad.md"), (fm) => { fm.type = "c"; })
        """#)) {
            let unreadable = HelpyError.frontmatterUnreadable(path: "Bad.md", detail: "stand-in js-yaml cannot read: type: b")
            XCTAssertEqual($0 as? HelpyError, .helpyCodeFailed(unreadable.message))
        }
    }

    func testProcessFrontMatterRewritesOnlyTheKeysHelpyChanged() throws {
        let frontmatter = try boot().run(#"""
        async (app) => {
          const file = app.vault.getAbstractFileByPath("Tâches/a.md");
          await app.fileManager.processFrontMatter(file, (fm) => {
            fm.status = "done";
            fm.completedDate = "2026-12-03";
          });
          return JSON.stringify(app.metadataCache.getFileCache(file).frontmatter);
        }
        """#)
        let expected = Self.task.replacingOccurrences(of: "status: todo", with: "status: done")
            .replacingOccurrences(of: "\n---\nBody", with: "\ncompletedDate: 2026-12-03\n---\nBody")
        XCTAssertEqual(try onDisk("Tâches/a.md"), expected)
        XCTAssertEqual(frontmatter.toString(), #"{"name":"Shim","status":"done","contexts":["[[Dev]]"],"completedDate":"2026-12-03"}"#)
    }

    /// A recurring task's done adds today to `complete_instances` this way.
    func testAddingToAListOfOneLineValuesRewritesThatList() throws {
        _ = try boot().run(#"""
        async (app) => app.fileManager.processFrontMatter(app.vault.getAbstractFileByPath("Tâches/a.md"), (fm) => {
          fm.status = "done";
          fm.contexts.push("[[Ops]]");
        })
        """#)
        let expected = Self.task.replacingOccurrences(of: "status: todo", with: "status: done")
            .replacingOccurrences(of: "  - \"[[Dev]]\"\n", with: "  - \"[[Dev]]\"\n  - \"[[Ops]]\"\n")
        XCTAssertEqual(try onDisk("Tâches/a.md"), expected)
    }

    func testWritingAMapFailsLoudAndLeavesTheNote() throws {
        XCTAssertThrowsError(try boot().run(#"""
        async (app) => app.fileManager.processFrontMatter(app.vault.getAbstractFileByPath("Tâches/a.md"), (fm) => {
          fm.status = "done";
          fm.calendar = { date: "2026-12-13" };
        })
        """#)) {
            let refusal = HelpyError.frontmatterShapeUnknown(path: "Tâches/a.md", key: "calendar")
            XCTAssertEqual($0 as? HelpyError, .helpyCodeFailed(refusal.message))
        }
        XCTAssertEqual(try onDisk("Tâches/a.md"), Self.task)
    }

    func testALinkResolvesByNameOrPathTailWithoutCase() throws {
        let paths = try boot().run(#"""
        async (app) => JSON.stringify(["projets/helpyios", "a.md", "Nowhere"].map((link) => app.metadataCache.getFirstLinkpathDest(link, "")?.path ?? null))
        """#)
        XCTAssertEqual(paths.toString(), #"["Projets/HelpyiOS.md","Tâches/a.md",null]"#)
    }

    func testALinkToSeveralNotesFailsLoudNamingThem() throws {
        XCTAssertThrowsError(try boot().run(#"async (app) => app.metadataCache.getFirstLinkpathDest("HelpyiOS", "")"#)) {
            let ambiguous = HelpyError.linkAmbiguous(name: "HelpyiOS", paths: ["Archive/HelpyiOS.md", "Projets/HelpyiOS.md"])
            XCTAssertEqual($0 as? HelpyError, .helpyCodeFailed(ambiguous.message))
        }
    }

    func testAMemberTheIPhoneDoesNotProvideFailsNamingItself() throws {
        let shim = try boot()
        XCTAssertThrowsError(try shim.run("async (app) => app.workspace")) {
            XCTAssertEqual($0 as? HelpyError, .helpyCodeFailed(HelpyError.obsidianMemberMissing("app.workspace").message))
        }
        XCTAssertThrowsError(try shim.run(#"async (app, require) => require("fs")"#)) {
            XCTAssertEqual($0 as? HelpyError, .helpyCodeFailed(HelpyError.obsidianMemberMissing(#"require("fs")"#).message))
        }
        let isDesktop = try shim.run(#"async (app, require) => (await require("obsidian")).Platform.isDesktopApp"#)
        XCTAssertFalse(isDesktop.toBool())
    }

    func testAWriteShowsAtOnceInTheVault() throws {
        let seen = try boot().run(#"""
        async (app) => {
          await app.vault.createFolder("Logs");
          await app.vault.adapter.write("Logs/e.md", "---\ntype: time_entry\n---\n");
          const file = app.vault.getAbstractFileByPath("Logs/e.md");
          await app.vault.process(file, (text) => text.replace("time_entry", "log"));
          return JSON.stringify({
            listed: app.vault.getMarkdownFiles().includes(file),
            children: app.vault.getAbstractFileByPath("Logs").children.map((entry) => entry.path),
            type: app.metadataCache.getFileCache(file).frontmatter.type,
            exists: await app.vault.adapter.exists("Logs/e.md"),
          });
        }
        """#)
        XCTAssertEqual(seen.toString(), #"{"listed":true,"children":["Logs/e.md"],"type":"log","exists":true}"#)
        XCTAssertEqual(try onDisk("Logs/e.md"), "---\ntype: log\n---\n")
    }

    func testVaultEventsAreAcceptedAndNeverFire() throws {
        let kind = try boot().run(#"""
        async (app) => {
          const ref = app.vault.on("modify", () => { throw new Error("fired"); });
          await app.vault.adapter.write("Tâches/b.md", "---\nstatus: todo\n---\n");
          app.metadataCache.offref(app.metadataCache.on("changed", () => {}));
          app.vault.offref(ref);
          return typeof ref;
        }
        """#)
        XCTAssertEqual(kind.toString(), "object")
    }

    func testTheNextBootParsesOnlyTheNotesThatChanged() throws {
        let readBoth = #"""
        async (app) => {
          const types = ["Projets/HelpyiOS.md", "Archive/HelpyiOS.md"]
            .map((path) => app.metadataCache.getFileCache(app.vault.getAbstractFileByPath(path)).frontmatter.type);
          return JSON.stringify({ types, parsed: globalThis.parsedYAML ?? [] });
        }
        """#
        let first = try boot()
        _ = try first.run(readBoth)
        try first.obsidian.rememberFrontmatter()
        try "---\ntype: archived\n---\n".write(to: root.appendingPathComponent("Archive/HelpyiOS.md"), atomically: true, encoding: .utf8)
        XCTAssertEqual(try boot().run(readBoth).toString(), #"{"types":["project","archived"],"parsed":["type: archived"]}"#)
    }

    func testANoteDeletedAfterBootLeavesTheCacheInsteadOfFailing() throws {
        let shim = try boot()
        try FileManager.default.removeItem(at: root.appendingPathComponent("Tâches/a.md"))
        let seen = try shim.run(#"""
        async (app) => {
          const vanished = app.vault.getAbstractFileByPath("Tâches/a.md");
          const cache = app.metadataCache.getFileCache(vanished);
          const other = app.metadataCache.getFileCache(app.vault.getAbstractFileByPath("Projets/HelpyiOS.md")).frontmatter.type;
          return JSON.stringify({
            cache,
            other,
            listed: app.vault.getMarkdownFiles().some((file) => file.path === "Tâches/a.md"),
            byPath: app.vault.getAbstractFileByPath("Tâches/a.md"),
            byLink: app.metadataCache.getFirstLinkpathDest("a", ""),
          });
        }
        """#)
        XCTAssertEqual(seen.toString(), #"{"cache":null,"other":"project","listed":false,"byPath":null,"byLink":null}"#)
        try shim.obsidian.rememberFrontmatter()
        let saved = try FrontmatterCache(folder: cacheFolder).load()
        XCTAssertFalse(saved.contains("Tâches/a.md"), saved)
        XCTAssertTrue(saved.contains("Projets/HelpyiOS.md"), saved)
    }

    func testExplicitReadsAndWritesOnAMissingNoteStillFailLoud() throws {
        let shim = try boot()
        try FileManager.default.removeItem(at: root.appendingPathComponent("Tâches/a.md"))
        XCTAssertThrowsError(try shim.run(#"async (app) => app.vault.read(app.vault.getAbstractFileByPath("Tâches/a.md"))"#)) {
            XCTAssertTrue(HelpyError.describe($0).contains("a.md"), HelpyError.describe($0))
        }
        XCTAssertThrowsError(try shim.run(#"async (app) => app.fileManager.processFrontMatter(app.vault.getAbstractFileByPath("Tâches/a.md"), () => {})"#)) {
            XCTAssertTrue(HelpyError.describe($0).contains("a.md"), HelpyError.describe($0))
        }
    }

    func testNonMissingReadErrorsStillFailLoudInGetFileCache() throws {
        try Data([0xFF, 0xFE]).write(to: root.appendingPathComponent("Corrupt.md"))
        let shim = try boot()
        XCTAssertThrowsError(try shim.run(#"async (app) => app.metadataCache.getFileCache(app.vault.getAbstractFileByPath("Corrupt.md"))"#)) {
            guard case .helpyCodeFailed(let message)? = $0 as? HelpyError else { return XCTFail(HelpyError.describe($0)) }
            XCTAssertTrue(message.contains("Corrupt.md"), message)
        }
    }
}
