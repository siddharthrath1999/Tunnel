//! Generates bindings for the parts of FFmpeg Tunnel uses and links the
//! static libraries built by `scripts/build-ffmpeg.sh`.

use std::env;
use std::path::PathBuf;

const XCODE_LIBCLANG: &str =
    "/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/lib";

fn main() {
    let manifest = PathBuf::from(env::var("CARGO_MANIFEST_DIR").unwrap());
    let ffmpeg = env::var("TUNNEL_FFMPEG_DIR")
        .map(PathBuf::from)
        .unwrap_or_else(|_| manifest.join("../../third_party/ffmpeg"));
    let include = ffmpeg.join("include");
    let lib = ffmpeg.join("lib");

    if !include.join("libavformat/avformat.h").exists() {
        panic!(
            "FFmpeg not found in {}. Run scripts/build-ffmpeg.sh first.",
            ffmpeg.display()
        );
    }

    println!("cargo:rerun-if-env-changed=TUNNEL_FFMPEG_DIR");
    println!("cargo:rerun-if-changed=wrapper.h");
    println!("cargo:rerun-if-changed={}", lib.display());
    println!("cargo:rustc-link-search=native={}", lib.display());
    // FFmpeg's Opus decoder uses libswresample (LGPL, built alongside).
    for name in ["avformat", "avcodec", "swresample", "avutil"] {
        println!("cargo:rustc-link-lib=static={name}");
    }
    // Its AV1 decoder is dav1d (BSD, scripts/build-dav1d.sh).
    let dav1d = manifest.join("../../third_party/dav1d/lib");
    println!("cargo:rerun-if-changed={}", dav1d.display());
    println!("cargo:rustc-link-search=native={}", dav1d.display());
    println!("cargo:rustc-link-lib=static=dav1d");
    println!("cargo:rustc-link-lib=z");
    for framework in [
        "CoreFoundation",
        "CoreMedia",
        "CoreVideo",
        "VideoToolbox",
        "AudioToolbox",
    ] {
        println!("cargo:rustc-link-lib=framework={framework}");
    }

    if env::var_os("LIBCLANG_PATH").is_none() {
        // SAFETY: build scripts are single-threaded at this point.
        unsafe { env::set_var("LIBCLANG_PATH", XCODE_LIBCLANG) };
    }

    let bindings = bindgen::Builder::default()
        .header("wrapper.h")
        .clang_arg(format!("-I{}", include.display()))
        .allowlist_function("av_.*|avformat_.*|avcodec_.*|avutil_.*|avio_seek|avio_alloc_context|avio_context_free|avsubtitle_free")
        .allowlist_type("AV.*")
        .allowlist_var("AV_.*|AVERROR_.*")
        .default_enum_style(bindgen::EnumVariation::Consts)
        .prepend_enum_name(false)
        .layout_tests(false)
        .generate()
        .expect("generating FFmpeg bindings");

    let out = PathBuf::from(env::var("OUT_DIR").unwrap()).join("bindings.rs");
    bindings
        .write_to_file(out)
        .expect("writing FFmpeg bindings");
}
