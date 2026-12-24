#!/usr/bin/env python3
# compare the built package with the reference deb: paths, modes, control fields
# and the contents of every file that is not one of the rebuilt binaries
import argparse
import hashlib
import os
import stat
import subprocess
import sys
import tempfile

REBUILT = {
    "Library/MobileSubstrate/DynamicLibraries/WK26.dylib",
    "Library/PreferenceBundles/WK26Prefs.bundle/WK26Prefs",
    "var/wkd/libWK26Compat.dylib",
    "var/wkd/libWK26Fix.dylib",
    "var/wkd/libWK26Interpose.dylib",
    "var/wkd/libWK26Media.dylib",
    "var/wkd/libWK26Movie.dylib",
    "var/wkd/libWK26Stubs.dylib",
}


def run(*args, text=False):
    return subprocess.run(args, check=True, stdout=subprocess.PIPE, text=text).stdout


def extract(deb, dest):
    run("dpkg-deb", "-x", deb, dest)
    ctrl = tempfile.mkdtemp()
    run("dpkg-deb", "-e", deb, ctrl)
    return ctrl


def files(root):
    out = {}
    for base, dirs, names in os.walk(root):
        for name in dirs + names:
            full = os.path.join(base, name)
            rel = os.path.relpath(full, root)
            if rel == ".":
                continue
            st = os.lstat(full)
            out[rel] = (stat.S_IMODE(st.st_mode), stat.S_ISDIR(st.st_mode), full)
    return out


def control_fields(path):
    fields = {}
    with open(path) as fp:
        for line in fp:
            if ":" in line and not line.startswith(" "):
                key, value = line.split(":", 1)
                fields[key.strip()] = value.strip()
    return fields


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("built")
    parser.add_argument("--reference", default=os.environ.get("WK26_REFERENCE_DEB"))
    args = parser.parse_args()
    if not args.reference:
        parser.error("give the reference deb with --reference or WK26_REFERENCE_DEB")

    failed = False
    with tempfile.TemporaryDirectory() as tmp:
        ref_root = os.path.join(tmp, "ref")
        our_root = os.path.join(tmp, "our")
        os.mkdir(ref_root)
        os.mkdir(our_root)
        ref_ctrl = extract(args.reference, ref_root)
        our_ctrl = extract(args.built, our_root)

        ref = files(ref_root)
        our = files(our_root)

        for missing in sorted(set(ref) - set(our)):
            print("missing:", missing)
            failed = True
        for extra in sorted(set(our) - set(ref)):
            print("extra:", extra)
            failed = True
        for rel in sorted(set(ref) & set(our)):
            ref_mode, ref_dir, ref_path = ref[rel]
            our_mode, our_dir, our_path = our[rel]
            if (ref_dir, ref_mode) != (our_dir, our_mode):
                print("mode differs:", rel, oct(ref_mode), oct(our_mode))
                failed = True
            if ref_dir or rel in REBUILT:
                continue
            with open(ref_path, "rb") as fp:
                a = hashlib.sha256(fp.read()).hexdigest()
            with open(our_path, "rb") as fp:
                b = hashlib.sha256(fp.read()).hexdigest()
            if a != b:
                print("content differs:", rel)
                failed = True

        ref_fields = control_fields(os.path.join(ref_ctrl, "control"))
        our_fields = control_fields(os.path.join(our_ctrl, "control"))
        for key in sorted(ref_fields):
            if ref_fields[key] != our_fields.get(key):
                print("control field differs:", key, repr(ref_fields[key]), repr(our_fields.get(key)))
                failed = True
        for key in sorted(set(our_fields) - set(ref_fields)):
            print("control field added:", key, repr(our_fields[key]))
        ref_scripts = set(os.listdir(ref_ctrl)) - {"control", "md5sums"}
        our_scripts = set(os.listdir(our_ctrl)) - {"control", "md5sums"}
        if ref_scripts != our_scripts:
            print("maintainer scripts differ:", sorted(ref_scripts), sorted(our_scripts))
            failed = True

    if failed:
        print("package does not match the reference")
        return 1
    print("package tree, modes, control fields and unchanged files match the reference")
    return 0


if __name__ == "__main__":
    sys.exit(main())
