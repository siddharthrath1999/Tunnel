//! Raw, generated bindings to Tunnel's LGPL-only FFmpeg build.
//! Use `tunnel-media` instead of calling these directly.

#![allow(
    non_upper_case_globals,
    non_camel_case_types,
    non_snake_case,
    dead_code,
    unnecessary_transmutes,
    clippy::all
)]

include!(concat!(env!("OUT_DIR"), "/bindings.rs"));
