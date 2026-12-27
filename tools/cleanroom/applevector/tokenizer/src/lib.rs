use std::{ffi::CStr, os::raw::c_char, panic::catch_unwind, ptr, slice};
use tokenizers::{Tokenizer, TruncationParams};

// Handles are created and destroyed by a single Swift encoder instance.
#[no_mangle]
pub unsafe extern "C" fn mq_tokenizer_open(path: *const c_char) -> *mut Tokenizer {
    catch_unwind(|| {
        let path = CStr::from_ptr(path).to_str().ok()?;
        let mut tokenizer = Tokenizer::from_file(path).ok()?;
        tokenizer.with_truncation(Some(TruncationParams { max_length: 512, ..Default::default() })).ok()?;
        Some(Box::into_raw(Box::new(tokenizer)))
    }).ok().flatten().unwrap_or(ptr::null_mut())
}

#[no_mangle]
pub unsafe extern "C" fn mq_encode(handle: *const Tokenizer, input: *const u8, length: usize,
                                   output: *mut i64, capacity: usize) -> usize {
    catch_unwind(std::panic::AssertUnwindSafe(|| {
        let text = std::str::from_utf8(slice::from_raw_parts(input,length)).ok()?;
        let encoding = handle.as_ref()?.encode(text, true).ok()?;
        let ids = encoding.get_ids();
        if ids.len() > capacity { return None; }
        for (target, &id) in slice::from_raw_parts_mut(output, capacity).iter_mut().zip(ids) {
            *target = id as i64;
        }
        Some(ids.len())
    })).ok().flatten().unwrap_or(0)
}

#[no_mangle]
pub unsafe extern "C" fn mq_tokenizer_close(handle: *mut Tokenizer) {
    if !handle.is_null() { drop(Box::from_raw(handle)); }
}
