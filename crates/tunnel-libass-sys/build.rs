//! Generates bindings for libass and links the static libraries built by
//! `scripts/build-libass.sh` (libass, HarfBuzz, FriBidi, FreeType).

use std::env;
use std::path::PathBuf;

const XCODE_LIBCLANG: &str =
    "/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/lib";

fn main() {
    let manifest = PathBuf::from(env::var("CARGO_MANIFEST_DIR").unwrap());
    let libass = env::var("TUNNEL_LIBASS_DIR")
        .map(PathBuf::from)
        .unwrap_or_else(|_| manifest.join("../../third_party/libass"));
    let include = libass.join("include");
    let lib = libass.join("lib");

    if !include.join("ass/ass.h").exists() {
        panic!(
            "libass not found in {}. Run scripts/build-libass.sh first.",
            libass.display()
        );
    }

    println!("cargo:rerun-if-env-changed=TUNNEL_LIBASS_DIR");
    println!("cargo:rerun-if-changed=wrapper.h");
    println!("cargo:rerun-if-changed={}", lib.display());
    println!("cargo:rustc-link-search=native={}", lib.display());
    for name in ["ass", "harfbuzz", "fribidi", "freetype"] {
        println!("cargo:rustc-link-lib=static={name}");
    }
    // HarfBuzz is C++, libass converts font names with iconv, and fonts come
    // from Core Text.
    println!("cargo:rustc-link-lib=c++");
    println!("cargo:rustc-link-lib=iconv");
    for framework in ["CoreText", "CoreGraphics", "CoreFoundation"] {
        println!("cargo:rustc-link-lib=framework={framework}");
    }

    if env::var_os("LIBCLANG_PATH").is_none() {
        // SAFETY: build scripts are single-threaded at this point.
        unsafe { env::set_var("LIBCLANG_PATH", XCODE_LIBCLANG) };
    }

    let bindings = bindgen::Builder::default()
        .header("wrapper.h")
        .clang_arg(format!("-I{}", include.display()))
        .allowlist_function("ass_.*")
        .allowlist_type("ASS_.*")
        .allowlist_var("LIBASS_.*")
        .default_enum_style(bindgen::EnumVariation::Consts)
        .prepend_enum_name(false)
        .layout_tests(false)
        .generate()
        .expect("generating libass bindings");

    let out = PathBuf::from(env::var("OUT_DIR").unwrap()).join("bindings.rs");
    bindings
        .write_to_file(out)
        .expect("writing libass bindings");
}
