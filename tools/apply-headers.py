#!/usr/bin/env python3
"""Keeps all C# source files in one format: license header at the top, UTF-8 with BOM, CRLF.

KeePass compiles a .plgx with the C# compiler of the .NET Framework. Without a BOM, that compiler
can read non-ASCII characters (as in the authors' names) in the Windows code page.

  python3 tools/apply-headers.py           fix the files (adds a missing header)
  python3 tools/apply-headers.py --check   only report files that would change (exit code 1)
"""
import os
import sys

HEADER = """/*
  Plugin for KeePass Password Safe - The Open-Source Password Manager
  KeePassVeraCryptMount
  Copyright (C) 2015-2017 Frédéric Bourqui
  Copyright (C) 2026 KeePassVeraCryptMount contributors

  fork of:
  KeePassTrueCryptMount
  Copyright (C) 2010-2013 Patrick Schaller

  This program is free software: you can redistribute it and/or modify
  it under the terms of the GNU General Public License as published by
  the Free Software Foundation, either version 3 of the License, or
  (at your option) any later version.

  This program is distributed in the hope that it will be useful,
  but WITHOUT ANY WARRANTY; without even the implied warranty of
  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
  GNU General Public License for more details.

  You should have received a copy of the GNU General Public License
  along with this program.  If not, see <https://www.gnu.org/licenses/>.
*/
"""


def formatted(text):
    text = text.replace("\r\n", "\n").strip("\n") + "\n"
    if not text.startswith(HEADER):
        text = HEADER + "\n" + text
    return text.replace("\n", "\r\n").encode("utf-8-sig")


def main():
    check = "--check" in sys.argv[1:]
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    changed = []
    for folder in ("src", "tests"):
        for directory, _, files in os.walk(os.path.join(root, folder)):
            for name in sorted(files):
                if not name.endswith(".cs"):
                    continue
                path = os.path.join(directory, name)
                with open(path, "rb") as f:
                    raw = f.read()
                new = formatted(raw.decode("utf-8-sig"))
                if new != raw:
                    changed.append(os.path.relpath(path, root))
                    if not check:
                        with open(path, "wb") as f:
                            f.write(new)
    for path in changed:
        print(("needs header/format: " if check else "updated: ") + path)
    if check and changed:
        print("Run: python3 tools/apply-headers.py")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
