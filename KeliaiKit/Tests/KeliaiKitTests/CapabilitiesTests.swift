import Foundation
import Testing
@testable import KeliaiKit

@Suite struct CapabilitiesTests {
    private func me(_ roles: [Role]) -> Me {
        Me(id: "1", email: "a@b.lt", name: "A", roles: roles)
    }

    /// Visos programėlėje naudojamos galimybės — pavadinimai kaip serverio `permissions.ts`.
    @Test func usedCapabilities() {
        #expect(Set(Capability.allCases.map(\.rawValue)) == ["materials.prices", "materials.writeoff.book"])
    }

    /// Rolės kaip `rolePolicies[rolė].caps` (`permissions.ts`).
    @Test func rolesMirrorServer() {
        let all: [Role] = [.admin, .executive, .manager, .foreman, .dispatcher, .storekeeper, .accountant,
                           .payrollViewer, .hr]
        let expected: [Capability: [Role]] = [
            .materialsPrices: [.admin, .executive, .manager, .storekeeper, .accountant],
            .materialsWriteoffBook: [.admin, .executive, .manager, .storekeeper, .accountant],
        ]
        #expect(Set(expected.keys) == Set(Capability.allCases))
        for capability in Capability.allCases {
            let allowed = expected[capability] ?? []
            for role in all {
                #expect(me([role]).can(capability) == allowed.contains(role),
                        "\(capability.rawValue) \(role.rawValue)")
            }
        }
    }

    @Test func noRolesAndSeveralRoles() {
        #expect(!me([]).can(.materialsPrices))
        #expect(me([.foreman, .accountant]).can(.materialsWriteoffBook))
        #expect(!me([.foreman, .dispatcher, .hr]).can(.materialsPrices))
        // Nežinoma (naujesnio serverio) rolė galimybių neduoda.
        #expect(!me([Role(rawValue: "NAUJA")]).can(.materialsPrices))
    }
}
