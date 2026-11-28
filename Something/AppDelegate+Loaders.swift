import Cocoa

// The loaders of the cached repository and file lists, and the sources they fill.
extension AppDelegate {
    func makeRepositoryLoader() -> BackgroundListLoader<String, GhqRepository> {
        let loader = BackgroundListLoader<String, GhqRepository>(
            queueLabel: "com.garaemon.Something.repositoryList",
            readKey: { [weak self] in self?.settings.repositoryRootPath ?? "" },
            makeLoadFunction: { [weak self] in
                let catalog = self?.repositoryCatalog
                return { rootPath in
                    let repositories =
                        catalog?.loadRepositories(URL(fileURLWithPath: rootPath, isDirectory: true))
                        ?? []
                    // Sorted here, off the main thread, so that the source's
                    // own sort on the main thread only confirms the order.
                    return ApplicationMatcher.sortByName(repositories, name: \.name)
                }
            }
        )
        loader.onItemsLoaded = { [weak self] repositories in
            self?.launcherViewModel?.replaceSource(Self.makeRepositorySource(repositories))
        }
        return loader
    }

    func makeFileLoader() -> BackgroundListLoader<[String], LocalFile> {
        let loader = BackgroundListLoader<[String], LocalFile>(
            queueLabel: "com.garaemon.Something.fileList",
            readKey: { [weak self] in self?.settings.fileFolderPaths ?? [] },
            makeLoadFunction: { [weak self] in
                let catalog = self?.fileCatalog
                return { folderPaths in
                    catalog?.loadFiles(
                        folderPaths.map { URL(fileURLWithPath: $0, isDirectory: true) }
                    ) ?? []
                }
            }
        )
        loader.onItemsLoaded = { [weak self] files in
            self?.launcherViewModel?.replaceSource(Self.makeFileSource(files))
        }
        return loader
    }

    static func makeRepositorySource(_ repositories: [GhqRepository]) -> RepositorySource {
        RepositorySource(repositories: repositories, openRepository: openRepository)
    }

    static func makeFileSource(_ files: [LocalFile]) -> FileSource {
        FileSource(
            files: files,
            openFile: openFile,
            revealFile: { NSWorkspace.shared.activateFileViewerSelecting([$0.url]) }
        )
    }

    private static func openRepository(_ repository: GhqRepository) {
        guard !NSWorkspace.shared.open(repository.url) else { return }
        NSLog("Failed to open %@", repository.url.path)
    }

    private static func openFile(_ file: LocalFile) {
        guard !NSWorkspace.shared.open(file.url) else { return }
        NSLog("Failed to open %@", file.url.path)
    }
}
