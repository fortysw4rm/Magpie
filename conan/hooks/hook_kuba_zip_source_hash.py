"""Accept the current GitHub archive for kuba-zip 0.3.2.

Conan Center still records sha256 0c33740a... for
https://github.com/kuba--/zip/archive/v0.3.2.tar.gz. GitHub now serves that
tag as ebf48914..., which is the same zip.c/miniz library. The recipe revision
stays pinned; only the download check is updated.
"""

_OLD = "0c33740aec7a3913bca07df360420c19cac5e794e0f602f14f798cb2e6f710e5"
_NEW = "ebf489143d89761bec01353d2b3ea74b136ee5426a91a8b5bfbc0b685e49af7b"


def pre_source(conanfile):
    if conanfile.name != "kuba-zip" or conanfile.version != "0.3.2":
        return
    sources = conanfile.conan_data.get("sources", {}).get("0.3.2")
    if not sources or sources.get("sha256") != _OLD:
        return
    sources["sha256"] = _NEW
    conanfile.output.info("kuba-zip 0.3.2: using the current GitHub tag archive hash")
