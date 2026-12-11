"""Check and package the eight SKY130 SCL 9T inputs used by the spread flow."""
import argparse
import hashlib
from pathlib import Path
import sys
from zipfile import ZIP_DEFLATED, ZipFile

HERE = Path(__file__).resolve().parent


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="root of your authorized SKY130 SCL 9T kit")
    parser.add_argument("--output", type=Path, help="write a new PDK130nm ZIP after validation")
    args = parser.parse_args()
    files = []
    issues = []
    for line in (HERE / "SHA256SUMS").read_text().splitlines():
        expected, relative = line.split(maxsplit=1)
        path = args.source / relative
        try:
            actual = hashlib.sha256(path.read_bytes()).hexdigest()
        except OSError as error:
            issues.append(f"{relative}: {error}")
            continue
        if actual != expected:
            issues.append(f"{relative}: SHA-256 mismatch")
        files.append((relative, path))
    if issues:
        sys.exit("\n".join(issues))
    print(f"PDK130nm: verified {len(files)} inputs against the spread reference kit")
    if args.output:
        with ZipFile(args.output, "x", compression=ZIP_DEFLATED) as archive:
            for relative, path in files:
                archive.write(path, f"PDK130nm/{relative}")
            archive.write(HERE / "SHA256SUMS", "PDK130nm/SHA256SUMS")
        print(args.output.resolve())


if __name__ == "__main__":
    main()
