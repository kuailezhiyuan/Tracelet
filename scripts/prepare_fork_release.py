import hashlib
import re
import shutil
import sys
from pathlib import Path
from zipfile import ZipFile


def stage_android(repository: Path, output: Path) -> None:
    descriptors = list(repository.rglob("ivy-*.xml"))
    if len(descriptors) != 1:
        raise ValueError(f"Expected one Ivy descriptor in {repository}, got {descriptors}")
    descriptor = descriptors[0]
    version = descriptor.stem.removeprefix("ivy-")
    aar = descriptor.with_name(f"tracelet-sdk-{version}.aar")
    module = descriptor.with_name(f"tracelet-sdk-{version}.module")
    if not module.is_file():
        raise FileNotFoundError(module)
    with ZipFile(aar) as archive:
        for abi in ("arm64-v8a", "armeabi-v7a", "x86_64"):
            archive.getinfo(f"jni/{abi}/libtracelet_core.so")
    output.mkdir()
    for asset in descriptor.parent.iterdir():
        if asset.is_file() and version in asset.name:
            shutil.copy2(asset, output / asset.name)


def replace_once(path: Path, pattern: str, replacement: str) -> None:
    contents, count = re.subn(pattern, lambda _: replacement, path.read_text())
    if count != 1:
        raise ValueError(f"Expected one match for {pattern!r} in {path}, got {count}")
    path.write_text(contents)


def configure(root: Path, assets: Path, repository: str, tag: str) -> None:
    with ZipFile(assets / "TraceletCore.xcframework.zip") as archive:
        archive.getinfo("TraceletCore.xcframework/Info.plist")
    digest = hashlib.sha256()
    with (assets / "TraceletCore.xcframework.zip").open("rb") as archive:
        for block in iter(lambda: archive.read(1024 * 1024), b""):
            digest.update(block)
    checksum = digest.hexdigest()
    descriptors = list(assets.glob("ivy-*.xml"))
    if len(descriptors) != 1:
        raise ValueError(f"Expected one Ivy descriptor in {assets}, got {descriptors}")
    version = descriptors[0].stem.removeprefix("ivy-")
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", version):
        raise ValueError(f"Invalid Android SDK version {version!r}")
    url = f"https://github.com/{repository}/releases/download/{tag}"
    replace_once(
        root / "Package.swift",
        r'url: "https://[^"]+/TraceletCore\.xcframework\.zip"',
        f'url: "{url}/TraceletCore.xcframework.zip"',
    )
    replace_once(root / "Package.swift", r'checksum: "[a-f0-9]{64}"', f'checksum: "{checksum}"')
    gradle = root / "packages/tracelet_android/android/build.gradle"
    replace_once(gradle, r'def forkSdkVersion = "[^"]+"', f'def forkSdkVersion = "{version}"')
    replace_once(gradle, r'url = uri\("https://[^"]+/releases/download/[^"]+"\)', f'url = uri("{url}")')


if __name__ == "__main__":
    args = sys.argv[1:]
    if len(args) == 3 and args[0] == "stage-android":
        stage_android(Path(args[1]), Path(args[2]))
    elif len(args) == 5 and args[0] == "configure":
        configure(Path(args[1]), Path(args[2]), args[3], args[4])
    else:
        raise SystemExit("Expected stage-android REPOSITORY OUTPUT or configure ROOT ASSETS REPOSITORY TAG")
