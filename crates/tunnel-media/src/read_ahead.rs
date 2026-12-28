//! Reads a film ahead of the player on a thread of its own, for files on a network drive and films
//! at the end of a web link: Wi-Fi
//! pauses for a second or three all the time, and the film must not. FFmpeg reads from memory
//! what's there already, and only waits for what isn't. A read that fails is tried again, on the
//! file opened anew, for as long as the film is open: a drive that comes back carries on.

use std::collections::BTreeMap;
use std::ffi::{c_int, c_void};
use std::fs::File;
use std::io;
use std::os::unix::fs::FileExt;
use std::path::{Path, PathBuf};
use std::ptr;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Condvar, Mutex, MutexGuard, PoisonError};
use std::thread;
use std::time::{Duration, Instant};

use tunnel_ffmpeg_sys as ff;

use crate::link::{self, Link};
use crate::{AVERROR_EOF, Error};

/// Read at a time: big enough for a network drive to be quick, small enough that a jump doesn't
/// wait long for the last read to end.
const PIECE: u64 = 512 * 1024;
/// Kept behind the player, for short jumps back and formats that read here and there.
const BEHIND: u64 = 32;
/// How long FFmpeg waits for bytes that aren't here before it's told they can't be read. Opening a
/// film has to have them, and a drive that was asleep takes its time; once it's open the player
/// would rather know at once, show that it's waiting, and ask again when they're here.
pub(crate) const PATIENCE_OPENING: Duration = Duration::from_secs(25);
const PATIENCE: Duration = Duration::from_millis(500);
/// Between two tries at a read that fails.
const REST: Duration = Duration::from_millis(500);

/// The speed is only measured once this much has come without a break, or for this long: the first of it
/// may have waited on this Mac already.
const WARM_UP: (u64, Duration) = (8 * 1024 * 1024, Duration::from_secs(3));

/// A place counts as one the film is read from for this long after its last read.
const LIVE: Duration = Duration::from_secs(5);
/// Some films keep their picture and their sound far apart, and are read here and there in turn.
const MOST_PLACES: usize = 4;

/// Where the film comes from.
enum Source {
    File(File),
    Link(Arc<Link>),
}

impl Source {
    fn read_exact_at(&self, out: &mut [u8], place: u64) -> io::Result<()> {
        match self {
            Self::File(file) => file.read_exact_at(out, place),
            Self::Link(link) => link.read_exact_at(out, place),
        }
    }
}

/// Where the player reads: the piece it was at, and when.
struct Place {
    at: u64,
    used: Instant,
    /// The film has jumped since: this place counts only until it's read somewhere else.
    left: bool,
}

/// What's been read, and what the player needs next.
struct State {
    /// By place in the file, in pieces; the last one of the file may be short.
    pieces: BTreeMap<u64, Arc<Vec<u8>>>,
    /// The latest first; never empty.
    places: Vec<Place>,
    closed: bool,
    /// The last read failed, and nothing has come since.
    failing: bool,
    /// The player was told that bytes can't be read, and hasn't started again since.
    gave_up: bool,
    /// How much was read while the speed was measured, and how long that took.
    measured: (u64, Duration),
}

impl State {
    /// The player is at this piece now.
    fn touch(&mut self, index: u64) {
        let used = Instant::now();
        let same = (self.places.iter()).position(|p| (p.at..=p.at + 2).contains(&index));
        if let Some(same) = same {
            self.places.remove(same);
        }
        self.places.insert(
            0,
            Place {
                at: index,
                used,
                left: false,
            },
        );
        self.places.truncate(MOST_PLACES);
    }

    /// The pieces the player is at: the latest place, and others it still goes back to.
    fn live(&self) -> Vec<u64> {
        let later = self.places.iter().skip(1);
        let later = later.filter(|p| !p.left && p.used.elapsed() < LIVE);
        (self.places.iter().take(1).chain(later))
            .map(|p| p.at)
            .collect()
    }

    /// How many pieces are there without a gap from this one on.
    fn run_from(&self, index: u64) -> u64 {
        (index..)
            .take_while(|i| self.pieces.contains_key(i))
            .count() as u64
    }
}

struct Shared {
    path: PathBuf,
    /// Set for a film at the end of a link.
    link: Option<Arc<Link>>,
    size: u64,
    /// How far ahead to read, in pieces.
    ahead: AtomicU64,
    /// The film is still being opened.
    opening: AtomicBool,
    /// How long opening it may take while its reads don't fail: a cloud service may bring down a
    /// good part of a film before it hands over the first byte.
    patience: Duration,
    state: Mutex<State>,
    changed: Condvar,
}

impl Shared {
    fn lock(&self) -> MutexGuard<'_, State> {
        self.state.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn pieces_in_file(&self) -> u64 {
        self.size.div_ceil(PIECE)
    }

    /// How far ahead of each of so many places to read.
    fn share(&self, places: usize) -> u64 {
        (self.ahead.load(Ordering::Relaxed) / places.max(1) as u64).max(2)
    }

    /// The next piece to read: the first one missing ahead of the player, soonest needed first.
    fn missing(&self, state: &State) -> Option<u64> {
        let live = state.live();
        let share = self.share(live.len());
        let next = live.iter().filter_map(|&at| {
            let run = state.run_from(at);
            (run < share && at + run < self.pieces_in_file()).then_some((run, at + run))
        });
        next.min().map(|(_, index)| index)
    }

    fn read_piece(&self, source: &Source, index: u64) -> io::Result<Vec<u8>> {
        let start = index * PIECE;
        let mut bytes = vec![0; PIECE.min(self.size - start) as usize];
        source.read_exact_at(&mut bytes, start)?;
        Ok(bytes)
    }

    /// The thread: reads what's missing until the film is closed.
    fn run(&self, mut source: Source) {
        // Read since there was last nothing to read, and how long that took.
        let mut in_a_row = (0, Duration::ZERO);
        loop {
            let index = {
                let mut state = self.lock();
                loop {
                    if state.closed {
                        return;
                    }
                    if let Some(index) = self.missing(&state) {
                        break index;
                    }
                    in_a_row = (0, Duration::ZERO);
                    state = (self.changed.wait(state)).unwrap_or_else(PoisonError::into_inner);
                }
            };
            let began = Instant::now();
            match self.read_piece(&source, index) {
                Ok(bytes) => {
                    let mut state = self.lock();
                    state.failing = false;
                    let (size, time) = (bytes.len() as u64, began.elapsed());
                    if in_a_row.0 >= WARM_UP.0 || in_a_row.1 >= WARM_UP.1 {
                        state.measured.0 += size;
                        state.measured.1 += time;
                    }
                    in_a_row.0 += size;
                    in_a_row.1 += time;
                    state.pieces.insert(index, Arc::new(bytes));
                    self.tidy(&mut state);
                    self.changed.notify_all();
                }
                Err(_) => {
                    let mut state = self.lock();
                    if state.closed {
                        return;
                    }
                    state.failing = true;
                    in_a_row = (0, Duration::ZERO);
                    self.changed.notify_all();
                    // (Closing wakes it at once.)
                    let rest = self.changed.wait_timeout_while(state, REST, |s| !s.closed);
                    drop(rest);
                    // A drive that went and came back has forgotten the open file. (A link's
                    // reader asks its server anew by itself.)
                    if let Source::File(file) = &mut source
                        && let Ok(again) = File::open(&self.path)
                        && again.metadata().is_ok_and(|m| m.len() == self.size)
                    {
                        *file = again;
                    }
                }
            }
        }
    }

    /// Drops the pieces furthest from the player once there are more than the film should take.
    fn tidy(&self, state: &mut State) {
        let most = self.ahead.load(Ordering::Relaxed) + BEHIND;
        let live = state.live();
        let share = self.share(live.len());
        // Those behind a place are let go sooner than those ahead of it.
        let far = |index: u64| {
            let from = live.iter().map(|&at| match index.checked_sub(at) {
                Some(ahead) => ahead * BEHIND,
                None => (at - index) * share,
            });
            from.min().unwrap_or(0)
        };
        while state.pieces.len() as u64 > most {
            let Some(furthest) = state.pieces.keys().copied().max_by_key(|&i| far(i)) else {
                return;
            };
            state.pieces.remove(&furthest);
        }
    }
}

/// How much of the file is in memory from where the player is on.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Buffered {
    pub bytes: u64,
    /// Everything up to the file's end is there.
    pub to_the_end: bool,
    /// The drive isn't giving anything at the moment: the last read failed.
    pub failing: bool,
    /// Bytes the film needed couldn't be read, so what was read last isn't its end: seek, and
    /// read on.
    pub gave_up: bool,
    pub file_size: u64,
    /// How fast it comes in: so many bytes in so long, while the reader had nothing to wait for but
    /// the drive.
    pub measured_bytes: u64,
    pub measured_time: Duration,
}

/// The reader FFmpeg is given in place of the file.
pub(crate) struct ReadAhead {
    shared: Arc<Shared>,
    position: u64,
}

impl ReadAhead {
    /// `ahead`: how many bytes to keep read ahead of the player. `patience`: how long opening may
    /// wait for bytes that don't come, though nothing fails.
    pub(crate) fn open(path: &Path, ahead: u64, patience: Duration) -> io::Result<Self> {
        let (source, link, size) = if link::is_link(path) {
            let link = Arc::new(Link::open(path)?);
            let size = link.size;
            (Source::Link(Arc::clone(&link)), Some(link), size)
        } else {
            let file = File::open(path)?;
            let size = file.metadata()?.len();
            (Source::File(file), None, size)
        };
        let shared = Arc::new(Shared {
            path: path.to_owned(),
            link,
            size,
            ahead: AtomicU64::new(ahead.div_ceil(PIECE).max(2)),
            opening: AtomicBool::new(true),
            patience,
            state: Mutex::new(State {
                pieces: BTreeMap::new(),
                places: vec![Place {
                    at: 0,
                    used: Instant::now(),
                    left: false,
                }],
                closed: false,
                failing: false,
                gave_up: false,
                measured: (0, Duration::ZERO),
            }),
            changed: Condvar::new(),
        });
        let reading = Arc::clone(&shared);
        // Never waited for: a read on a drive that has stopped answering can take minutes to give up.
        thread::Builder::new()
            .name("tunnel-read-ahead".into())
            .spawn(move || reading.run(source))?;
        Ok(Self {
            shared,
            position: 0,
        })
    }

    pub(crate) fn set_ahead(&self, bytes: u64) {
        let pieces = bytes.div_ceil(PIECE).max(2);
        self.shared.ahead.store(pieces, Ordering::Relaxed);
        self.shared.changed.notify_all();
    }

    /// Says whether bytes couldn't be read, also after the reader is gone.
    pub(crate) fn given_up(&self) -> impl Fn() -> bool + use<> {
        let shared = Arc::clone(&self.shared);
        move || shared.lock().gave_up
    }

    /// The film is open: from now on it waits only a moment for what isn't here.
    pub(crate) fn opened(&self) {
        self.shared.opening.store(false, Ordering::Relaxed);
    }

    pub(crate) fn buffered(&self) -> Buffered {
        let state = self.shared.lock();
        let size = self.shared.size;
        let here = self.position / PIECE;
        // (Where it's read from in turn, the place with the least ahead counts.)
        let others = state.live().into_iter().filter(|at| at.abs_diff(here) > 2);
        let others = others.map(|at| at * PIECE);
        let ahead = std::iter::once(self.position).chain(others).map(|from| {
            let piece = from / PIECE;
            let there = ((piece + state.run_from(piece)) * PIECE).min(size);
            (there.saturating_sub(from), there >= size)
        });
        let ahead: Vec<_> = ahead.collect();
        let to_the_end = ahead.iter().all(|(_, end)| *end);
        let least = (ahead.iter()).filter(|(_, end)| to_the_end || !end);
        Buffered {
            bytes: least.map(|(bytes, _)| *bytes).min().unwrap_or(0),
            to_the_end,
            failing: state.failing,
            gave_up: state.gave_up,
            file_size: size,
            measured_bytes: state.measured.0,
            measured_time: state.measured.1,
        }
    }

    /// The film is read from a new place: what couldn't be read before no longer matters. Says
    /// whether something couldn't.
    pub(crate) fn start_again(&self) -> bool {
        if let Some(link) = &self.shared.link {
            link.leave(false);
        }
        let mut state = self.shared.lock();
        state.places.iter_mut().for_each(|p| p.left = true);
        std::mem::take(&mut state.gave_up)
    }

    /// The bytes at the player's place: what's in memory, or as soon as it is. 0 at the file's end.
    fn read(&mut self, out: &mut [u8]) -> Result<usize, i32> {
        if self.position >= self.shared.size || out.is_empty() {
            return Ok(0);
        }
        let index = self.position / PIECE;
        let mut state = self.shared.lock();
        state.touch(index);
        self.shared.changed.notify_all();
        let asked = Instant::now();
        let opening = self.shared.opening.load(Ordering::Relaxed);
        let piece = loop {
            if let Some(piece) = state.pieces.get(&index) {
                break Arc::clone(piece);
            }
            let patience = match (opening, state.failing) {
                (true, true) => PATIENCE_OPENING.min(self.shared.patience),
                (true, false) => self.shared.patience,
                (false, _) => PATIENCE,
            };
            let Some(left) = patience.checked_sub(asked.elapsed()) else {
                state.gave_up = true;
                return Err(TIMED_OUT);
            };
            // (Whether reads fail is looked at again now and then.)
            let woken = (self.shared.changed).wait_timeout(state, left.min(PATIENCE_OPENING));
            state = woken.unwrap_or_else(PoisonError::into_inner).0;
        };
        drop(state);
        let from = (self.position - index * PIECE) as usize;
        let count = out.len().min(piece.len().saturating_sub(from));
        out[..count].copy_from_slice(&piece[from..from + count]);
        self.position += count as u64;
        Ok(count)
    }

    fn seek(&mut self, offset: i64, whence: c_int) -> i64 {
        /// FFmpeg asks for the file's size with this.
        const AVSEEK_SIZE: c_int = 0x10000;
        const AVSEEK_FORCE: c_int = 0x20000;
        let base = match whence & !AVSEEK_FORCE {
            0 => 0,
            1 => self.position as i64,
            2 => self.shared.size as i64,
            AVSEEK_SIZE => return self.shared.size as i64,
            _ => return -1,
        };
        let Some(place) = base.checked_add(offset).filter(|p| *p >= 0) else {
            return -1;
        };
        self.position = place as u64;
        if self.position < self.shared.size {
            self.shared.lock().touch(self.position / PIECE);
            self.shared.changed.notify_all();
        }
        place
    }
}

impl Drop for ReadAhead {
    fn drop(&mut self) {
        self.shared.lock().closed = true;
        self.shared.changed.notify_all();
        if let Some(link) = &self.shared.link {
            link.leave(true);
        }
    }
}

/// FFmpeg's code for a read that took too long: `-ETIMEDOUT`.
pub(crate) const TIMED_OUT: i32 = -60;

/// FFmpeg's side of a [`ReadAhead`]: the reading it's given in place of opening the file itself.
pub(crate) struct AheadInput {
    pb: *mut ff::AVIOContext,
    reader: *mut ReadAhead,
}

impl AheadInput {
    pub(crate) fn new(reader: ReadAhead) -> Result<Self, Error> {
        const BUFFER: usize = 64 * 1024;
        let reader = Box::into_raw(Box::new(reader));
        // SAFETY: the buffer is FFmpeg's from here on; `reader` outlives `pb` (see Drop).
        let pb = unsafe {
            let buffer = ff::av_malloc(BUFFER).cast::<u8>();
            if buffer.is_null() {
                ptr::null_mut()
            } else {
                ff::avio_alloc_context(
                    buffer,
                    BUFFER as c_int,
                    0,
                    reader.cast(),
                    Some(read_bytes),
                    None,
                    Some(move_to),
                )
            }
        };
        if pb.is_null() {
            // SAFETY: made by Box::into_raw just above, and given to nobody.
            drop(unsafe { Box::from_raw(reader) });
            return Err(Error::other("out of memory"));
        }
        Ok(Self { pb, reader })
    }

    pub(crate) fn context(&self) -> *mut ff::AVIOContext {
        self.pb
    }

    pub(crate) fn reader(&self) -> &ReadAhead {
        // SAFETY: valid until Drop, and FFmpeg only uses it inside calls on the demuxer that owns this.
        unsafe { &*self.reader }
    }
}

impl Drop for AheadInput {
    fn drop(&mut self) {
        // SAFETY: FFmpeg's demuxer is closed by now (it never frees input it was given), and both
        // are freed once. The buffer may have been replaced by FFmpeg, so it's read from `pb`.
        unsafe {
            ff::av_freep((&raw mut (*self.pb).buffer).cast());
            ff::avio_context_free(&mut self.pb);
            drop(Box::from_raw(self.reader));
        }
    }
}

/// # Safety
/// Called by FFmpeg with the reader given to `avio_alloc_context` and room for `size` bytes.
unsafe extern "C" fn read_bytes(reader: *mut c_void, out: *mut u8, size: c_int) -> c_int {
    // SAFETY: as above; nothing else uses the reader during the call.
    let (reader, out) = unsafe {
        let out = std::slice::from_raw_parts_mut(out, size.max(0) as usize);
        (&mut *reader.cast::<ReadAhead>(), out)
    };
    match reader.read(out) {
        Ok(0) => AVERROR_EOF,
        Ok(count) => count as c_int,
        Err(code) => code,
    }
}

/// # Safety
/// Called by FFmpeg with the reader given to `avio_alloc_context`.
unsafe extern "C" fn move_to(reader: *mut c_void, offset: i64, whence: c_int) -> i64 {
    // SAFETY: as above.
    unsafe { &mut *reader.cast::<ReadAhead>() }.seek(offset, whence)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn film(bytes: usize) -> (PathBuf, Vec<u8>) {
        let what: Vec<u8> = (0..bytes).map(|i| (i * 31 % 251) as u8).collect();
        let path =
            std::env::temp_dir().join(format!("tunnel-ahead-{}-{bytes}", std::process::id()));
        std::fs::write(&path, &what).unwrap();
        (path, what)
    }

    /// Whatever the player asks for, in any order, is what's in the file.
    #[test]
    fn reads_what_the_file_holds() {
        let (path, what) = film(5 * PIECE as usize + 1234);
        let mut reader = ReadAhead::open(&path, 3 * PIECE, PATIENCE_OPENING).unwrap();
        let mut out = vec![0; 100_000];
        for place in [
            0,
            5 * PIECE as usize,
            700_000,
            10,
            what.len() - 7,
            what.len(),
        ] {
            assert_eq!(reader.seek(place as i64, 0), place as i64);
            let mut got = Vec::new();
            while got.len() < 300_000 {
                match reader.read(&mut out).unwrap() {
                    0 => break,
                    count => got.extend_from_slice(&out[..count]),
                }
            }
            assert_eq!(got, what[place..(place + got.len()).min(what.len())]);
            assert!(got.len() >= 300_000 || place + got.len() == what.len());
        }
        assert_eq!(reader.seek(0, 0x10000), what.len() as i64);
        std::fs::remove_file(path).unwrap();
    }

    /// A film at the end of a link is read the same way, told when the player jumps, and let go of
    /// even while a read is waiting for its server.
    #[test]
    fn reads_a_link() {
        use crate::link::tests::{JUMPS, OPEN, SIZE, byte, pretend};
        pretend();
        let open = |link| ReadAhead::open(Path::new(link), 2 * PIECE, Duration::from_millis(200));
        assert!(open("https://pretend/gone.mkv").is_err());
        let mut film = open("https://pretend/film.mkv?key=1").unwrap();
        let mut stuck = open("https://pretend/stuck.mkv").unwrap();
        let mut out = [0; 1000];
        for place in [0, 2_900_000, 1_000_000] {
            film.start_again();
            film.seek(place, 0);
            assert_eq!(film.read(&mut out), Ok(1000));
            assert!((place..).zip(out).all(|(at, got)| got == byte(at)));
        }
        assert_eq!(film.seek(0, 0x10000), SIZE);
        assert_eq!(JUMPS.load(Ordering::SeqCst), 3);
        assert_eq!(stuck.read(&mut out), Err(TIMED_OUT));
        drop((film, stuck));
        let soon = Instant::now() + Duration::from_secs(5);
        while OPEN.load(Ordering::SeqCst) > 0 && Instant::now() < soon {
            thread::sleep(Duration::from_millis(5));
        }
        assert_eq!(OPEN.load(Ordering::SeqCst), 0);
    }

    /// It keeps reading while the player doesn't ask, as far as it's told to and no further.
    #[test]
    fn reads_ahead_and_stops() {
        let (path, what) = film(100 * PIECE as usize);
        let mut reader = ReadAhead::open(&path, 4 * PIECE, PATIENCE_OPENING).unwrap();
        reader.read(&mut [0; 16]).unwrap();
        let soon = Instant::now() + Duration::from_secs(5);
        while reader.buffered().bytes < 4 * PIECE - 16 && Instant::now() < soon {
            thread::sleep(Duration::from_millis(5));
        }
        thread::sleep(Duration::from_millis(50));
        let there = reader.buffered();
        assert_eq!((there.bytes, there.to_the_end), (4 * PIECE - 16, false));
        reader.start_again();
        reader.seek(what.len() as i64 - 100, 0);
        reader.read(&mut [0; 16]).unwrap();
        assert!(reader.buffered().to_the_end);
        // The film never sits in memory whole.
        assert!(reader.shared.lock().pieces.len() as u64 <= 4 + BEHIND);
        std::fs::remove_file(path).unwrap();
    }

    /// Picture and sound far apart in the file, read in turn: both stay read ahead.
    #[test]
    fn reads_ahead_in_two_places() {
        let (path, _) = film(90 * PIECE as usize);
        let mut reader = ReadAhead::open(&path, 16 * PIECE, PATIENCE_OPENING).unwrap();
        let far = 60 * PIECE as i64;
        for step in 0..40 {
            for from in [0, far] {
                reader.seek(from + step * 1000, 0);
                reader.read(&mut [0; 500]).unwrap();
                thread::sleep(Duration::from_millis(2));
            }
        }
        // (Half of 16 pieces for each, less the one being read.)
        assert!(reader.buffered().bytes >= 7 * PIECE);
        std::fs::remove_file(path).unwrap();
    }

    /// The file can't be read for a while: the reader says so, and carries on by itself.
    #[test]
    fn carries_on_when_the_file_is_back() {
        let (path, what) = film(3 * PIECE as usize);
        let away = path.with_extension("away");
        let mut reader = ReadAhead::open(&path, 2 * PIECE, PATIENCE_OPENING).unwrap();
        reader.read(&mut [0; 16]).unwrap();
        // Cut short, it reads as a drive that fails partway.
        std::fs::copy(&path, &away).unwrap();
        File::options()
            .write(true)
            .open(&path)
            .unwrap()
            .set_len(PIECE)
            .unwrap();
        let last = 2 * PIECE;
        reader.seek(last as i64, 0);
        thread::sleep(Duration::from_millis(100));
        assert!(reader.buffered().failing && !reader.buffered().gave_up);
        std::fs::rename(&away, &path).unwrap();
        let mut out = [0; 16];
        reader.read(&mut out).unwrap();
        assert_eq!(out, what[last as usize..last as usize + 16]);
        assert!(!reader.buffered().failing);
        std::fs::remove_file(path).unwrap();
    }

    /// Once the film is open, bytes that don't come are given up on in a moment, and read all the
    /// same: asked for again, they're here.
    #[test]
    fn gives_up_soon_and_reads_on() {
        let (path, what) = film(4 * PIECE as usize + 1);
        let away = path.with_extension("whole");
        std::fs::copy(&path, &away).unwrap();
        let mut reader = ReadAhead::open(&path, 2 * PIECE, PATIENCE_OPENING).unwrap();
        reader.opened();
        (File::options().write(true).open(&path).unwrap())
            .set_len(PIECE)
            .unwrap();
        let place = 3 * PIECE;
        reader.seek(place as i64, 0);
        let asked = Instant::now();
        assert_eq!(reader.read(&mut [0; 16]), Err(TIMED_OUT));
        assert!(asked.elapsed() < Duration::from_secs(2) && reader.buffered().gave_up);
        std::fs::rename(&away, &path).unwrap();
        let soon = Instant::now() + Duration::from_secs(5);
        while !reader.buffered().to_the_end && Instant::now() < soon {
            thread::sleep(Duration::from_millis(5));
        }
        assert!(reader.start_again() && !reader.buffered().gave_up);
        let mut out = [0; 16];
        reader.read(&mut out).unwrap();
        assert_eq!(out, what[place as usize..place as usize + 16]);
        std::fs::remove_file(path).unwrap();
    }
}
