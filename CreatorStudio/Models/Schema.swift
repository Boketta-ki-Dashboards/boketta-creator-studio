import Foundation
import SwiftData

/// Version 1 of the persistent schema (app versions 0.1 / 0.2).
///
/// Migration strategy: when a model changes, copy the current model types into a
/// frozen `CreatorStudioSchemaV1` namespace, add `CreatorStudioSchemaV2` with the new
/// definitions and append a `MigrationStage` to `CreatorStudioMigrationPlan.stages`.
/// All attributes have defaults and relationships are optional, which keeps lightweight
/// migrations possible and the schema compatible with a later CloudKit sync.
enum CreatorStudioSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            SocialAccount.self,
            PlatformConnection.self,
            AccountMetricSnapshot.self,
            PostMetricSnapshot.self,
            PostingTimePreset.self,
            ContentFormat.self,
            ContentCategory.self,
            ProductionStatus.self,
            ContentPost.self,
            ContentSeries.self,
            ContentIdea.self,
            ActivityEntry.self,
            PromptFolder.self,
            PromptTemplate.self,
            PromptVersion.self,
            PostPromptSnapshot.self,
            MediaAsset.self,
            DownloadJob.self,
            MediaOperationRecord.self,
            AppSettings.self,
            SavedFilter.self
        ]
    }
}

enum CreatorStudioMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [CreatorStudioSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

enum PersistenceController {
    static var storeURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("CreatorStudio", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("CreatorStudio.store")
    }

    /// Creates the production container. `inMemory` is used by previews and tests only.
    static func makeContainer(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: CreatorStudioSchemaV1.self)
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration("CreatorStudio", schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        } else {
            configuration = ModelConfiguration("CreatorStudio", schema: schema, url: url ?? storeURL, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: schema, migrationPlan: CreatorStudioMigrationPlan.self, configurations: [configuration])
    }
}
