use super::*;
use std::{cell::RefCell, io::Write};
use tempfile::TempDir;

static TEST_ORDER: Mutex<()> = Mutex::new(());
thread_local! {
    static AFTER_HASH: RefCell<Option<Box<dyn FnOnce()>>> = RefCell::new(None);
}
pub(super) fn after_hash_observation() {
    let action = AFTER_HASH.with(|slot| slot.borrow_mut().take());
    if let Some(action) = action {
        action();
    }
}
fn fixture(bytes: &[u8]) -> (TempDir, PathBuf, String) {
    let dir = TempDir::new().unwrap();
    let path = dir.path().join("library.db");
    fs::write(&path, bytes).unwrap();
    (dir, path, format!("{:x}", Sha256::digest(bytes)))
}
fn admit(path: &Path, expected: &str) -> Result<AdmittedDatabase> {
    AdmittedDatabase::admit(path.to_str().unwrap(), expected, fs::metadata(path)?.len())
}

#[test]
fn unchanged_verified_source_hits_cache_without_another_hash() {
    let _serial = TEST_ORDER.lock();
    let (_dir, path, expected) = fixture(b"original source");
    let first = admit(&path, &expected).unwrap();
    assert!(!first.was_cached);
    let second = admit(&path, &expected).unwrap();
    #[cfg(unix)]
    assert!(second.was_cached);
    second.validate().unwrap();
}

#[test]
fn same_size_wrong_source_is_rejected_and_never_admitted() {
    let _serial = TEST_ORDER.lock();
    let (_dir, path, _) = fixture(b"source two");
    let expected = format!("{:x}", Sha256::digest(b"source one"));
    assert!(admit(&path, &expected).is_err());
    assert!(admit(&path, &expected).is_err());
}

#[test]
fn same_inode_same_size_write_invalidates_admission_even_with_restored_mtime() {
    let _serial = TEST_ORDER.lock();
    let (_dir, path, expected) = fixture(b"source one");
    let source = admit(&path, &expected).unwrap();
    let mut file = fs::OpenOptions::new().write(true).open(&path).unwrap();
    file.write_all(b"source two").unwrap();
    file.sync_all().unwrap();
    file.set_modified(source.key.observation.modified).unwrap();
    #[cfg(unix)]
    {
        use std::os::unix::fs::MetadataExt;
        assert_eq!(
            file.metadata().unwrap().ino(),
            source.key.observation.identity_and_change.1
        );
    }
    assert_eq!(file.metadata().unwrap().len(), source.key.observation.bytes);
    assert_eq!(
        file.metadata().unwrap().modified().unwrap(),
        source.key.observation.modified
    );
    assert!(source.validate().is_err());
    assert!(admit(&path, &expected).is_err());
}

#[test]
fn replacing_same_path_with_another_inode_invalidates_live_source_and_cache() {
    let _serial = TEST_ORDER.lock();
    let (_dir, path, expected) = fixture(b"original source");
    let source = admit(&path, &expected).unwrap();
    let replacement = path.with_extension("replacement");
    fs::write(&replacement, b"original source").unwrap();
    fs::rename(&replacement, &path).unwrap();
    assert!(source.validate().is_err());
    let newly_verified = admit(&path, &expected).unwrap();
    assert!(!newly_verified.was_cached);
}

#[cfg(unix)]
#[test]
fn repointed_alias_cannot_change_the_source_of_a_live_engine() {
    let _serial = TEST_ORDER.lock();
    let (dir, path, expected) = fixture(b"original source");
    let other = dir.path().join("other.db");
    let alias = dir.path().join("selected.db");
    fs::write(&other, b"original source").unwrap();
    std::os::unix::fs::symlink(&path, &alias).unwrap();
    let source = admit(&alias, &expected).unwrap();
    fs::remove_file(&alias).unwrap();
    std::os::unix::fs::symlink(&other, &alias).unwrap();
    assert!(source.validate().is_err());
    let newly_verified = admit(&alias, &expected).unwrap();
    assert!(!newly_verified.was_cached);
}

#[test]
fn write_between_actual_hash_and_publication_is_rejected_without_cache_entry() {
    let _serial = TEST_ORDER.lock();
    let (_dir, path, expected) = fixture(b"source one");
    let changed = path.clone();
    AFTER_HASH.with(|slot| {
        *slot.borrow_mut() = Some(Box::new(move || {
            fs::write(&changed, b"source two").unwrap();
        }))
    });
    assert!(admit(&path, &expected).is_err());
    assert!(admit(&path, &expected).is_err());
    let current = format!("{:x}", Sha256::digest(b"source two"));
    let admitted = admit(&path, &current).unwrap();
    assert!(!admitted.was_cached);
}

#[test]
fn nonempty_journals_invalidate_even_a_previously_verified_source() {
    let _serial = TEST_ORDER.lock();
    let (_dir, path, expected) = fixture(b"original source");
    let source = admit(&path, &expected).unwrap();
    for suffix in ["-wal", "-journal"] {
        let sidecar = PathBuf::from(format!("{}{suffix}", path.display()));
        fs::write(&sidecar, b"pending bytes").unwrap();
        assert!(source.validate().is_err());
        assert!(admit(&path, &expected).is_err());
        fs::remove_file(sidecar).unwrap();
    }
    source.validate().unwrap();
}

#[test]
fn invalid_or_missing_declared_identity_is_rejected() {
    let _serial = TEST_ORDER.lock();
    let (_dir, path, expected) = fixture(b"original source");
    for invalid in ["", "123", &"g".repeat(64)] {
        assert!(admit(&path, invalid).is_err());
    }
    assert!(AdmittedDatabase::admit(path.to_str().unwrap(), &expected, 0).is_err());
    assert!(AdmittedDatabase::admit(path.to_str().unwrap(), &expected, 999).is_err());
}

#[cfg(unix)]
#[test]
fn bounded_cache_rechecks_evicted_verified_sources() {
    let _serial = TEST_ORDER.lock();
    VERIFIED.lock().clear();
    let mut fixtures = Vec::new();
    for _ in 0..=MAX_VERIFIED_SOURCES {
        let fixture = fixture(b"original source");
        assert!(!admit(&fixture.1, &fixture.2).unwrap().was_cached);
        fixtures.push(fixture);
    }
    assert_eq!(VERIFIED.lock().len(), MAX_VERIFIED_SOURCES);
    assert!(!admit(&fixtures[0].1, &fixtures[0].2).unwrap().was_cached);
}
