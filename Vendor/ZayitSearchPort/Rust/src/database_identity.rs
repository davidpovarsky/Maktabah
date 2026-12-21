use anyhow::{ensure, Context, Result};
use once_cell::sync::Lazy;
use parking_lot::Mutex;
use sha2::{Digest, Sha256};
use std::{
    fs::{self, File, Metadata},
    io::Read,
    path::{Path, PathBuf},
    time::SystemTime,
};

#[derive(Clone, Debug, PartialEq, Eq)]
struct Observation {
    bytes: u64,
    modified: SystemTime,
    #[cfg(unix)]
    identity_and_change: (u64, u64, i64, i64),
}
impl Observation {
    fn read(metadata: Metadata) -> Result<Self> {
        ensure!(metadata.is_file(), "Library database is not a regular file");
        #[cfg(unix)]
        use std::os::unix::fs::MetadataExt;
        Ok(Self {
            bytes: metadata.len(),
            modified: metadata.modified()?,
            #[cfg(unix)]
            identity_and_change: (
                metadata.dev(),
                metadata.ino(),
                metadata.ctime(),
                metadata.ctime_nsec(),
            ),
        })
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
struct CacheKey {
    canonical: PathBuf,
    observation: Observation,
    expected_sha256: String,
}

// Cache only completed matching hashes. A changed inode, write/change time,
// size, expected digest or resolved path is a distinct admission. No SQLite
// connection/engine is retained, and no cache mutex is held during hashing.
static VERIFIED: Lazy<Mutex<Vec<CacheKey>>> = Lazy::new(|| Mutex::new(Vec::new()));
const MAX_VERIFIED_SOURCES: usize = 8;

#[derive(Clone, Debug)]
pub(crate) struct AdmittedDatabase {
    requested: PathBuf,
    key: CacheKey,
    #[cfg(test)]
    was_cached: bool,
}
impl AdmittedDatabase {
    pub(crate) fn admit(path: &str, expected_sha256: &str, expected_bytes: u64) -> Result<Self> {
        ensure!(
            expected_bytes > 0
                && expected_sha256.len() == 64
                && expected_sha256.bytes().all(|c| c.is_ascii_hexdigit()),
            "Search index has invalid library identity; import an updated matching index"
        );
        let requested = PathBuf::from(path);
        let canonical = fs::canonicalize(&requested).context("resolve library database")?;
        let observation = Observation::read(fs::metadata(&canonical)?)?;
        ensure!(observation.bytes == expected_bytes,
            "Search index does not match this library database; select a matching database or index");
        let key = CacheKey {
            canonical,
            observation,
            expected_sha256: expected_sha256.to_ascii_lowercase(),
        };
        let admitted = Self {
            requested,
            key,
            #[cfg(test)]
            was_cached: false,
        };
        admitted.validate_observation()?;
        // Only Unix has the inode + change-time observation needed for this
        // immutable-file cache. Other platforms conservatively verify bytes.
        #[cfg(unix)]
        if VERIFIED.lock().iter().any(|key| key == &admitted.key) {
            admitted.validate_observation()?;
            #[cfg(test)]
            let admitted = Self {
                was_cached: true,
                ..admitted
            };
            return Ok(admitted);
        }
        let mut file = File::open(&admitted.key.canonical)?;
        ensure!(
            Observation::read(file.metadata()?)? == admitted.key.observation,
            "Library database changed during validation"
        );
        let actual = hash_open_file(&mut file)?;
        #[cfg(test)]
        tests::after_hash_observation();
        ensure!(
            Observation::read(file.metadata()?)? == admitted.key.observation,
            "Library database changed during validation"
        );
        admitted.validate_observation()?;
        ensure!(actual == admitted.key.expected_sha256,
            "Search index does not match this library database; select a matching database or index");
        #[cfg(unix)]
        {
            let mut cache = VERIFIED.lock();
            if !cache.contains(&admitted.key) {
                if cache.len() >= MAX_VERIFIED_SOURCES {
                    cache.remove(0);
                }
                cache.push(admitted.key.clone());
            }
        }
        Ok(admitted)
    }

    pub(crate) fn path(&self) -> &Path {
        &self.key.canonical
    }

    pub(crate) fn validate(&self) -> Result<()> {
        self.validate_observation()?;
        #[cfg(not(unix))]
        {
            let mut file = File::open(&self.key.canonical)?;
            ensure!(
                hash_open_file(&mut file)? == self.key.expected_sha256,
                "Library database changed after validation"
            );
            self.validate_observation()?;
        }
        Ok(())
    }

    fn validate_observation(&self) -> Result<()> {
        ensure!(
            fs::canonicalize(&self.requested)? == self.key.canonical,
            "Library database selection changed after validation"
        );
        ensure!(
            Observation::read(fs::metadata(&self.key.canonical)?)? == self.key.observation,
            "Library database changed after validation"
        );
        for base in [&self.requested, &self.key.canonical] {
            for suffix in ["-wal", "-journal"] {
                let mut sidecar = base.as_os_str().to_os_string();
                sidecar.push(suffix);
                match fs::metadata(PathBuf::from(sidecar)) {
                    Ok(metadata) => ensure!(metadata.len() == 0,
                        "Library database has a pending journal; close its writer before selecting it"),
                    Err(error) if error.kind() == std::io::ErrorKind::NotFound => {},
                    Err(error) => return Err(error.into()),
                }
            }
        }
        Ok(())
    }
}

fn hash_open_file(file: &mut File) -> Result<String> {
    let mut digest = Sha256::new();
    let mut buffer = vec![0u8; 1024 * 1024];
    loop {
        let count = file.read(&mut buffer)?;
        if count == 0 {
            break;
        }
        digest.update(&buffer[..count]);
    }
    Ok(format!("{:x}", digest.finalize()))
}

#[cfg(test)]
mod tests;
