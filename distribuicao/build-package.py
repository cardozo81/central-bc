"""Build a portable Central BC archive from a clean, pinned Git checkout."""
import hashlib
import json
import posixpath
import re
import subprocess
import sys
import zipfile

if not __debug__:
    raise SystemExit("Build verification requires Python assertions")
from pathlib import Path, PurePosixPath
from urllib.parse import unquote, urlsplit

source, out, extracted = (Path(p).resolve() for p in sys.argv[1:4])
expected_sha = sys.argv[4]
def git(*args):
    return subprocess.check_output(["git", "-C", str(source), *args])
if not re.fullmatch(r"[a-f0-9]{40}", expected_sha) or git("rev-parse", expected_sha + "^{commit}").decode().strip() != expected_sha:
    raise SystemExit("Require the full source commit SHA")
version_source = git("show", expected_sha + ":portal/versao.js").decode("utf-8")
versions = re.findall(r"^window\.BC_VERSAO = '([0-9]+\.[0-9]+\.[0-9]+)';$", version_source, re.M)
if len(versions) != 1:
    raise SystemExit("Invalid portal version")
version = versions[0]
name = "Central-BC-v" + version
fixed = {
    "README.md", "portal/versao.js", "iniciar.cmd", "iniciar.ps1", "menu-ferramentas.ps1", "index.html",
    "configuracoes/index.html", "configuracoes/ambientes.example.psd1",
    "configuracoes/migrar-config-legada.ps1", "instalacao/index.html",
    "glossario/index.html", "glossario/termos.js", "portal/catalogo.js",
    "runtime/config.example.json", "runtime/verificar-mock.ps1",
    "docs/architecture.md", "docs/contrato-motores.md", "docs/business-rules.md", "docs/comparador-repositorios-arquitetura.md",
    "ferramentas/comparador-repositorios/criterios-aceite.md",
    "ferramentas/comparador-repositorios/estado-tecnico.html",
    "ferramentas/comparador-repositorios/roteiro-homologacao.md",
}
def allowed(path):
    p = PurePosixPath(path)
    if path in fixed:
        return True
    if path.startswith("portal/assets/"):
        return p.suffix in (".css", ".js", ".png", ".svg", ".woff2")
    if path.startswith("compartilhado/"):
        return p.suffix == ".ps1"
    if path.startswith("dependencias/manifestos/"):
        return p.suffix == ".psd1"
    if path.startswith("manuais/"):
        return p.name in ("index.html", "referencias.md")
    if re.fullmatch(r"ferramentas/[^/]+/(index\.html|launcher\.psd1)", path):
        return True
    if re.fullmatch(r"ferramentas/[^/]+/runtime/.+", path):
        if any(part in ("tests", "relatorios", "workspace", "locais", "pacotes", "staging") for part in p.parts):
            return False
        return p.suffix in (".ps1", ".cs", ".html") or p.name in ("config.example.psd1", "config.homologacao.example.psd1")
    return False

files = {}
for record in git("ls-tree", "-rz", expected_sha).split(b"\0"):
    if not record:
        continue
    meta, rawpath = record.split(b"\t", 1)
    path = rawpath.decode("utf-8")
    if not allowed(path):
        continue
    mode, kind, oid = meta.decode().split()
    assert mode in ("100644", "100755") and kind == "blob", path
    assert all(re.fullmatch(r"[A-Za-z0-9_][A-Za-z0-9_.-]*", part) and not part.endswith(".")
               and not re.fullmatch(r"(?:con|prn|aux|nul|com[0-9]|lpt[0-9])(?:\..*)?", part, re.I)
               for part in path.split("/")), path
    files[path] = git("cat-file", "blob", oid)
assert fixed <= files.keys(), fixed - files.keys()
assert "ferramentas/verificador-mock/runtime/apresentacao/relatorio.redesign.template.html" in files
assert "ferramentas/comparador-repositorios/runtime/initialize-comparator.ps1" in files

if len({path.casefold() for path in files}) != len(files):
    raise SystemExit("Windows filename collision")
files["versao.json"] = (json.dumps({"version": version, "tag": "v" + version,
    "channel": "pre-release", "sourceCommit": expected_sha, "platform": "Windows",
    "distribution": "portable"}, indent=2) + "\n").encode("utf-8")
# Verify static relative HTML references, excluding report templates.
for path, data in files.items():
    if not path.endswith(".html") or "/runtime/" in path:
        continue
    for target in re.findall(r'\b(?:href|src)="([^"]+)"', data.decode("utf-8-sig")):
        parts = urlsplit(target)
        if parts.scheme or parts.netloc or not parts.path:
            continue
        dest = posixpath.normpath(posixpath.join(posixpath.dirname(path), unquote(parts.path)))
        assert dest in files, (path, target, dest)
def digest(b):
    return hashlib.sha256(b).hexdigest()
files["manifesto.sha256"] = "".join(f"{digest(data)}  {path}\n" for path, data in sorted(files.items())).encode()
out.mkdir(parents=True, exist_ok=False)
archive = out / (name + ".zip")
# Stored entries keep output independent of the runner's compression library.
with zipfile.ZipFile(archive, "w", zipfile.ZIP_STORED) as z:
    for path, data in sorted(files.items()):
        info = zipfile.ZipInfo(name + "/" + path)
        info.compress_type = zipfile.ZIP_STORED
        info.external_attr = 0o100644 << 16
        z.writestr(info, data)
with zipfile.ZipFile(archive) as z:
    assert z.testzip() is None
    assert set(z.namelist()) == {name + "/" + path for path in files}
    assert all(z.read(name + "/" + path) == data for path, data in files.items())
    extracted.mkdir(parents=True, exist_ok=False)
    z.extractall(extracted)
root = extracted / name
assert all((root / path).read_bytes() == data for path, data in files.items())
(out / (archive.name + ".sha256")).write_text(digest(archive.read_bytes()) + "  " + archive.name + "\n", encoding="ascii")
print(f"{archive.name}: {len(files)} files; {archive.stat().st_size} bytes; SHA256={digest(archive.read_bytes())}")
