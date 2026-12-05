//! - Embeds the icon and version info into Windows executables, so Explorer, the
//!   taskbar and the Start menu show Void Armada's icon instead of a blank one.
//! - Writes `embedded_assets.rs`: every sprite, sound and font the game loads,
//!   compiled into the binary, so a release is a single file (see `embed.rs`).

use std::fmt::Write as _;
use std::path::{Path, PathBuf};

/// The asset folders the game loads at runtime (the icons are compiled in elsewhere).
const DIRS: [&str; 3] = ["sprites", "sfx", "fonts"];
/// Files the game loads; everything else (licenses, notes) stays out of the binary.
const EXTENSIONS: [&str; 3] = ["png", "wav", "ttf"];

fn main() {
    println!("cargo:rerun-if-changed=assets/icon/VoidArmada.ico");
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("windows") {
        let mut res = winresource::WindowsResource::new();
        res.set_icon("assets/icon/VoidArmada.ico").set("ProductName", "Void Armada").set("FileDescription", "Void Armada");
        res.compile().expect("embedding the Windows icon");
    }
    embed_assets();
}

fn embed_assets() {
    let root = PathBuf::from(std::env::var("CARGO_MANIFEST_DIR").unwrap()).join("assets");
    let mut files = Vec::new();
    for dir in DIRS {
        // a directory here reruns the script when any file under it changes, is added or removed
        println!("cargo:rerun-if-changed=assets/{dir}");
        collect(&root.join(dir), &mut files);
    }
    files.sort();
    let mut out =
        String::from("/// Every runtime asset: its path under `assets/` and its bytes.\npub static ASSETS: &[(&str, &[u8])] = &[\n");
    for file in &files {
        let rel = file.strip_prefix(&root).unwrap().to_str().expect("asset paths are UTF-8").replace('\\', "/");
        writeln!(out, "    ({rel:?}, include_bytes!({:?})),", file.to_str().unwrap()).unwrap();
    }
    out.push_str("];\n");
    let dest = PathBuf::from(std::env::var("OUT_DIR").unwrap()).join("embedded_assets.rs");
    std::fs::write(dest, out).expect("writing embedded_assets.rs");
}

fn collect(dir: &Path, files: &mut Vec<PathBuf>) {
    for entry in std::fs::read_dir(dir).unwrap_or_else(|e| panic!("reading {}: {e}", dir.display())) {
        let path = entry.unwrap().path();
        if path.is_dir() {
            collect(&path, files);
        } else if path.extension().and_then(|e| e.to_str()).is_some_and(|e| EXTENSIONS.contains(&e)) {
            files.push(path);
        }
    }
}
