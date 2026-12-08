"""Lecture d'un fichier FBX binaire : un arbre de nœuds (nom, propriétés, enfants). Rien n'est exécuté."""
import struct, zlib, array

class Node:
    __slots__ = ("name", "props", "kids")
    def __init__(self, name, props, kids):
        self.name, self.props, self.kids = name, props, kids
    def all(self, name):
        return [k for k in self.kids if k.name == name]
    def first(self, name):
        for k in self.kids:
            if k.name == name:
                return k
        return None

def read(path):
    data = open(path, "rb").read()
    assert data[:20] == b"Kaydara FBX Binary  ", "pas un FBX binaire"
    version = struct.unpack_from("<I", data, 23)[0]
    wide = version >= 7500
    head = 25 if wide else 13

    def prop(pos):
        t = data[pos:pos + 1]
        pos += 1
        if t in b"YCIFDL":
            fmt = {b"Y": "<h", b"C": "<?", b"I": "<i", b"F": "<f", b"D": "<d", b"L": "<q"}[t]
            v = struct.unpack_from(fmt, data, pos)[0]
            return v, pos + struct.calcsize(fmt)
        if t in b"fdlib":
            count, encoding, size = struct.unpack_from("<III", data, pos)
            pos += 12
            raw = data[pos:pos + size]
            if encoding == 1:
                raw = zlib.decompress(raw)
            code = {b"f": "f", b"d": "d", b"l": "q", b"i": "i", b"b": "b"}[t]
            a = array.array(code)
            a.frombytes(raw[:count * a.itemsize])
            return a, pos + size
        if t in b"SR":
            size = struct.unpack_from("<I", data, pos)[0]
            pos += 4
            raw = data[pos:pos + size]
            return (raw.decode("utf-8", "replace") if t == b"S" else raw), pos + size
        raise ValueError("type inconnu %r à %d" % (t, pos))

    def node(pos):
        if wide:
            end, count, _, = struct.unpack_from("<QQQ", data, pos)
        else:
            end, count, _, = struct.unpack_from("<III", data, pos)
        if end == 0:
            return None, pos + head
        name_len = data[pos + head - 1]
        p = pos + head
        name = data[p:p + name_len].decode("ascii", "replace")
        p += name_len
        props = []
        for _ in range(count):
            v, p = prop(p)
            props.append(v)
        kids = []
        while p < end:
            k, p = node(p)
            if k is None:
                break
            kids.append(k)
        return Node(name, props, kids), end

    root = Node("", [], [])
    pos = 27
    while pos < len(data) - head:
        n, pos = node(pos)
        if n is None:
            break
        root.kids.append(n)
    return version, root
