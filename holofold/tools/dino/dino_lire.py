"""Du FBX d'un dinosaure animé (pack CC0 de Quaternius) à des tableaux numpy : maillage, squelette, animations."""
import os
import math, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fbx

SECOND = 46186158000

def props70(node):
    out = {}
    p = node.first("Properties70")
    if p is not None:
        for k in p.kids:
            out[k.props[0]] = list(k.props[4:])
    return out

def rot(deg, order=0):
    x, y, z = (math.radians(a) for a in deg)
    cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    X = np.array([[1, 0, 0, 0], [0, cx, -sx, 0], [0, sx, cx, 0], [0, 0, 0, 1.0]])
    Y = np.array([[cy, 0, sy, 0], [0, 1, 0, 0], [-sy, 0, cy, 0], [0, 0, 0, 1.0]])
    Z = np.array([[cz, -sz, 0, 0], [sz, cz, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1.0]])
    # L'ordre dit quel axe tourne en premier : XYZ applique X, puis Y, puis Z.
    return {0: Z @ Y @ X, 1: Y @ Z @ X, 2: X @ Z @ Y, 3: Z @ X @ Y, 4: Y @ X @ Z, 5: X @ Y @ Z}[order]

def move(t):
    m = np.eye(4)
    m[:3, 3] = t
    return m

def size(s):
    return np.diag([s[0], s[1], s[2], 1.0])

def matrix(a):
    # FBX range ses matrices colonne par colonne.
    return np.array(a, dtype=float).reshape(4, 4).T

class Model:
    def __init__(self, node):
        self.id = node.props[0]
        self.name = node.props[1].split("\x00")[0]
        self.kind = node.props[2]
        p = props70(node)
        self.t = p.get("Lcl Translation", [0, 0, 0])
        self.r = p.get("Lcl Rotation", [0, 0, 0])
        self.s = p.get("Lcl Scaling", [1, 1, 1])
        self.pre = p.get("PreRotation", [0, 0, 0])
        self.post = p.get("PostRotation", [0, 0, 0])
        self.order = int(p.get("RotationOrder", [0])[0])
        for key in ("RotationOffset", "RotationPivot", "ScalingOffset", "ScalingPivot",
                    "GeometricTranslation", "GeometricRotation"):
            assert not any(abs(v) > 1e-9 for v in p.get(key, [0, 0, 0])), (self.name, key)
        assert all(abs(v - 1) < 1e-9 for v in p.get("GeometricScaling", [1, 1, 1])), self.name
        self.parent = None

    def local(self, t=None, r=None, s=None):
        t = self.t if t is None else t
        r = self.r if r is None else r
        s = self.s if s is None else s
        return move(t) @ rot(self.pre) @ rot(r, self.order) @ np.linalg.inv(rot(self.post)) @ size(s)

class Scene:
    def __init__(self, path):
        self.version, root = fbx.read(path)
        objects = root.first("Objects")
        self.models = {}
        self.geometry = None
        self.materials = {}
        self.skins, self.clusters = {}, {}
        self.stacks, self.layers, self.curve_nodes, self.curves = {}, {}, {}, {}
        for k in objects.kids:
            ident = k.props[0]
            if k.name == "Model":
                self.models[ident] = Model(k)
            elif k.name == "Geometry":
                assert self.geometry is None, "un seul maillage attendu"
                self.geometry = k
            elif k.name == "Material":
                self.materials[ident] = k
            elif k.name == "Deformer":
                (self.skins if k.props[2] == "Skin" else self.clusters)[ident] = k
            elif k.name == "AnimationStack":
                self.stacks[ident] = k
            elif k.name == "AnimationLayer":
                self.layers[ident] = k
            elif k.name == "AnimationCurveNode":
                self.curve_nodes[ident] = k
            elif k.name == "AnimationCurve":
                self.curves[ident] = k
        self.links = [c.props for c in root.first("Connections").kids]
        for kind, child, parent, *rest in self.links:
            if kind == "OO" and child in self.models and parent in self.models:
                self.models[child].parent = parent
        settings = props70(root.first("GlobalSettings"))
        self.fps = float(settings.get("CustomFrameRate", [24.0])[0])
        if self.fps <= 0:
            self.fps = 24.0
        self.settings = settings

    def world(self, pose=None):
        """Les matrices globales de tous les nœuds. `pose` : {id du nœud: (t, r, s)} pour les valeurs animées."""
        out = {}
        def get(i):
            if i in out:
                return out[i]
            m = self.models[i]
            trs = (pose or {}).get(i, (None, None, None))
            local = m.local(*trs)
            out[i] = local if m.parent is None else get(m.parent) @ local
            return out[i]
        for i in self.models:
            get(i)
        return out

    def mesh(self):
        g = self.geometry
        gid = g.props[0]
        owner = [p for kind, c, p, *r in self.links if kind == "OO" and c == gid and p in self.models][0]
        points = np.array(g.first("Vertices").props[0], dtype=float).reshape(-1, 3)
        raw = list(g.first("PolygonVertexIndex").props[0])
        normals_layer = g.first("LayerElementNormal")
        assert normals_layer.first("MappingInformationType").props[0] == "ByPolygonVertex"
        ref = normals_layer.first("ReferenceInformationType").props[0]
        normals = np.array(normals_layer.first("Normals").props[0], dtype=float).reshape(-1, 3)
        if ref == "IndexToDirect":
            normals = normals[list(normals_layer.first("NormalsIndex").props[0])]
        mat_layer = g.first("LayerElementMaterial")
        mapping = mat_layer.first("MappingInformationType").props[0]
        mat_ids = list(mat_layer.first("Materials").props[0])
        polygons, start = [], 0
        for i, v in enumerate(raw):
            if v < 0:
                corners = [(raw[j] if raw[j] >= 0 else ~raw[j], j) for j in range(start, i + 1)]
                polygons.append(corners)
                start = i + 1
        poly_mat = [mat_ids[i] if mapping == "ByPolygon" else mat_ids[0] for i in range(len(polygons))]
        # Les matières, dans l'ordre où elles sont reliées au maillage.
        order = [c for kind, c, p, *r in self.links if kind == "OO" and p == owner and c in self.materials]
        colors, names = [], []
        for ident in order:
            node = self.materials[ident]
            names.append(node.props[1].split("\x00")[0])
            colors.append(props70(node).get("DiffuseColor", [0.5, 0.5, 0.5])[:3])
        return owner, points, normals, polygons, poly_mat, names, np.array(colors, dtype=float)

    def skin(self):
        """Par os : (id du nœud, indices des points, poids, Transform, TransformLink)."""
        out = []
        for cid, node in self.clusters.items():
            bone = [c for kind, c, p, *r in self.links if kind == "OO" and p == cid and c in self.models]
            assert len(bone) == 1, node.props[1]
            idx = node.first("Indexes")
            if idx is None:
                indexes, weights = [], []
            else:
                indexes, weights = list(idx.props[0]), list(node.first("Weights").props[0])
            out.append((bone[0], indexes, weights, matrix(node.first("Transform").props[0]),
                        matrix(node.first("TransformLink").props[0])))
        return out

    def clips(self):
        """Par animation : nom, premier et dernier instant, {id du nœud: {"T"/"R"/"S": [(temps, valeurs) x3]}}."""
        out = []
        for sid, stack in self.stacks.items():
            name = stack.props[1].split("\x00")[0]
            layers = [c for kind, c, p, *r in self.links if kind == "OO" and p == sid and c in self.layers]
            nodes = [c for kind, c, p, *r in self.links if kind == "OO" and p in layers and c in self.curve_nodes]
            tracks = {}
            for nid in nodes:
                target = [(p, r[0]) for kind, c, p, *r in self.links if kind == "OP" and c == nid and p in self.models]
                if not target:
                    continue
                model, prop = target[0]
                key = {"Lcl Translation": "T", "Lcl Rotation": "R", "Lcl Scaling": "S"}.get(prop)
                if key is None:
                    continue
                channels = [None, None, None]
                for kind, c, p, *r in self.links:
                    if kind == "OP" and p == nid and c in self.curves:
                        axis = {"d|X": 0, "d|Y": 1, "d|Z": 2}.get(r[0])
                        if axis is None:
                            continue
                        curve = self.curves[c]
                        times = np.array(curve.first("KeyTime").props[0], dtype=float) / SECOND
                        values = np.array(curve.first("KeyValueFloat").props[0], dtype=float)
                        channels[axis] = (times, values)
                tracks.setdefault(model, {})[key] = channels
            p = props70(stack)
            start = p.get("LocalStart", [None])[0]
            stop = p.get("LocalStop", [None])[0]
            out.append((name, None if start is None else start / SECOND, None if stop is None else stop / SECOND, tracks))
        return out

    def pose(self, tracks, t):
        out = {}
        for model, by in tracks.items():
            m = self.models[model]
            trs = []
            for key, rest in (("T", m.t), ("R", m.r), ("S", m.s)):
                channels = by.get(key)
                if channels is None:
                    trs.append(None)
                    continue
                trs.append([float(np.interp(t, c[0], c[1])) if c is not None else rest[a] for a, c in enumerate(channels)])
            out[model] = tuple(trs)
        return out
