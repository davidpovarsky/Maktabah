    func fetchBook(byId bookId: Int) throws -> BooksData? {
        lock.lock()
        defer { lock.unlock() }
        let db = try requireDatabase()
        let schema = try OtzariaBookSchemaCompatibility.projection(in: db)

        return try db.fetch(query: """
            SELECT b.id, b.title, b.categoryId, b.heShortDesc, b.orderIndex, b.totalLines,
                   \(schema.filePath),
                   COALESCE((SELECT ba.authorId FROM book_author ba WHERE ba.bookId = b.id ORDER BY ba.authorId LIMIT 1), 0) AS firstAuthorId
            FROM book b
            WHERE b.id = ?
            LIMIT 1
        """, parameters: [bookId]) { row -> BooksData in
            let shortDescription = row.string(at: 3) ?? ""
            let filePath = row.string(at: 6) ?? ""
            let workKey = !filePath.isEmpty ? filePath : "book:\(bookId)"
            let locator = TextLocator(backend: .otzaria, workKey: workKey, position: .legacyLine(0))
            let book = BooksData(
                id: row.int(at: 0),
                book: row.string(at: 1) ?? "Untitled",
                archive: 0,
                muallif: row.int(at: 7),
                bithoqoh: shortDescription,
                info: shortDescription.isEmpty ? filePath : shortDescription,
                backendLocator: locator,
                backendSearchPath: filePath.isEmpty ? nil : filePath
            )
            book.catId = row.int(at: 2)
            book.orderIndex = row.isNull(at: 4) ? nil : row.int(at: 4)
            book.totalLines = row.isNull(at: 5) ? nil : row.int(at: 5)
            book.pdfCs = 4
            return book
        }.first
    }

    func resolveBook(stableKey: String, expectedBookId: Int) throws -> BooksData? {
        let normalizedKey = stableKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPath = normalizedKey.hasPrefix("/") ? String(normalizedKey.dropFirst()) : normalizedKey
        let parsedId = normalizedKey.hasPrefix("book:")
            ? Int(normalizedKey.dropFirst("book:".count))
            : Int(normalizedKey)
        let effectiveExpected = expectedBookId > 0 ? expectedBookId : parsedId

        let resolvedID: Int? = try withDatabase { database in
            let schema = try OtzariaBookSchemaCompatibility.projection(in: database)
            let rows = try database.fetch(query: """
                SELECT b.id
                FROM book b
                WHERE NULLIF(TRIM(\(schema.filePath)), '') = ?
                   OR LTRIM(NULLIF(TRIM(\(schema.filePath)), ''), '/') = ?
                   OR 'book:' || b.id = ?
                   OR b.id = ?
                LIMIT 2
            """, parameters: [normalizedKey, cleanPath, "book:\(effectiveExpected ?? -1)", effectiveExpected ?? -1]) { row in row.int(at: 0) }
            guard rows.count == 1 else { return nil }
            if let effectiveExpected, rows[0] != effectiveExpected { return nil }
            return rows[0]
        }
        guard let resolvedID else { return nil }
        return try fetchBook(byId: resolvedID)
    }

