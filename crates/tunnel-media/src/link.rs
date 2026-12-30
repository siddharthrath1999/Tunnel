//! Films at the end of a web link, or on an SFTP or FTP server. The app does the talking, with macOS's
//! own networking, ssh and curl: FFmpeg is built without any. It hands over its functions once, and the
//! read-ahead thread goes through them where it would read a file.

use std::ffi::{CString, c_char, c_int, c_void};
use std::io;
use std::path::Path;
use std::ptr;
use std::sync::OnceLock;

/// The app's side. Each returns a negative error number when something went wrong.
#[derive(Debug, Clone, Copy)]
pub struct LinkReader {
    /// Gives a handle to read the film with, and its size.
    pub open: unsafe extern "C" fn(*const c_char, *mut *mut c_void, *mut i64) -> c_int,
    /// Fills the whole buffer from this place in the film, and waits until it can: 0, or an error.
    /// Called from one thread at a time.
    pub read: unsafe extern "C" fn(*mut c_void, i64, *mut u8, i32) -> c_int,
    /// From any thread. The film jumped, so what's still coming for the old place needn't; or, for
    /// good, nobody reads it any more, and a read that's waiting returns at once.
    pub leave: unsafe extern "C" fn(*mut c_void, bool),
    pub close: unsafe extern "C" fn(*mut c_void),
}

static READER: OnceLock<LinkReader> = OnceLock::new();

/// Once, before the first link is opened; later calls change nothing.
pub fn set_reader(reader: LinkReader) {
    let _ = READER.set(reader);
}

pub(crate) fn is_link(path: &Path) -> bool {
    let bytes = path.as_os_str().as_encoded_bytes();
    [
        &b"https://"[..],
        b"http://",
        b"sftp://",
        b"ftp://",
        b"ftps://",
    ]
    .iter()
    .any(|kind| bytes.starts_with(kind))
}

/// The name FFmpeg is told: without the server, or whatever follows a question mark, which may be
/// somebody's key to the film.
pub(crate) fn file_name(path: &Path) -> &[u8] {
    let bytes = path.as_os_str().as_encoded_bytes();
    let end = bytes.iter().position(|b| b"?#".contains(b));
    let place = &bytes[..end.unwrap_or(bytes.len())];
    place.rsplit(|b| *b == b'/').next().unwrap_or(place)
}

/// A film at the end of a link, open.
pub(crate) struct Link {
    reader: LinkReader,
    film: *mut c_void,
    pub(crate) size: u64,
}

// SAFETY: the app's functions may be called from any thread, as `LinkReader` asks: `read` only from
// the read-ahead thread, `leave` from any, and `close` once both are done with it (Drop).
unsafe impl Send for Link {}
unsafe impl Sync for Link {}

impl Link {
    pub(crate) fn open(path: &Path) -> io::Result<Self> {
        let reader = *READER
            .get()
            .ok_or_else(|| io::Error::from(io::ErrorKind::Unsupported))?;
        let link = CString::new(path.as_os_str().as_encoded_bytes())?;
        let (mut film, mut size) = (ptr::null_mut(), 0);
        // SAFETY: both are valid to write to, and `link` outlives the call.
        let code = unsafe { (reader.open)(link.as_ptr(), &mut film, &mut size) };
        if code < 0 {
            return Err(io::Error::from_raw_os_error(-code));
        }
        let size = size.max(0) as u64;
        Ok(Self { reader, film, size })
    }

    pub(crate) fn read_exact_at(&self, out: &mut [u8], place: u64) -> io::Result<()> {
        // SAFETY: `out` has room for as many bytes as it says; the film is open until Drop.
        let code = unsafe {
            (self.reader.read)(self.film, place as i64, out.as_mut_ptr(), out.len() as i32)
        };
        match code {
            0.. => Ok(()),
            _ => Err(io::Error::from_raw_os_error(-code)),
        }
    }

    pub(crate) fn leave(&self, for_good: bool) {
        // SAFETY: the film is open until Drop.
        unsafe { (self.reader.leave)(self.film, for_good) };
    }
}

impl Drop for Link {
    fn drop(&mut self) {
        // SAFETY: opened by the same reader, and closed once.
        unsafe { (self.reader.close)(self.film) };
    }
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;
    use std::ffi::CStr;
    use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};

    /// How often the film's reader was told that the film jumped, and films still open.
    pub(crate) static JUMPS: AtomicUsize = AtomicUsize::new(0);
    pub(crate) static OPEN: AtomicUsize = AtomicUsize::new(0);
    pub(crate) const SIZE: i64 = 3_000_000;

    pub(crate) fn byte(place: i64) -> u8 {
        (place * 31 % 251) as u8
    }

    /// A pretend server: "https://pretend/film.mkv" is there, "…/stuck.mkv" never sends a byte.
    unsafe extern "C" fn open(
        link: *const c_char,
        film: *mut *mut c_void,
        size: *mut i64,
    ) -> c_int {
        let link = unsafe { CStr::from_ptr(link) }.to_bytes();
        if link.ends_with(b"gone.mkv") {
            return -2;
        }
        let given_up = Box::new((link.ends_with(b"stuck.mkv"), AtomicBool::new(false)));
        unsafe {
            *film = Box::into_raw(given_up).cast();
            *size = SIZE;
        }
        OPEN.fetch_add(1, Ordering::SeqCst);
        0
    }

    unsafe extern "C" fn read(film: *mut c_void, place: i64, out: *mut u8, count: i32) -> c_int {
        let (stuck, given_up) = unsafe { &*film.cast::<(bool, AtomicBool)>() };
        while *stuck && !given_up.load(Ordering::SeqCst) {
            std::thread::sleep(std::time::Duration::from_millis(5));
        }
        if *stuck {
            return -89;
        }
        assert!(place + i64::from(count) <= SIZE);
        let out = unsafe { std::slice::from_raw_parts_mut(out, count as usize) };
        (place..).zip(out).for_each(|(at, out)| *out = byte(at));
        0
    }

    unsafe extern "C" fn leave(film: *mut c_void, for_good: bool) {
        let (_, given_up) = unsafe { &*film.cast::<(bool, AtomicBool)>() };
        if for_good {
            given_up.store(true, Ordering::SeqCst);
        } else {
            JUMPS.fetch_add(1, Ordering::SeqCst);
        }
    }

    unsafe extern "C" fn close(film: *mut c_void) {
        drop(unsafe { Box::from_raw(film.cast::<(bool, AtomicBool)>()) });
        OPEN.fetch_sub(1, Ordering::SeqCst);
    }

    pub(crate) fn pretend() {
        set_reader(LinkReader {
            open,
            read,
            leave,
            close,
        });
    }

    #[test]
    fn tells_links_from_files() {
        assert!(is_link(Path::new("https://example.com/a.mkv")));
        assert!(is_link(Path::new("http://nas.local/a.mkv")));
        assert!(is_link(Path::new("sftp://anna@nas.local/a.mkv")));
        assert!(!is_link(Path::new("/Volumes/Films/https://a.mkv")));
        let name = |link| String::from_utf8_lossy(file_name(Path::new(link))).into_owned();
        assert_eq!(name("https://example.com/films/a.mkv?key=b/c"), "a.mkv");
        assert_eq!(name("https://example.com/a.mkv#t=10"), "a.mkv");
        assert_eq!(name("https://example.com/"), "");
    }
}
