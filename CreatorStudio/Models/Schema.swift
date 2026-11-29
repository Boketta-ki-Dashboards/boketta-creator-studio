import Foundation
import SwiftData

/// Version 1 of the persistent schema (app versions 0.1 / 0.2). The model types are the
/// frozen copies in `SchemaV1Frozen.swift` – they must match the store written by 0.2.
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

/// Version 2 (app version 0.3 / 0.4): only additive changes – new attributes with default
/// values and the new `AdCampaign` entity – so the migration is lightweight and keeps all data.
///
/// Migration strategy for future changes: copy the current models into a frozen
/// `CreatorStudioSchemaV2` namespace (like V1), add V3 and append a stage below.
enum CreatorStudioSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }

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
            SavedFilter.self,
            AdCampaign.self
        ]
    }
}

enum CreatorStudioMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [CreatorStudioSchemaV1.self, CreatorStudioSchemaV2.self] }
    static var stages: [MigrationStage] { [v1ToV2] }

    static let v1ToV2 = MigrationStage.lightweight(fromVersion: CreatorStudioSchemaV1.self, toVersion: CreatorStudioSchemaV2.self)
}

enum PersistenceController {
    static var storeURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("CreatorStudio", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("CreatorStudio.store")
    }

    /// Creates the production container (same store location as 0.1/0.2).
    /// `inMemory` is used by previews and tests only.
    static func makeContainer(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: CreatorStudioSchemaV2.self)
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration("CreatorStudio", schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        } else {
            configuration = ModelConfiguration("CreatorStudio", schema: schema, url: url ?? storeURL, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: schema, migrationPlan: CreatorStudioMigrationPlan.self, configurations: [configuration])
    }

    /// Opens a store with the frozen 0.2 schema only (used by migration tests).
    static func makeLegacyContainer(url: URL) throws -> ModelContainer {
        let schema = Schema(versionedSchema: CreatorStudioSchemaV1.self)
        let configuration = ModelConfiguration("CreatorStudio", schema: schema, url: url, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
