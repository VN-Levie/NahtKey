import AppKit
import Carbon
import IOKit

enum SecureInputStatus: Equatable {
    case available
    case locked(owner: String?)

    static func current() -> Self {
        guard IsSecureEventInputEnabled() else { return .available }
        let root = IORegistryGetRootEntry(kIOMainPortDefault)
        guard root != IO_OBJECT_NULL else { return .locked(owner: nil) }
        defer { IOObjectRelease(root) }

        // The console session's owner is diagnostic metadata. It can be absent
        // even when macOS reports that Secure Event Input is active.
        let sessions = IORegistryEntryCreateCFProperty(root, "IOConsoleUsers" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? [[String: Any]]
        let owner = ownerPID(in: sessions ?? [], for: getuid())
            .flatMap { NSRunningApplication(processIdentifier: $0) }
        return .locked(owner: owner?.localizedName ?? owner?.bundleIdentifier)
    }

    static func ownerPID(in sessions: [[String: Any]], for user: uid_t) -> pid_t? {
        guard let session = sessions.first(where: {
            $0["kCGSSessionOnConsoleKey"] as? Bool == true
                && $0["kCGSSessionUserIDKey"] as? uid_t == user
        }), let pid = session["kCGSSessionSecureInputPID"] as? pid_t, pid > 0 else { return nil }
        return pid
    }

    var menuMessage: String? {
        switch self {
        case .available: nil
        case .locked(let owner?): "\(owner) đang giữ Secure Input"
        case .locked(owner: nil): "Secure Input đang bật · Chưa rõ ứng dụng"
        }
    }
}
