#!/usr/bin/env python3
"""把修改后的 classes.dex 放回原 jar：保持原有条目顺序和压缩方式，
不压缩的条目（classes.dex）按 4 字节对齐，和系统原版 jar 的布局一致。

用法：python3 repack_jar.py 原版.jar 新classes.dex 输出.jar
"""
import sys
import zipfile


def main():
    src, dex, out = sys.argv[1:4]
    zin = zipfile.ZipFile(src)
    dex_bytes = open(dex, "rb").read()
    with open(out, "wb") as f:
        zout = zipfile.ZipFile(f, "w")
        for info in zin.infolist():
            data = dex_bytes if info.filename == "classes.dex" else zin.read(info.filename)
            ni = zipfile.ZipInfo(info.filename, date_time=info.date_time)
            ni.compress_type = info.compress_type
            ni.external_attr = info.external_attr
            ni.create_system = info.create_system
            if ni.compress_type == zipfile.ZIP_STORED:
                off = f.tell() + 30 + len(ni.filename.encode())
                ni.extra = b"\0" * ((-off) % 4)
            zout.writestr(ni, data)
        zout.close()
    bad = zipfile.ZipFile(out).testzip()
    if bad:
        sys.exit("损坏的条目：" + bad)


if __name__ == "__main__":
    main()
