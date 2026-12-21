//! Catalogue plan and line decoding, mirroring OtzariaSearchIndexer.swift,
//! OtzariaBookSchemaCompatibility.swift and OtzariaLineContentDecoder.

use crate::Result;
use rusqlite::types::ValueRef;
use rusqlite::{Connection, OpenFlags, Row};
use std::collections::{HashMap, HashSet};
use std::path::Path;
use zstd::dict::DecoderDictionary;
use zstd::zstd_safe;

const MAX_LINE_BYTES: u64 = 16 * 1024 * 1024;

pub struct Book {
    pub id: i64,
    pub title: String,
    category_id: i64,
    pub total_lines: usize,
    order_index: i64,
    file_type: String,
    pub is_base: bool,
    pub estimated_bytes: u64,
    pub authors: Vec<String>,
}

pub struct Line {
    pub index: i64,
    pub content: String,
    pub reference: String,
}

pub struct Corpus {
    connection: Connection,
    dictionaries: HashMap<u32, DecoderDictionary<'static>>,
    lines_sql: String,
    category_paths: HashMap<i64, String>,
    pub books: Vec<Book>,
}

impl Book {
    pub fn file_path(&self) -> String {
        format!("otzaria-book:{}", self.id)
    }

    pub fn is_pdf(&self) -> bool {
        self.file_type.to_lowercase().contains("pdf")
    }

    pub fn extra_facets(&self) -> Vec<String> {
        let authors = self.authors.iter();
        let mut facets: Vec<String> =
            authors.map(|author| format!("/author/{}", sanitize_facet(author))).collect();
        if self.is_base {
            facets.push("/base".to_owned());
        }
        facets.push(format!("/book/{}", self.id));
        facets
    }
}

pub fn sanitize_facet(value: &str) -> String {
    value.replace('/', " ").trim().to_owned()
}

pub fn joined_text(lines: &[Line]) -> String {
    let contents: Vec<&str> = lines.iter().map(|line| line.content.as_str()).collect();
    contents.join("\n")
}

fn sql_error(error: rusqlite::Error) -> String {
    error.to_string()
}

/// Decodes like Foundation's `String(data:encoding: .utf8)`, which the app uses
/// for every value: invalid UTF-8 is `None` and one leading BOM is dropped.
fn decode_utf8(bytes: &[u8]) -> Option<String> {
    let text = std::str::from_utf8(bytes).ok()?;
    Some(text.strip_prefix('\u{feff}').unwrap_or(text).to_owned())
}

fn text(row: &Row, index: usize) -> rusqlite::Result<Option<String>> {
    Ok(match row.get_ref(index)? {
        ValueRef::Null => None,
        ValueRef::Text(bytes) | ValueRef::Blob(bytes) => decode_utf8(bytes),
        ValueRef::Integer(value) => Some(value.to_string()),
        ValueRef::Real(value) => Some(value.to_string()),
    })
}

fn columns(connection: &Connection, table: &str) -> Result<HashSet<String>> {
    let mut statement =
        connection.prepare(&format!("PRAGMA table_xinfo('{table}')")).map_err(sql_error)?;
    let names = statement.query_map([], |row| row.get::<_, String>(1)).map_err(sql_error)?;
    names.collect::<rusqlite::Result<_>>().map_err(sql_error)
}

impl Corpus {
    pub fn open(database: &Path) -> Result<Self> {
        let connection = Connection::open_with_flags(database, OpenFlags::SQLITE_OPEN_READ_ONLY)
            .map_err(|error| format!("open {}: {error}", database.display()))?;
        let split = !columns(&connection, "line_content")?.is_empty()
            && !columns(&connection, "line")?.contains("content");
        let (join, expression) = if split {
            ("LEFT JOIN line_content lc ON lc.id = l.id", "lc.content")
        } else {
            ("", "l.content")
        };
        let mut corpus = Self {
            dictionaries: load_dictionaries(&connection)?,
            lines_sql: format!(
                "SELECT l.lineIndex, {expression}, COALESCE(l.heRef, '')
                 FROM line l {join} WHERE l.bookId = ? ORDER BY l.lineIndex"
            ),
            category_paths: load_category_paths(&connection)?,
            books: Vec::new(),
            connection,
        };
        corpus.books = corpus.load_books(join, expression)?;
        if corpus.books.is_empty() {
            return Err("the database has no indexable books".to_owned());
        }
        Ok(corpus)
    }

    fn load_books(&self, join: &str, expression: &str) -> Result<Vec<Book>> {
        let mut authors = self.load_authors()?;
        let available = columns(&self.connection, "book")?;
        let (file_type, eligible) = if available.contains("fileType") {
            ("b.fileType", "COALESCE(b.fileType, '') NOT IN ('link', 'url')")
        } else {
            ("'txt'", "1 = 1")
        };
        let is_base = if available.contains("isBaseBook") { "b.isBaseBook" } else { "0" };
        let sql = format!(
            "SELECT b.id, b.title, COALESCE(b.categoryId, 0),
                    COALESCE((SELECT COUNT(*) FROM line lc WHERE lc.bookId = b.id),
                             COALESCE(b.totalLines, 0)),
                    COALESCE(b.orderIndex, b.id), COALESCE({file_type}, 'txt'),
                    COALESCE({is_base}, 0),
                    COALESCE((SELECT SUM(length(CAST({expression} AS BLOB)))
                              FROM line l {join} WHERE l.bookId = b.id), 0)
             FROM book b
             WHERE {eligible}
             ORDER BY COALESCE(b.categoryId, 0), COALESCE(b.orderIndex, b.id), b.title, b.id"
        );
        let mut statement = self.connection.prepare(&sql).map_err(sql_error)?;
        let rows = statement
            .query_map([], |row| {
                let id = row.get(0)?;
                Ok(Book {
                    id,
                    title: text(row, 1)?.unwrap_or_else(|| "Untitled".to_owned()),
                    category_id: row.get(2)?,
                    total_lines: row.get(3)?,
                    order_index: row.get(4)?,
                    file_type: text(row, 5)?.unwrap_or_else(|| "txt".to_owned()),
                    is_base: row.get::<_, i64>(6)? != 0,
                    estimated_bytes: row.get::<_, i64>(7)?.max(0) as u64,
                    authors: authors.remove(&id).unwrap_or_default(),
                })
            })
            .map_err(sql_error)?;
        rows.collect::<rusqlite::Result<_>>().map_err(sql_error)
    }

    fn load_authors(&self) -> Result<HashMap<i64, Vec<String>>> {
        let mut statement = self
            .connection
            .prepare(
                "SELECT ba.bookId, a.name FROM book_author ba JOIN author a ON a.id = ba.authorId
                 ORDER BY ba.bookId, a.name",
            )
            .map_err(sql_error)?;
        let rows = statement
            .query_map([], |row| Ok((row.get(0)?, text(row, 1)?.unwrap_or_default())))
            .map_err(sql_error)?;
        let mut authors: HashMap<i64, Vec<String>> = HashMap::new();
        for row in rows {
            let (book, name) = row.map_err(sql_error)?;
            if !name.is_empty() {
                authors.entry(book).or_default().push(name);
            }
        }
        Ok(authors)
    }

    pub fn topics(&self, book: &Book) -> &str {
        self.category_paths.get(&book.category_id).map_or("/", String::as_str)
    }

    pub fn lines(&self, book: &Book) -> Result<Vec<Line>> {
        let mut statement = self.connection.prepare_cached(&self.lines_sql).map_err(sql_error)?;
        let mut rows = statement.query([book.id]).map_err(sql_error)?;
        let mut lines = Vec::with_capacity(book.total_lines);
        while let Some(row) = rows.next().map_err(sql_error)? {
            let content = match row.get_ref(1).map_err(sql_error)? {
                ValueRef::Null => String::new(),
                ValueRef::Text(bytes) => decode_utf8(bytes).unwrap_or_default(),
                ValueRef::Blob(frame) => {
                    self.decode(frame).map_err(|error| format!("book {}: {error}", book.id))?
                }
                other => return Err(format!("unsupported line content {:?}", other.data_type())),
            };
            lines.push(Line {
                index: row.get(0).map_err(sql_error)?,
                content,
                reference: text(row, 2).map_err(sql_error)?.unwrap_or_default(),
            });
        }
        Ok(lines)
    }

    fn decode(&self, frame: &[u8]) -> Result<String> {
        let size = zstd_safe::get_frame_content_size(frame)
            .ok()
            .flatten()
            .filter(|size| *size <= MAX_LINE_BYTES)
            .ok_or("invalid zstd frame size")? as usize;
        let id = zstd_safe::get_dict_id_from_frame(frame).map_or(0, |id| id.get());
        let dictionary = self
            .dictionaries
            .get(&id)
            .ok_or_else(|| format!("zstd dictionary {id} is missing"))?;
        let output = zstd::bulk::Decompressor::with_prepared_dictionary(dictionary)
            .and_then(|mut decoder| decoder.decompress(frame, size))
            .map_err(|error| error.to_string())?;
        if output.len() != size {
            return Err("zstd frame decoded to an unexpected size".to_owned());
        }
        decode_utf8(&output).ok_or_else(|| "line content is not valid UTF-8".to_owned())
    }

    /// The hash the app records in `otzaria_search_identity.json`.
    pub fn catalogue_hash(&self) -> String {
        let mut hash: u64 = 1469598103934665603;
        for (ordinal, book) in self.books.iter().enumerate() {
            let fields = [
                ordinal.to_string(),
                book.id.to_string(),
                book.title.clone(),
                book.category_id.to_string(),
                book.order_index.to_string(),
                book.total_lines.to_string(),
                book.estimated_bytes.to_string(),
                book.file_type.clone(),
                book.is_base.to_string(),
                book.authors.join("\u{1d}"),
            ];
            for byte in (fields.join("\u{1f}") + "\u{1e}").bytes() {
                hash = (hash ^ u64::from(byte)).wrapping_mul(1099511628211);
            }
        }
        format!("{hash:x}")
    }
}

fn load_dictionaries(connection: &Connection) -> Result<HashMap<u32, DecoderDictionary<'static>>> {
    let mut dictionaries = HashMap::new();
    if columns(connection, "zstd_dict")?.is_empty() {
        return Ok(dictionaries);
    }
    let mut statement = connection.prepare("SELECT dict FROM zstd_dict").map_err(sql_error)?;
    let rows = statement.query_map([], |row| row.get::<_, Vec<u8>>(0)).map_err(sql_error)?;
    for row in rows {
        let bytes = row.map_err(sql_error)?;
        let id = zstd_safe::get_dict_id_from_dict(&bytes).map_or(0, |id| id.get());
        dictionaries.insert(id, DecoderDictionary::copy(&bytes));
    }
    Ok(dictionaries)
}

type Categories = HashMap<i64, (Option<i64>, String)>;

fn load_category_paths(connection: &Connection) -> Result<HashMap<i64, String>> {
    let mut statement =
        connection.prepare("SELECT id, parentId, title FROM category").map_err(sql_error)?;
    let rows = statement
        .query_map([], |row| Ok((row.get(0)?, (row.get(1)?, text(row, 2)?.unwrap_or_default()))))
        .map_err(sql_error)?;
    let categories: Categories = rows.collect::<rusqlite::Result<_>>().map_err(sql_error)?;
    let mut paths = HashMap::new();
    for id in categories.keys() {
        category_path(*id, &categories, &mut paths, &mut Vec::new());
    }
    Ok(paths)
}

fn category_path(
    id: i64,
    categories: &Categories,
    paths: &mut HashMap<i64, String>,
    descendants: &mut Vec<i64>,
) -> String {
    if let Some(path) = paths.get(&id) {
        return path.clone();
    }
    let Some((parent, title)) = categories.get(&id).filter(|_| !descendants.contains(&id)) else {
        return "/".to_owned();
    };
    descendants.push(id);
    let parent = parent.map(|parent| category_path(parent, categories, paths, descendants));
    descendants.pop();
    let mut path = format!("{}/{}", parent.unwrap_or_default(), sanitize_facet(title));
    while path.contains("//") {
        path = path.replace("//", "/");
    }
    paths.insert(id, path.clone());
    path
}

#[cfg(test)]
mod tests {
    use super::decode_utf8;

    #[test]
    fn decodes_text_like_the_app() {
        assert_eq!(decode_utf8("\u{feff}א".as_bytes()).as_deref(), Some("א"));
        assert_eq!(decode_utf8("א\u{feff}ב".as_bytes()).as_deref(), Some("א\u{feff}ב"));
        assert_eq!(decode_utf8(&[0xff]), None);
    }
}
