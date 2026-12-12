import Testing
@testable import MenubarTranslateCore

/// The catalog is the one place the default model is decided. These tests pin the
/// invariants that keep either candidate installable and switchable.
@Suite("ModelCatalog")
struct ModelCatalogTests {

    @Test("both candidates are first-class catalog entries")
    func candidates() {
        #expect(ModelCatalog.model(id: "gemma4-e2b")?.fileName == "gemma-4-E2B_q4_0-it.gguf")
        #expect(ModelCatalog.model(id: "hy-mt3-1.8b")?.fileName == "Hy-MT3-1.8B-Q4_K_M.gguf")
    }

    @Test("the default is always a catalog member")
    func defaultIsMember() {
        #expect(ModelCatalog.all.contains(ModelCatalog.defaultModel))
        #expect(ModelCatalog.defaultFileName == ModelCatalog.defaultModel.fileName)
    }

    @Test("ids and file names are unique")
    func uniqueness() {
        #expect(Set(ModelCatalog.all.map(\.id)).count == ModelCatalog.all.count)
        #expect(Set(ModelCatalog.all.map(\.fileName)).count == ModelCatalog.all.count)
    }

    @Test("artifact pins are complete and well-formed")
    func pins() {
        for model in ModelCatalog.all {
            #expect(!model.fileName.isEmpty)
            #expect(model.fileName.hasSuffix(".gguf"))
            #expect(model.repository.contains("/"))
            #expect(model.revision.count == 40, "\(model.id) revision must be a full commit sha")
            #expect(model.sha256.count == 64, "\(model.id) digest must be sha256")
            #expect(model.sizeBytes > 0)
            #expect(model.license == "Apache-2.0")
        }
    }

    @Test("lookup by file name mirrors lookup by id")
    func lookupByFileName() {
        for model in ModelCatalog.all {
            #expect(ModelCatalog.model(fileName: model.fileName)?.id == model.id)
        }
        #expect(ModelCatalog.model(fileName: "nope.gguf") == nil)
    }
}
