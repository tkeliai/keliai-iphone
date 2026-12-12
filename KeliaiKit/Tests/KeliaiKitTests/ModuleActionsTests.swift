import Foundation
import Testing
@testable import KeliaiKit

private func json(_ value: some Encodable) throws -> [String: Any] {
    let data = try JSONEncoder().encode(value)
    return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
}

@Suite struct MaterialsInputTests {
    @Test func orderInputSendsNulls() throws {
        let line = MaterialOrderInput.Line(materialId: "m", quantity: 2.5)
        let body = try json(MaterialOrderInput(siteId: "s", lines: [line], neededBy: nil, note: nil))
        #expect(body["neededBy"] is NSNull)
        #expect(body["address"] is NSNull)
        #expect(body["contact"] is NSNull)
        #expect(body["note"] is NSNull)
        #expect(body["deliverTo"] as? String == "SITE")
        #expect(body["version"] == nil)
        let lines = body["lines"] as? [[String: Any]] ?? []
        #expect(lines.count == 1)
        #expect(lines[0]["id"] == nil)
        #expect(lines[0]["spec"] is NSNull)
        #expect(lines[0]["unitPrice"] is NSNull)
        #expect(lines[0]["estimateLineId"] is NSNull)
        #expect(lines[0].count == 6)
        let edit = try json(MaterialOrderInput(
            siteId: "s", lines: [.init(id: "l", materialId: "m", quantity: 1, unitPrice: 12.5)], neededBy: "2026-12-20",
            note: "x", version: 3))
        #expect(edit["version"] as? Int == 3)
        #expect((edit["lines"] as? [[String: Any]])?[0]["id"] as? String == "l")
    }

    @Test func placeAndQuoteInputs() throws {
        let place = try json(MaterialOrderPlaceInput(
            supplierId: "t", expectedDate: nil, deliverTo: "WAREHOUSE", note: nil,
            prices: [.init(lineId: "l", unitPrice: nil)], version: 2))
        #expect(place["expectedDate"] is NSNull)
        #expect(place.count == 6)
        #expect((place["prices"] as? [[String: Any]])?[0]["unitPrice"] is NSNull)
        let quote = try json(MaterialQuoteInput(
            supplierId: "t", receivedAt: nil, validUntil: nil, deliveryTerms: nil, paymentTerms: "15 d.",
            lines: [.init(orderLineId: "l", unitPrice: 3)]))
        #expect(quote["validUntil"] is NSNull)
        #expect(quote["paymentTerms"] as? String == "15 d.")
        #expect(quote.count == 6)
    }

    @Test func deliveryInput() throws {
        let created = try json(MaterialDeliveryInput(
            siteId: "s", date: "2026-12-11", source: "SUPPLIER", supplierId: nil, docNo: nil, note: nil,
            lines: [.init(materialId: "m", quantity: 4)]))
        #expect(created["supplierId"] is NSNull)
        #expect(created["orderId"] is NSNull)
        #expect(created["invoiceNo"] is NSNull)
        #expect(created["version"] == nil)
        #expect(created.count == 9)
        let line = (created["lines"] as? [[String: Any]])?[0] ?? [:]
        #expect(line["unitPrice"] is NSNull)
        #expect(line["orderLineId"] is NSNull)
        #expect(line.count == 5)
    }

    @Test func planAndWriteOffInputs() throws {
        let plan = try json(MaterialPlanLineInput(
            siteId: "s", materialId: "m", quantity: 0, estimateLineId: nil, note: nil, unit: ""))
        #expect(plan["estimateLineId"] is NSNull)
        #expect(plan["unit"] == nil)
        #expect(plan["id"] == nil)
        let submit = try json(MaterialWriteOffTransitionInput(action: "SUBMIT", version: 1, note: nil))
        #expect(submit["note"] is NSNull)
        #expect(submit["actId"] == nil)
        #expect(submit.count == 3)
        let approve = try json(MaterialWriteOffTransitionInput(approveVersion: 2, note: "ok", actId: nil, basis: "1 etapas"))
        #expect(approve["action"] as? String == "APPROVE")
        #expect(approve["actId"] is NSNull)
        #expect(approve["basis"] as? String == "1 etapas")
    }

    @Test func decodesWriteOffCardAndOrder() throws {
        let data = Data("""
        {"writeOff":{"id":"w","no":4,"siteId":"s","siteCode":"2603","siteName":"Gatvė","month":"2026-12",
        "status":"SUBMITTED","actId":null,"actNumber":null,"basis":null,"note":null,
        "dvConfirmed":{"name":"Jonas","at":"2026-12-10T08:00:00.000Z"},"pvConfirmed":null,"booked":null,"version":2,
        "createdAt":"2026-12-10T08:00:00.000Z","lines":[{"materialId":"m","name":"Smėlis","unit":"t","code":null,
        "quantity":12.5,"scrapped":0,"avgPrice":null,"value":null,"works":["1 Darbas"]}],"total":null,"usages":3,
        "pricesFixed":false,"pending":1},"acts":[{"id":"a","number":2,"month":"2026-11","status":"APPROVED"}],
        "usages":[]}
        """.utf8)
        let card = try JSONDecoder().decode(MaterialWriteOffCard.self, from: data)
        #expect(card.writeOff.lines?.first?.works == ["1 Darbas"])
        #expect(card.writeOff.pending == 1)
        #expect(MaterialRules.signature(card.writeOff.dvConfirmed) == "Jonas, 2026-12-10")
        #expect(MaterialRules.signature(nil) == "—")
        #expect(card.acts.first?.number == 2)
    }

    @Test func capabilities() {
        let foreman = Me(id: "1", email: "a@b.lt", name: "A", roles: [.foreman])
        let keeper = Me(id: "2", email: "a@b.lt", name: "B", roles: [.storekeeper])
        #expect(!foreman.can("materials.prices"))
        #expect(keeper.can("materials.prices"))
        #expect(keeper.can("materials.writeoff.book"))
        #expect(!keeper.isAdmin)
        #expect(!keeper.isManager)
    }
}

@Suite struct IvazLocalTests {
    private let suppliers = [
        MaterialSupplier(id: "1", name: "Karjeras", code: "111"),
        MaterialSupplier(id: "2", name: "Karjeras", code: "222"),
        MaterialSupplier(id: "3", name: "Asfaltas", code: nil),
    ]

    @Test func supplierFromText() {
        let exact = IvazLocalRules.supplier(text: "karjeras (222) ", code: "", suppliers: suppliers)
        #expect(exact.choice == .existing("2"))
        #expect(exact.hint == nil)
        let many = IvazLocalRules.supplier(text: "Karjeras", code: "", suppliers: suppliers)
        #expect(many.ambiguous)
        let one = IvazLocalRules.supplier(text: "asfaltas", code: "", suppliers: suppliers)
        #expect(one.choice == .existing("3"))
        // Be kodo įrašytas tiekėjas sutampa su sąrašo įrašu — kodo laukas nerodomas.
        #expect(IvazLocalRules.supplier(text: "Asfaltas", code: "333", suppliers: suppliers).choice == .existing("3"))
        let coded = IvazLocalRules.supplier(text: "Karjeras", code: "333", suppliers: suppliers)
        #expect(coded.choice == .new(name: "Karjeras", code: "333"))
        #expect(coded.hint == "Šiuo pavadinimu kataloge yra kitas kodas — bus naujas tiekėjas.")
        #expect(coded.warn)
        let known = IvazLocalRules.supplier(text: "Karjeras", code: "111", suppliers: suppliers)
        #expect(known.hint == "Šiuo kodu kataloge yra „Karjeras (111)“ — bus naudojamas jis.")
        let fresh = IvazLocalRules.supplier(text: "Naujas", code: "", suppliers: suppliers)
        #expect(fresh.choice == .new(name: "Naujas", code: nil))
        #expect(fresh.warn)
        let empty = IvazLocalRules.supplier(text: " ", code: "", suppliers: suppliers)
        #expect(empty.choice == .new(name: "", code: nil))
        #expect(empty.hint == nil)
    }

    @Test func localInputEncoding() throws {
        let existing = try json(IvazLocalInput(
            date: "2026-12-11", time: nil, docNo: "KAR-1", supplier: .existing("1"), siteId: nil, unloadAddress: nil,
            loadAddress: nil, carrierName: nil, vehicle: nil, driver: nil, note: nil,
            lines: [.init(materialId: "m", quantity: 12.345, unit: "t")], version: nil))
        #expect(existing["supplierId"] as? String == "1")
        #expect(existing["supplierName"] == nil)
        #expect(existing["supplierCode"] == nil)
        #expect(existing["time"] is NSNull)
        #expect(existing["siteId"] is NSNull)
        #expect(existing["enteredVia"] as? String == "MOBILE")
        #expect(existing["version"] == nil)
        let fresh = try json(IvazLocalInput(
            date: "2026-12-11", time: "07:30", docNo: "1", supplier: .new(name: "Naujas", code: nil), siteId: "s",
            unloadAddress: nil, loadAddress: nil, carrierName: nil, vehicle: nil, driver: nil, note: nil, lines: [],
            version: 4))
        #expect(fresh["supplierId"] == nil)
        #expect(fresh["supplierName"] as? String == "Naujas")
        #expect(fresh["supplierCode"] is NSNull)
        #expect(fresh["version"] as? Int == 4)
    }

    @Test func factorsAndQuantity() {
        #expect(IvazLocalRules.factor(from: "KG", to: "t") == 0.001)
        #expect(IvazLocalRules.factor(from: "Tonos", to: "t") == 1)
        #expect(IvazLocalRules.factor(from: "M*3", to: "t") == nil)
        #expect(IvazLocalRules.factorText(0.001) == "0,001")
        #expect(IvazLocalRules.factorText(1.65) == "1,65")
        #expect(IvazLocalRules.quantityError(12.345) == nil)
        #expect(IvazLocalRules.quantityError(0) != nil)
        #expect(IvazLocalRules.quantityError(1.2345) != nil)
    }

    @Test func mapInput() throws {
        let unlink = try json(IvazMaterialMapInput(
            consignorCode: "123", productKey: "smelis", materialId: nil, skip: false, factor: 1))
        #expect(unlink["materialId"] is NSNull)
        #expect(unlink["materialUnit"] == nil)
        #expect(unlink.count == 5)
    }
}

@Suite struct MachineCardTests {
    @Test func machineInputWithoutWaybills() throws {
        let body = try json(MachineInput(
            typeId: "t", name: "Volas", plate: nil, code: "VOL-1", operator: nil, operatorId: nil, withOperator: false,
            owned: true, lessor: nil, rate: nil, status: "WORKING", note: nil))
        #expect(body["plate"] is NSNull)
        #expect(body["operatorId"] is NSNull)
        #expect(body["rate"] is NSNull)
        #expect(body["fuel"] == nil)
        #expect(body["normKm"] == nil)
        #expect(body.count == 12)
        let full = try json(MachineInput(
            typeId: "t", name: "Volas", plate: nil, code: nil, operator: nil, operatorId: "e", withOperator: false,
            owned: true, lessor: nil, rate: 45.5, status: "REPAIR", note: nil, waybills: true, meter: "KM", normKm: 28.5))
        #expect(full["fuel"] is NSNull)
        #expect(full["normKm"] as? Double == 28.5)
        #expect(full["normHours"] is NSNull)
        #expect(full.count == 17)
    }

    @Test func repairInputDates() throws {
        let planned = try json(MachineRepairInput(
            from: "2026-12-11", to: "2026-12-12", kind: "REPAIR", comment: "", status: "PLANNED",
            actualFrom: "2026-12-11", actualTo: "2026-12-11"))
        #expect(planned["actualFrom"] is NSNull)
        #expect(planned["actualTo"] is NSNull)
        #expect(planned["noteId"] is NSNull)
        #expect(planned["expectedStamp"] == nil)
        let active = try json(MachineRepairInput(
            from: "2026-12-11", to: "2026-12-12", kind: "REPAIR", comment: "x", status: "ACTIVE",
            actualFrom: "2026-12-11", actualTo: "2026-12-11", expectedStamp: "s1"))
        #expect(active["actualFrom"] as? String == "2026-12-11")
        #expect(active["actualTo"] is NSNull)
        #expect(active["expectedStamp"] as? String == "s1")
    }

    @Test func operatorsAndNumbers() {
        #expect(MachineryRules.canOperate("Mechanizatorius - kelio darbininkas"))
        #expect(MachineryRules.canOperate(nil))
        #expect(!MachineryRules.canOperate("Kelio darbininkas"))
        #expect(MachineryRules.optionalNumber(" ") == .success(nil))
        #expect(MachineryRules.optionalNumber("45,50") == .success(45.5))
        #expect(MachineryRules.optionalNumber("1.234,56") == .failure(MachineNumberError()))
    }

    @Test func decodesCondition() throws {
        let data = Data("""
        {"notes":[{"id":"n","kind":"FAULT","text":"Nutekėjo alyva","canWork":false,"author":"Jonas",
        "createdAt":"2026-12-11T08:00:00.000Z","resolvedBy":null,"resolvedAt":null,"resolution":null}],
        "repairs":[{"id":"r","from":"2026-12-11","to":"2026-12-12","kind":"REPAIR","comment":"","status":"PLANNED",
        "actualFrom":null,"actualTo":null,"noteId":"n","stamp":"abc"}],"canManage":true,"machineLabel":"VOL-1 Volas"}
        """.utf8)
        let c = try JSONDecoder().decode(MachineCondition.self, from: data)
        #expect(c.repairs.first?.noteId == "n")
        #expect(c.notes.first?.canWork == false)
    }
}
