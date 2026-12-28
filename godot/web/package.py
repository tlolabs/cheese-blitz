"""Build v2 from the Godot project. Requires Python 3.10+ and Godot 4.8 Web templates."""

import base64
import gzip
import hashlib
import html
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import zipfile

PROJECT = Path(__file__).resolve().parents[1]
OUTPUT = PROJECT.parent / "outputs"
GODOT = os.environ.get("GODOT", "godot")
NAME = "Cheese-Blitz-v2"


def run(*options):
    subprocess.run([GODOT, "--headless", "--path", PROJECT, *options], check=True)


def encoded(file, compress=False):
    data = file.read_bytes()
    if compress:
        data = gzip.compress(data, compresslevel=6, mtime=0)
    return base64.b64encode(data).decode("ascii")


def offline(web):
    """Supply the same PCK and WebAssembly via the Godot loader's local fetch."""
    page = (web / "index.html").read_text()
    engine = (web / "index.js").read_text()
    files = {name: encoded(web / name, True) for name in ("index.wasm", "index.pck")}
    for suffix in ("audio.worklet.js", "audio.position.worklet.js"):
        url = "`${loadPath}." + suffix + "`"
        if engine.count(url) != 1:
            raise ValueError("Unexpected Godot worklet loader for " + suffix)
        engine = engine.replace(url, '"data:text/javascript;base64,' + encoded(web / ("index." + suffix)) + '"')
    if "</script" in engine.lower():
        raise ValueError("Godot loader is not safe to inline")
    for name in ("index.icon.png", "index.apple-touch-icon.png"):
        page = page.replace('"' + name + '"', '"data:image/png;base64,' + encoded(web / name) + '"')
    # Local to the embedded engine. No global network interception or file:// XHR.
    bundle = """<script>
    ((files) => {
      async function fetch(name) {
        if (!Object.hasOwn(files, name)) throw new Error('Unknown game resource ' + name);
        const binary = atob(files[name]);
        const bytes = new Uint8Array(binary.length);
        for (let i = 0; i < bytes.length; i++) bytes[i] = binary.charCodeAt(i);
        const body = new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'));
        const type = name.endsWith('.wasm') ? 'application/wasm' : 'application/octet-stream';
        return new Response(body, {headers: {'Content-Type': type}});
      }
    """ + engine + "\n})(" + json.dumps(files, separators=(",", ":")) + ");\n</script>"
    tag = '<script src="index.js"></script>'
    if page.count(tag) != 1:
        raise ValueError("Unexpected Godot script tag")
    page = page.replace(tag, bundle)
    page = page.replace("const missing = Engine.", """
      if (!window.DecompressionStream) throw new Error('Please use a browser with gzip stream support.');
      const missing = Engine.""")
    notices = html.escape((web / "licenses.txt").read_text())
    page = page.replace("</body>", '<pre hidden id="licenses">' + notices + "</pre>\n</body>")
    return page


def archive(base, output, prefix="", source=False):
    with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_DEFLATED) as bundle:
        for path in sorted(base.rglob("*")):
            rel = path.relative_to(base)
            if not path.is_file() or any(part in {".godot", "__pycache__", ".DS_Store"} for part in rel.parts):
                continue
            if source and rel.parts[0] not in {"project.godot", "main.tscn", "export_presets.cfg", ".gitignore",
                                                "art", "scripts", "shaders", "tests", "web", "README.md"}:
                continue
            # Keep ZIP timestamps and permissions independent of the checkout.
            entry = zipfile.ZipInfo(prefix + rel.as_posix())
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            bundle.writestr(entry, path.read_bytes(), compress_type=zipfile.ZIP_DEFLATED)


def write_checksums(stage):
    lines = []
    for suffix in (".html", "-DreamHost.zip", "-Godot.zip"):
        path = stage / (NAME + suffix)
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        lines.append(f"{digest}  {path.name}\n")
    (stage / "SHA256SUMS.txt").write_text("".join(lines), encoding="ascii", newline="\n")


def main():
    OUTPUT.mkdir(exist_ok=True)
    run("--import")
    with tempfile.TemporaryDirectory(dir=OUTPUT) as temp:
        stage = Path(temp)
        web = stage / "cheese-blitz-v2"
        web.mkdir()
        run("--export-release", "Web", web / "index.html")
        run("--script", "web/notices.gd", "--", web / "licenses.txt")
        shutil.copyfile(PROJECT / "web" / "cheese-blitz.jpg", web / "cheese-blitz.jpg")
        if not (web / "index.wasm").read_bytes().startswith(b"\0asm"):
            raise RuntimeError("Missing WebAssembly")
        if (web / "index.pck").stat().st_size == 0 or (web / "licenses.txt").stat().st_size < 10000:
            raise RuntimeError("Incomplete export")
        (stage / f"{NAME}.html").write_text(offline(web))
        archive(web, stage / f"{NAME}-DreamHost.zip")
        archive(PROJECT, stage / f"{NAME}-Godot.zip", "Cheese Blitz 2/", source=True)
        write_checksums(stage)
        for path in stage.iterdir():
            target = OUTPUT / path.name
            if path == web:
                target.mkdir(exist_ok=True)
                for asset in path.iterdir():
                    shutil.move(asset, target / asset.name)
            else:
                path.replace(target)
            print(target)


if __name__ == "__main__":
    main()
