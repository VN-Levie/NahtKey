import XCTest
@testable import NahtKeyApp

final class SecureInputStatusTests: XCTestCase {
    func testOwnerComesFromCurrentUsersOnConsoleSession() {
        let sessions = [
            session(user: 502, onConsole: false, pid: 100),
            session(user: 501, onConsole: false, pid: 200),
            session(user: 501, onConsole: true, pid: 300)
        ]

        XCTAssertEqual(SecureInputStatus.ownerPID(in: sessions, for: 501), 300)
        XCTAssertNil(SecureInputStatus.ownerPID(in: sessions, for: 502))
    }

    func testMissingOrInvalidOwnerDoesNotBorrowFromAnotherSession() {
        for pid in [nil, 0, -1] as [Int32?] {
            let sessions = [
                session(user: 502, onConsole: true, pid: 100),
                session(user: 501, onConsole: true, pid: pid)
            ]
            XCTAssertNil(SecureInputStatus.ownerPID(in: sessions, for: 501))
        }
        XCTAssertNil(SecureInputStatus.available.menuMessage)
        XCTAssertEqual(SecureInputStatus.locked(owner: nil).menuMessage, "Secure Input đang bật · Chưa rõ ứng dụng")
    }

    private func session(user: UInt32, onConsole: Bool, pid: Int32?) -> [String: Any] {
        var fields: [String: Any] = ["kCGSSessionUserIDKey": user, "kCGSSessionOnConsoleKey": onConsole]
        fields["kCGSSessionSecureInputPID"] = pid
        return fields
    }
}
