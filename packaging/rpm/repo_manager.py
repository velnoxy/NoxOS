#!/usr/bin/env python3
"""Faz 6 yerel/çevrimdışı RPM deposu, .repo dosyası ve GPG imza yardımcısı."""

import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys


def write_local_repo_file(repo_dir: Path, output_file: Path, key_file: Path, gpgcheck: bool = True) -> Path:
    resolved_repo = repo_dir.resolve()
    resolved_key = key_file.resolve()
    output_file.parent.mkdir(parents=True, exist_ok=True)
    flag = "1" if gpgcheck else "0"
    content = (
        "[noxos-local]\n"
        "name=NoxOS Local Offline Repository\n"
        f"baseurl={resolved_repo.as_uri()}\n"
        "enabled=1\n"
        f"gpgcheck={flag}\n"
        f"repo_gpgcheck={flag}\n"
        f"gpgkey={resolved_key.as_uri()}\n"
    )
    output_file.write_text(content, encoding="utf-8")
    os.chmod(output_file, 0o644)
    return output_file


def generate_gpg_key(gnupghome: Path, key_out: Path, uid: str = "NoxOS Release Signing <releng@noxos.org>") -> Path:
    if shutil.which("gpg") is None:
        raise FileNotFoundError("gpg komutu bulunamadı.")
    gnupghome.mkdir(parents=True, exist_ok=True)
    os.chmod(gnupghome, 0o700)
    env = {**os.environ, "GNUPGHOME": str(gnupghome)}
    subprocess.run(
        ["gpg", "--batch", "--passphrase", "", "--quick-generate-key", uid, "ed25519", "cert,sign", "1y"],
        env=env,
        check=True,
        capture_output=True,
        text=True,
    )
    key_out.parent.mkdir(parents=True, exist_ok=True)
    exported = subprocess.run(
        ["gpg", "--batch", "--armor", "--export", uid],
        env=env,
        check=True,
        capture_output=True,
    )
    key_out.write_bytes(exported.stdout)
    os.chmod(key_out, 0o644)
    return key_out


def build_local_repo(repo_dir: Path, gnupghome: Path | None = None, sign_metadata: bool = False) -> None:
    if shutil.which("createrepo_c") is None:
        raise FileNotFoundError("createrepo_c komutu bulunamadı.")
    repo_dir.mkdir(parents=True, exist_ok=True)
    subprocess.run(["createrepo_c", str(repo_dir)], check=True)
    if sign_metadata:
        if gnupghome is None or shutil.which("gpg") is None:
            raise RuntimeError("Metadata imzalama için gnupghome ve gpg gerekli.")
        repomd = repo_dir / "repodata" / "repomd.xml"
        if not repomd.is_file():
            raise FileNotFoundError(f"repomd.xml bulunamadı: {repomd}")
        env = {**os.environ, "GNUPGHOME": str(gnupghome)}
        subprocess.run(
            ["gpg", "--batch", "--yes", "--detach-sign", "--armor", "--output", f"{repomd}.asc", str(repomd)],
            env=env,
            check=True,
        )


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)

    repo_cmd = sub.add_parser("write-repo", help="Yerel .repo tanımı üret")
    repo_cmd.add_argument("--repo-dir", type=Path, required=True)
    repo_cmd.add_argument("--key-file", type=Path, required=True)
    repo_cmd.add_argument("--output", type=Path, required=True)
    repo_cmd.add_argument("--no-gpgcheck", action="store_true")

    key_cmd = sub.add_parser("gen-key", help="İzole GPG anahtar çifti oluştur")
    key_cmd.add_argument("--gnupghome", type=Path, required=True)
    key_cmd.add_argument("--output", type=Path, required=True)

    index_cmd = sub.add_parser("index", help="createrepo_c ile depo indeksi üret")
    index_cmd.add_argument("--repo-dir", type=Path, required=True)
    index_cmd.add_argument("--gnupghome", type=Path)
    index_cmd.add_argument("--sign", action="store_true")

    args = parser.parse_args(argv)
    try:
        if args.command == "write-repo":
            write_local_repo_file(args.repo_dir, args.output, args.key_file, gpgcheck=not args.no_gpgcheck)
        elif args.command == "gen-key":
            generate_gpg_key(args.gnupghome, args.output)
        elif args.command == "index":
            build_local_repo(args.repo_dir, args.gnupghome, sign_metadata=args.sign)
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        print(f"[HATA] {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
