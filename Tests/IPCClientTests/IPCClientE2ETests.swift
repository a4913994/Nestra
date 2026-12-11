import DeviceModels
import Foundation
import IPCClient
import XCTest

final class IPCClientE2ETests: XCTestCase {
    private func locateBuiltDaemon() throws -> URL {
        let fileURL = URL(fileURLWithPath: #filePath)
        // Tests/IPCClientTests/IPCClientE2ETests.swift -> repo root
        let repoRoot = fileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let daemonURL = repoRoot.appendingPathComponent("build/nestra-daemon")
        guard FileManager.default.isExecutableFile(atPath: daemonURL.path) else {
            throw XCTSkip("nestra-daemon not built at \(daemonURL.path); run make build-daemon first.")
        }
        return daemonURL
    }

    private func makeShortTempSocketPath() throws -> (dir: URL, socketPath: String) {
        let dir = URL(fileURLWithPath: "/tmp/nc-e2e-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return (dir, dir.appendingPathComponent("d.sock").path)
    }

    func testSwiftToGoDaemonPingStreamAndCancel() async throws {
        let daemonURL = try locateBuiltDaemon()
        let (tmpDir, socketPath) = try makeShortTempSocketPath()
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let manager = DaemonProcessManager(socketPath: socketPath, binaryURL: daemonURL)
        defer { Task { await manager.stop() } }
        let readyPong = try await manager.ensureRunning()
        XCTAssertEqual(readyPong.status, "ok")
        XCTAssertEqual(readyPong.protocolVersion, "1.0.0")
        XCTAssertEqual(readyPong.socketPath, socketPath)

        let client = NestraClient(socketPath: socketPath)
        try await client.connect()

        // 1. Verify ping over persistent connection.
        let pong = try await client.ping()
        XCTAssertEqual(pong.pid, readyPong.pid)

        // 2. Verify unknown method maps to RPCError (-32601).
        do {
            _ = try await client.callRawUnknownForTest(method: "nonexistent.method")
            XCTFail("Expected RPC method-not-found error")
        } catch let IPCClientError.rpc(rpcErr) {
            XCTAssertEqual(rpcErr.code, -32601)
        }

        // 3. Verify streaming job progress notifications & cancellation.
        let notifications = await client.notifications()
        let started = try await client.startDemoJob(steps: 80, intervalMS: 50)
        XCTAssertFalse(started.jobID.isEmpty)

        var sawProgress = false
        var sawCanceledTerminal = false
        var sentCancel = false

        for await note in notifications {
            guard note.method == "event.job.progress",
                  let ev = try? note.decodeParams(JobProgressEvent.self),
                  ev.jobID == started.jobID else {
                continue
            }
            sawProgress = true
            if !sentCancel {
                sentCancel = true
                let cancelRes = try await client.cancelJob(jobID: started.jobID)
                XCTAssertTrue(cancelRes.canceled)
            }
            if ev.done {
                sawCanceledTerminal = (ev.canceled == true)
                break
            }
        }

        XCTAssertTrue(sawProgress, "Should receive streaming progress events from Go daemon")
        XCTAssertTrue(sawCanceledTerminal, "Should receive terminal canceled event after job.cancel")

        // 4. Verify device.set_demo_mode + device.list + device.overview end-to-end.
        let demoRes = try await client.setDemoMode(enabled: true)
        XCTAssertTrue(demoRes.demoMode)

        let listRes = try await client.listDevices()
        XCTAssertTrue(listRes.demoMode)
        XCTAssertFalse(listRes.devices.isEmpty)

        let overview = try await client.deviceOverview()
        XCTAssertGreaterThan(overview.storage.totalBytes, 0)
        XCTAssertFalse(overview.evidence.isEmpty)

        // 5. Verify Step 4: App management & uninstall over IPC.
        let appsBefore = try await client.listApps()
        XCTAssertFalse(appsBefore.apps.isEmpty)
        let uninstallRes = try await client.uninstallApp(bundleID: "com.ideasoncanvas.mindnode")
        XCTAssertTrue(uninstallRes.removed)

        // 6. Verify Step 5: Home screen organize + automatic snapshot rollback.
        let origLayout = try await client.getHomeScreenLayout()
        let organized = try await client.organizeHomeScreen()
        XCTAssertEqual(organized.layout.dock.count, origLayout.dock.count)
        let rolledBack = try await client.rollbackHomeScreen(snapshotID: organized.snapshot.id)
        XCTAssertEqual(rolledBack.pages.count, origLayout.pages.count)

        // 7. Verify Step 6: Files listing & custom external backup target.
        let filesRes = try await client.listFiles(path: "/")
        XCTAssertFalse(filesRes.entries.isEmpty)

        let extBackupDir = tmpDir.appendingPathComponent("ExtSSD-Backups", isDirectory: true)
        let savedCfg = try await client.saveBackupConfig(
            BackupConfig(destinationPath: extBackupDir.path, encrypted: true, autoOnPlugIn: false)
        )
        XCTAssertEqual(savedCfg.destinationPath, extBackupDir.path)
        let backupRec = try await client.runBackup(udid: "E2E-UDID", deviceName: "E2E iPhone")
        XCTAssertTrue(backupRec.encrypted)
        XCTAssertTrue(FileManager.default.fileExists(atPath: extBackupDir.appendingPathComponent("E2E-UDID/NestraBackup.json").path))

        // 8. Verify zero-zombie shutdown: stop() closes stdin pipe & terminates daemon cleanly (#10).
        let daemonPID = readyPong.pid
        await client.disconnect()
        await manager.stop()
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertNotEqual(kill(pid_t(daemonPID), 0), 0, "Daemon process \(daemonPID) must exit cleanly with zero zombies")
    }
}
