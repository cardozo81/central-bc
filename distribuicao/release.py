"""Publish the validated archive for one certified main commit."""
import hashlib
import json
import os
import re
import subprocess
import sys
import zipfile
from pathlib import Path

OWNER_REPO = os.environ.get("GITHUB_REPOSITORY", "")
VERSION = "0.0.1"
TAG = "v" + VERSION
TITLE = "Central BC " + TAG
ZIP_NAME = "Central-BC-" + TAG + ".zip"
RELEASE_TITLE = re.compile(r"\b(?:v)?0\.0\.1\b", re.I)


def gh(*args):
    return subprocess.check_output(["gh", *args])


def api(path, *args):
    return gh("api", path if path.startswith("https://uploads.github.com/") else f"repos/{OWNER_REPO}/{path}", *args)


def items(path):
    return [item for page in json.loads(api(path, "--paginate", "--slurp")) for item in page]


def release_state(tags, releases, sha):
    conflict = [ref for ref in tags if ref["name"] in (VERSION, TAG)]
    matches = [rel for rel in releases if rel["tag_name"] in (VERSION, TAG)
               or RELEASE_TITLE.search(rel.get("name") or "")]
    if not conflict and not matches:
        return None
    if (len(conflict) != 1 or conflict[0]["name"] != TAG or conflict[0]["commit"]["sha"] != sha
            or len(matches) != 1 or matches[0]["tag_name"] != TAG or matches[0]["name"] != TITLE
            or not matches[0]["prerelease"] or matches[0]["draft"]):
        raise ValueError("Versão em estado conflitante ou incompleto. Verifique tags e releases.")
    return matches[0]


def verify_assets(release, expected):
    assets = items(f"releases/{release['id']}/assets?per_page=100")
    if sorted(asset["name"] for asset in assets) != sorted(expected):
        raise ValueError("Lista de assets incompleta ou divergente")
    for asset in assets:
        data = api(f"releases/assets/{asset['id']}", "-H", "Accept: application/octet-stream")
        if hashlib.sha256(data).hexdigest() != expected[asset["name"]]:
            raise ValueError(f"Asset divergente: {asset['name']}")


def remote_state(sha):
    if json.loads(api("git/ref/heads/main"))["object"]["sha"] != sha:
        raise ValueError("O SHA certificado deixou de ser o HEAD da main")
    return release_state(items("tags?per_page=100"), items("releases?per_page=100"), sha)


def publish(directory, sha):
    if not re.fullmatch(r"[0-9a-f]{40}", sha) or os.environ.get("GITHUB_REF") != "refs/heads/main":
        raise ValueError("Publicação exige checkout de main com SHA completo")
    archive = directory / ZIP_NAME
    checksum = directory / f"{ZIP_NAME}.sha256"
    archive_hash = hashlib.sha256(archive.read_bytes()).hexdigest()
    if checksum.read_text("ascii") != f"{archive_hash}  {ZIP_NAME}\n":
        raise ValueError("Arquivo SHA-256 divergente")
    with zipfile.ZipFile(archive) as package:
        manifest = json.loads(package.read(f"Central-BC-{TAG}/versao.json"))
        if (manifest["version"], manifest["tag"], manifest["sourceCommit"]) != (VERSION, TAG, sha):
            raise ValueError("Manifesto divergente")
    expected = {archive.name: archive_hash, checksum.name: hashlib.sha256(checksum.read_bytes()).hexdigest()}
    existing = remote_state(sha)
    if existing:
        verify_assets(existing, expected)
        print("Pré-release existente com SHA e assets idênticos.")
        return

    api("git/refs", "--method", "POST", "-f", f"ref=refs/tags/{TAG}", "-f", f"sha={sha}")
    notes = (
        "Distribuição portátil para validação global no Windows. Inclui portal, manuais, "
        "Auditoria de Mocks e Comparador de Repositórios.\n\n"
        "Baixe os dois arquivos, confira o SHA-256 e extraia em uma pasta nova. "
        "Execute `iniciar.cmd` e consulte o guia de instalação. Preserve as configurações e os relatórios locais.\n\n"
        "A pré-release destina-se à homologação. O catálogo e as ferramentas funcionam sem Git. "
        "A atualização é manual.\n\n"
        f"Origem `{sha}`. Registre resultados e dúvidas na "
        f"[Issue #12](https://github.com/{OWNER_REPO}/issues/12)."
    )
    release = json.loads(api("releases", "--method", "POST", "-f", f"tag_name={TAG}",
                             "-f", f"target_commitish={sha}", "-f", f"name={TITLE}", "-f", f"body={notes}",
                             "-F", "draft=true", "-F", "prerelease=true", "-f", "make_latest=false"))
    for asset in (archive, checksum):
        api(f"https://uploads.github.com/repos/{OWNER_REPO}/releases/{release['id']}/assets?name={asset.name}", "--method", "POST",
            "-H", "Content-Type: application/octet-stream", "--input", str(asset))
    verify_assets(release, expected)
    main = json.loads(api("git/ref/heads/main"))
    tag = json.loads(api(f"git/ref/tags/{TAG}"))
    if main["object"]["sha"] != sha or tag["object"]["sha"] != sha:
        raise ValueError("A origem mudou durante a preparação da pré-release")
    api(f"releases/{release['id']}", "--method", "PATCH", "-F", "draft=false", "-f", "make_latest=false")
    final = remote_state(sha)
    if not final:
        raise ValueError("Pré-release publicada não localizada")
    verify_assets(final, expected)
    print(final["html_url"])


if __name__ == "__main__":
    publish(Path(sys.argv[1]), sys.argv[2])
