#if canImport(CryptoKit)
import Foundation
import Testing
@testable import PotassiumCore

/// Made by make-rayconfig.js with Node's own scrypt and AES, password "hunter2".
private let export = Data(base64Encoded: "UkFZQ0ZHMwp4AAAAH4sIAAAAAAAAEx3LQQqDMBBG4bvM2oVpMknGg7hPZ35RsCpGhCLevdLlg+9dVHXEp/TY67Qu1PmGsOj+3Y5/XjSd1FE2tpQkakgqmVvfDhbfgAz6EjFHDdUyH4+EBnBgNihQDMFl558jerPE2ei+f9d8euh0AAAAnneO6eyE7erPDu4e6yWH+QkAHcbrshrGrbodxGM+Qr7rgVy4TKy6Q3hJWJauPPjsz8DTHPAJ7s0eUG0U9DOmYHpkRfJSeJvCwdC5CbDre7zbS5Q9Fb5E72zylhpXZ1N5vew8vXsITibXHmo7MDPNv7oyQhIp6sMI0c0GH0YW8zeC4eGbC0YkIEngBP69aYSfl9KgqBM5PDeEnGuLQ7S76i5RMI9Qjgmm9bhVF333qJHXAqIQxu60or5Rn4RxwTvBKhvsieNBktjpodsD+qlLO14lCc1YlstHe9T8b/SbkaLklMQ=")!

@Test func readsARaycastExport() throws {
    let r = try RaycastImport.read(export, password: "hunter2")
    #expect(r.links.first?.link == "https://npmjs.com/search?q={query}")
    #expect(r.snippets.first?.keyword == "!so")
    #expect(r.aliases.first?.alias == "ch")
}

@Test func refusesAWrongPassword() {
    #expect(throws: RaycastImport.Problem.wrongPassword) { try RaycastImport.read(export, password: "nope") }
    #expect(throws: RaycastImport.Problem.needsPassword) { try RaycastImport.read(export, password: "") }
    #expect(throws: RaycastImport.Problem.notAnExport) { try RaycastImport.read(Data("hello".utf8), password: "x") }
}
#endif
