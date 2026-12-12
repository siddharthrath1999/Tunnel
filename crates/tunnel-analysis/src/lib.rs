//! Audio analysis for Tunnel's signature features (prototype 7):
//!
//! - [`fingerprint`] and [`segment`] find the stretch of sound a season's
//!   episodes share: the intro near the start, the credits near the end.
//! - [`speech`] marks where people are talking, and [`align`] lines a
//!   downloaded subtitle up with that.
//!
//! Plain Rust with no dependencies. The methods follow published descriptions
//! (cited in each module); no code comes from GPL projects such as Intro
//! Skipper or alass.

pub mod align;
pub mod fft;
pub mod fingerprint;
pub mod segment;
pub mod speech;
