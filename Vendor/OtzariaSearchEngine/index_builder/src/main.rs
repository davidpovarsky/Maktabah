//! Headless producer and verifier for the prebuilt Otzaria lexical index.
//!
//! It drives the same C/JSON bridge the app links, on the same pinned engine,
//! and mirrors the catalogue plan, batching and finalization of
//! `Source/Otzaria/Search/OtzariaSearchIndexer.swift`. `verify` proves that a
//! given index holds exactly the books this plan describes: it compares the
//! engine's own per-book fingerprints (text, title, topics, order and facets).
//! Running it on an app-built release is therefore the parity test.

mod corpus;
mod engine;

use corpus::{Book, Corpus};
use engine::Engine;
use serde_json::{json, Value};
use std::collections::{BTreeSet, HashMap};
use std::path::{Path, PathBuf};
use std::time::Instant;

pub type Result<T> = std::result::Result<T, String>;

const ADAPTER_VERSION: &str = "0.1.0";
// OtzariaSearchIndexer.BatchLimits
const MAX_BOOKS: usize = 16;
const MAX_DOCUMENTS: usize = 20_000;
const MAX_RAW_BYTES: u64 = 16 * 1024 * 1024;
const ELAPSED_BUDGET_SECONDS: f64 = 20.0;

const USAGE: &str = "usage: otzaria-index-builder build|verify --database DB --index DIR \
--report JSON [--query TEXT]... [--expect-catalogue-hash HEX] [--expect-documents N]";

fn main() {
    if let Err(error) = run() {
        eprintln!("otzaria-index-builder: {error}");
        std::process::exit(1);
    }
}

struct Arguments(HashMap<String, Vec<String>>);

impl Arguments {
    fn parse(raw: &[String]) -> Result<Self> {
        let mut values: HashMap<String, Vec<String>> = HashMap::new();
        for pair in raw.chunks(2) {
            let [name, value] = pair else {
                return Err(format!("missing value for {}", pair[0]));
            };
            let name = name.strip_prefix("--").ok_or(USAGE)?;
            values.entry(name.to_owned()).or_default().push(value.clone());
        }
        Ok(Self(values))
    }

    fn optional(&self, name: &str) -> Option<&str> {
        self.0.get(name).map(|all| all[0].as_str())
    }

    fn path(&self, name: &str) -> Result<PathBuf> {
        self.optional(name)
            .map(PathBuf::from)
            .ok_or_else(|| format!("--{name} is required"))
    }

    fn all(&self, name: &str) -> &[String] {
        self.0.get(name).map(Vec::as_slice).unwrap_or(&[])
    }
}

fn run() -> Result<()> {
    let raw: Vec<String> = std::env::args().skip(1).collect();
    let command = raw.first().ok_or(USAGE)?;
    let arguments = Arguments::parse(&raw[1..])?;
    let database = arguments.path("database")?;
    let index = arguments.path("index")?;
    let report_path = arguments.path("report")?;

    let build = engine::build_info()?;
    if build["adapterVersion"] != ADAPTER_VERSION {
        return Err(format!("adapter version is {}", build["adapterVersion"]));
    }
    let order = build["defaultGenerationOrder"]
        .as_u64()
        .and_then(|order| u32::try_from(order).ok())
        .ok_or("the engine reports no generation order")?;
    let corpus = Corpus::open(&database)?;
    let catalogue_hash = corpus.catalogue_hash();
    eprintln!("plan books={} catalogueHash={catalogue_hash}", corpus.books.len());
    if let Some(expected) = arguments.optional("expect-catalogue-hash") {
        if expected != catalogue_hash {
            return Err(format!("catalogue hash is {catalogue_hash}, expected {expected}"));
        }
    }

    let mut report = json!({ "catalogueHash": catalogue_hash });
    match command.as_str() {
        "build" => {
            let built = build_index(&corpus, &index, order)?;
            write_identity(&index, &database, &build, &catalogue_hash)?;
            merge(&mut report, built);
        }
        "verify" => {}
        _ => return Err(USAGE.to_owned()),
    }
    merge(&mut report, verify_index(&corpus, &index, order, arguments.all("query"))?);
    if let Some(expected) = arguments.optional("expect-documents") {
        if report["indexedDocuments"].to_string() != expected {
            return Err(format!(
                "document count is {}, expected {expected}",
                report["indexedDocuments"]
            ));
        }
    }
    report["engine"] = build;
    report["passed"] = json!(true);
    write_json(&report_path, &report)
}

fn merge(report: &mut Value, other: Value) {
    if let (Value::Object(report), Value::Object(other)) = (report, other) {
        report.extend(other);
    }
}

fn build_index(corpus: &Corpus, index: &Path, order: u32) -> Result<Value> {
    if index.exists() {
        return Err(format!("{} already exists; a build starts empty", index.display()));
    }
    std::fs::create_dir_all(index).map_err(|error| error.to_string())?;
    let started = Instant::now();
    let mut next = 0;
    let mut batches = 0;
    let mut added_documents: u64 = 0;
    while next < corpus.books.len() {
        let batch_started = Instant::now();
        let engine = Engine::open(index)?;
        engine.set_bulk_indexing(true)?;
        let (mut books, mut documents, mut bytes) = (0, 0, 0u64);
        while let Some(book) = corpus.books.get(next) {
            let fits = books == 0
                || (books < MAX_BOOKS
                    && documents + book.total_lines.max(1) <= MAX_DOCUMENTS
                    && bytes + book.estimated_bytes <= MAX_RAW_BYTES
                    && batch_started.elapsed().as_secs_f64() < ELAPSED_BUDGET_SECONDS);
            if !fits {
                break;
            }
            let lines = corpus.lines(book)?;
            let measured: u64 = lines.iter().map(|line| line.content.len() as u64).sum();
            // The app quarantines unreadable books. A published index must be
            // complete, so any failure stops the build instead.
            let added = engine
                .add_book(corpus, book, next, order, &lines)
                .map_err(|error| format!("book {} ({}): {error}", book.id, book.title))?;
            books += 1;
            documents += added as usize;
            bytes += book.estimated_bytes.max(measured);
            next += 1;
            if book.total_lines.max(1) > MAX_DOCUMENTS || measured > MAX_RAW_BYTES {
                break;
            }
        }
        engine.command("commit")?;
        batches += 1;
        added_documents += documents as u64;
        if batches % 25 == 0 || next == corpus.books.len() {
            eprintln!(
                "batch={batches} books={next}/{} documents={added_documents} elapsed={}s",
                corpus.books.len(),
                started.elapsed().as_secs()
            );
        }
    }

    let engine = Engine::open(index)?;
    engine.set_bulk_indexing(false)?;
    engine.command("commit")?;
    let (segments_before, bytes_before) = (segment_count(index)?, directory_size(index)?);
    let optimize = Instant::now();
    engine.command("optimize")?;
    let duration = optimize.elapsed().as_secs_f64();
    let count = engine.document_count()?;
    drop(engine);
    if count != added_documents {
        return Err(format!("index holds {count} documents, {added_documents} were added"));
    }
    write_json(
        &index.join("otzaria_lexical_build_metrics.json"),
        &json!({
            "segmentsBeforeOptimize": segments_before,
            "segmentsAfterOptimize": segment_count(index)?,
            "bytesBeforeOptimize": bytes_before,
            "bytesAfterOptimize": directory_size(index)?,
            "optimizeDurationSeconds": duration,
        }),
    )?;
    Ok(json!({ "batchSequence": batches, "buildSeconds": started.elapsed().as_secs() }))
}

fn write_identity(index: &Path, database: &Path, build: &Value, catalogue_hash: &str) -> Result<()> {
    let metadata = std::fs::metadata(database).map_err(|error| error.to_string())?;
    write_json(
        &index.join("otzaria_search_identity.json"),
        &json!({
            "database": {
                "databasePath": database, "fileSize": metadata.len(), "modificationTime": 0,
            },
            "upstreamCommit": build["upstreamCommit"],
            "engineVersion": build["engineVersion"],
            "indexSchemaVersion": build["indexSchemaVersion"],
            "defaultGenerationOrder": build["defaultGenerationOrder"],
            "adapterVersion": build["adapterVersion"],
            "resourceHashes": build["resourceHashes"],
            "catalogueHash": catalogue_hash,
        }),
    )
}

fn verify_index(corpus: &Corpus, index: &Path, order: u32, queries: &[String]) -> Result<Value> {
    let compatibility = engine::compatibility(index)?;
    if compatibility["compatible"] != true {
        return Err(format!("index is not compatible: {compatibility}"));
    }
    let engine = Engine::open(index)?;
    let documents = engine.document_count()?;
    let paths = engine.indexed_file_paths()?;
    let unique: BTreeSet<&String> = paths.iter().collect();
    let planned: BTreeSet<String> = corpus.books.iter().map(Book::file_path).collect();
    if unique.len() != paths.len() || !unique.iter().copied().eq(planned.iter()) {
        return Err(format!(
            "index has {} source paths ({} unique), the database plan has {}",
            paths.len(),
            unique.len(),
            planned.len()
        ));
    }

    let stored = engine.book_fingerprints()?;
    let (mut text_books, mut pdf_books, mut database_lines) = (0, 0, 0);
    let mut different = Vec::new();
    for (ordinal, book) in corpus.books.iter().enumerate() {
        database_lines += book.total_lines;
        if book.is_pdf() {
            pdf_books += 1;
            continue;
        }
        text_books += 1;
        let text = corpus::joined_text(&corpus.lines(book)?);
        let expected = engine::fingerprint(corpus, book, ordinal, order, &text)?;
        // Zero is the engine's marker for conflicting or missing fingerprints.
        if expected == 0 || stored.get(&book.file_path()) != Some(&expected) {
            different.push(book.id);
        }
    }
    if !different.is_empty() {
        return Err(format!(
            "{} of {text_books} text books differ from the database; first ids: {:?}",
            different.len(),
            &different[..different.len().min(20)]
        ));
    }

    let mut query_checks = Vec::new();
    for query in queries {
        let page = engine.search(query, "/", 5)?;
        let results = page["results"].as_array().cloned().unwrap_or_default();
        if results.is_empty() {
            return Err(format!("query {query} returned no hits"));
        }
        for result in &results {
            let path = result["filePath"].as_str().unwrap_or_default();
            if !planned.contains(path) {
                return Err(format!("query {query} returned unknown source {path}"));
            }
        }
        query_checks.push(json!({
            "query": query,
            "totalCount": page["totalCount"],
            "titles": results.iter().map(|result| result["title"].clone()).collect::<Vec<_>>(),
        }));
    }
    Ok(json!({
        "expectedBooks": corpus.books.len(),
        "indexedDocuments": documents,
        "indexedSourcePaths": paths.len(),
        "databaseLines": database_lines,
        "matchingTextFingerprints": text_books,
        "pdfBooksWithoutFingerprint": pdf_books,
        "baseBooks": corpus.books.iter().filter(|book| book.is_base).count(),
        "booksWithAuthors": corpus.books.iter().filter(|book| !book.authors.is_empty()).count(),
        "facetChecks": facet_checks(corpus, &engine)?,
        "queryChecks": query_checks,
    }))
}

/// The facet fixtures OtzariaCorpusAcceptanceRunner searches after reopening.
fn facet_checks(corpus: &Corpus, engine: &Engine) -> Result<Vec<Value>> {
    let find = |label: &str, matches: &dyn Fn(&Book) -> bool| {
        corpus
            .books
            .iter()
            .find(|book| matches(book))
            .ok_or_else(|| format!("the database has no {label} fixture"))
    };
    let base = find("base book", &|book| book.is_base)?;
    let author = find("author", &|book| !book.authors.is_empty())?;
    let category = find("category", &|book| corpus.topics(book) != "/")?;
    let first = find("book", &|_| true)?;
    let checks = [
        (base, "/base".to_owned()),
        (author, format!("/author/{}", corpus::sanitize_facet(&author.authors[0]))),
        (category, corpus.topics(category).to_owned()),
        (first, format!("/book/{}", first.id)),
    ];
    let mut report = Vec::new();
    for (book, facet) in checks {
        let query = sample_query(corpus, book)?;
        // Counting by book finds the fixture wherever it ranks in a broad facet.
        let counts = engine.book_counts(&query, &facet)?;
        let hits = counts["counts"][book.file_path()].as_u64().unwrap_or_default();
        let total = engine.search(&query, &facet, 10)?["totalCount"].as_u64().unwrap_or_default();
        if hits == 0 || total == 0 {
            return Err(format!("facet {facet}: query {query} misses book {}: {counts}", book.id));
        }
        report.push(json!({
            "facet": facet, "query": query, "book": book.id, "bookHits": hits, "totalCount": total,
        }));
    }
    Ok(report)
}

fn sample_query(corpus: &Corpus, book: &Book) -> Result<String> {
    for line in corpus.lines(book)?.iter().take(100) {
        for word in engine::split_query_words(&line.content)? {
            let marks = '\u{0591}'..='\u{05c7}';
            if word.chars().filter(|letter| !marks.contains(letter)).count() >= 3 {
                return Ok(word);
            }
        }
    }
    Err(format!("no searchable token in book {}", book.id))
}

fn write_json(path: &Path, value: &Value) -> Result<()> {
    let text = serde_json::to_string_pretty(value).map_err(|error| error.to_string())?;
    std::fs::write(path, text + "\n").map_err(|error| format!("{}: {error}", path.display()))
}

fn segment_count(index: &Path) -> Result<usize> {
    let text = std::fs::read_to_string(index.join("meta.json")).map_err(|error| error.to_string())?;
    let meta: Value = serde_json::from_str(&text).map_err(|error| error.to_string())?;
    Ok(meta["segments"].as_array().map_or(0, Vec::len))
}

fn directory_size(directory: &Path) -> Result<u64> {
    let mut total = 0;
    for entry in std::fs::read_dir(directory).map_err(|error| error.to_string())? {
        // Merges may delete segment files while this runs.
        if let Ok(metadata) = entry.map_err(|error| error.to_string())?.metadata() {
            total += metadata.len();
        }
    }
    Ok(total)
}
