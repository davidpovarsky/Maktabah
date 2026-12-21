//! Safe calls into the app's C/JSON bridge.

use crate::corpus::{self, Book, Corpus, Line};
use crate::Result;
use otzaria_search_engine_ios as bridge;
use serde::de::DeserializeOwned;
use serde_json::{json, Value};
use std::collections::HashMap;
use std::ffi::{c_char, CStr, CString};
use std::path::Path;

pub struct Engine {
    handle: *mut bridge::EngineHandle,
}

impl Drop for Engine {
    fn drop(&mut self) {
        bridge::otzaria_search_engine_free(self.handle);
    }
}

fn c_string(value: &str) -> Result<CString> {
    CString::new(value).map_err(|error| error.to_string())
}

/// Takes ownership of a bridge response and unwraps its envelope.
fn decode<T: DeserializeOwned>(raw: *mut c_char) -> Result<T> {
    if raw.is_null() {
        return Err("the bridge returned null".to_owned());
    }
    // SAFETY: the bridge returns NUL-terminated strings that stay valid until freed below.
    let parsed = serde_json::from_slice::<Value>(unsafe { CStr::from_ptr(raw) }.to_bytes());
    bridge::otzaria_search_engine_free_string(raw);
    let mut response = parsed.map_err(|error| error.to_string())?;
    if response["ok"] != true {
        return Err(response["error"].as_str().unwrap_or("unknown bridge error").to_owned());
    }
    serde_json::from_value(response["value"].take()).map_err(|error| error.to_string())
}

fn helper<T: DeserializeOwned>(request: Value) -> Result<T> {
    let request = c_string(&request.to_string())?;
    decode(bridge::otzaria_search_engine_helper_json(request.as_ptr()))
}

pub fn build_info() -> Result<Value> {
    decode(bridge::otzaria_search_engine_build_info())
}

pub fn compatibility(index: &Path) -> Result<Value> {
    let path = c_string(&index.to_string_lossy())?;
    decode(bridge::otzaria_search_engine_check_compatibility(path.as_ptr()))
}

pub fn split_query_words(text: &str) -> Result<Vec<String>> {
    helper(json!({ "operation": "splitQueryWords", "input": text }))
}

pub fn fingerprint(
    corpus: &Corpus,
    book: &Book,
    ordinal: usize,
    order: u32,
    text: &str,
) -> Result<u64> {
    helper(json!({
        "operation": "computeBookFingerprint",
        "input": text,
        "title": book.title,
        "topics": corpus.topics(book),
        "catalogueOrder": ordinal,
        "generationOrder": order,
        "extraFacets": book.extra_facets(),
    }))
}

impl Engine {
    pub fn open(index: &Path) -> Result<Self> {
        let path = c_string(&index.to_string_lossy())?;
        let mut error: *mut c_char = std::ptr::null_mut();
        let handle = bridge::otzaria_search_engine_new_with_error(path.as_ptr(), &mut error);
        if handle.is_null() {
            let mut message = "unknown initialization failure".to_owned();
            if !error.is_null() {
                // SAFETY: same ownership contract as `decode`.
                message = unsafe { CStr::from_ptr(error) }.to_string_lossy().into_owned();
                bridge::otzaria_search_engine_free_string(error);
            }
            return Err(format!("open {}: {message}", index.display()));
        }
        Ok(Self { handle })
    }

    pub fn set_bulk_indexing(&self, enabled: bool) -> Result<()> {
        decode::<Value>(bridge::otzaria_search_engine_set_bulk_indexing(self.handle, enabled))
            .map(drop)
    }

    pub fn command(&self, name: &str) -> Result<()> {
        let raw = match name {
            "commit" => bridge::otzaria_search_engine_commit(self.handle),
            "optimize" => bridge::otzaria_search_engine_optimize(self.handle),
            other => return Err(format!("unknown engine command {other}")),
        };
        decode::<Value>(raw).map(drop)
    }

    pub fn document_count(&self) -> Result<u64> {
        decode(bridge::otzaria_search_engine_document_count(self.handle))
    }

    pub fn indexed_file_paths(&self) -> Result<Vec<String>> {
        decode(bridge::otzaria_search_engine_indexed_file_paths(self.handle))
    }

    pub fn book_fingerprints(&self) -> Result<HashMap<String, u64>> {
        decode(bridge::otzaria_search_engine_book_fingerprints(self.handle))
    }

    pub fn add_book(
        &self,
        corpus: &Corpus,
        book: &Book,
        ordinal: usize,
        order: u32,
        lines: &[Line],
    ) -> Result<u32> {
        let mut request = json!({
            "title": book.title,
            "topics": corpus.topics(book),
            "filePath": book.file_path(),
            "catalogueOrder": ordinal,
            "generationOrder": order,
            "extraFacets": book.extra_facets(),
        });
        if book.is_pdf() {
            let pages = lines.iter().map(|line| {
                json!({
                    "reference": line.reference,
                    "text": line.content,
                    "pageIndex": line.index.clamp(0, i64::from(u32::MAX)),
                })
            });
            request["pages"] = pages.collect();
            let request = c_string(&request.to_string())?;
            let handle = self.handle;
            return decode(bridge::otzaria_search_engine_add_pdf_book_json(handle, request.as_ptr()));
        }
        request["text"] = Value::String(corpus::joined_text(lines));
        let request = c_string(&request.to_string())?;
        decode(bridge::otzaria_search_engine_add_text_book_json(self.handle, request.as_ptr()))
    }

    pub fn search(&self, query: &str, facet: &str, limit: u32) -> Result<Value> {
        let request = request(query, facet, limit)?;
        decode(bridge::otzaria_search_engine_search_json(self.handle, request.as_ptr()))
    }

    pub fn book_counts(&self, query: &str, facet: &str) -> Result<Value> {
        let request = request(query, facet, 1)?;
        decode(bridge::otzaria_search_engine_book_counts_json(self.handle, request.as_ptr()))
    }
}

fn request(query: &str, facet: &str, limit: u32) -> Result<CString> {
    let request = json!({ "query": query, "mode": "exact", "facets": [facet], "limit": limit });
    c_string(&request.to_string())
}
