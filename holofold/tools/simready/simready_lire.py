"""Lit un modèle du jeu de données NVIDIA SimReady (USD) : ses maillages en triangles et ses matières.

Tout est ramené au repère de l'app : des mètres, l'axe y vers le haut. Les coordonnées de texture sont celles du
fichier (v vers le haut de l'image)."""
import glob, os
import numpy as np
from pxr import Usd, UsdGeom, UsdShade


def root_file(folder):
    """Le fichier racine d'un modèle téléchargé : simready_usd/sm_<nom>_01.usd ou .usda."""
    files = sorted(glob.glob(os.path.join(folder, "simready_usd", "*.usd*")))
    if not files:
        raise SystemExit(f"pas de fichier USD dans {folder}/simready_usd")
    return files[0]


def _fan(counts):
    """Les triangles d'une suite de faces, en éventail : pour chaque triangle, ses trois coins (rangs dans la liste
    des coins du maillage) et le rang de sa face."""
    counts = np.asarray(counts, dtype=np.int64)
    starts = np.concatenate([[0], np.cumsum(counts)[:-1]])
    corners, faces = [], []
    for n in np.unique(counts):
        if n < 3:
            continue
        which = np.nonzero(counts == n)[0]
        first = starts[which]
        for i in range(1, n - 1):
            corners.append(np.stack([first, first + i, first + i + 1], axis=1))
            faces.append(which)
    if not corners:
        return np.zeros((0, 3), np.int64), np.zeros(0, np.int64)
    return np.concatenate(corners), np.concatenate(faces)


def _per_corner(values, interpolation, vertex_of_corner, face_of_corner, indices=None):
    """Une valeur par coin, quelle que soit la façon dont le fichier la range."""
    values = np.asarray(values, dtype=np.float64)
    if indices is not None and len(indices):
        values = values[np.asarray(indices, dtype=np.int64)]
    if interpolation in ("vertex", "varying"):
        return values[vertex_of_corner]
    if interpolation == "faceVarying":
        return values
    if interpolation == "uniform":
        return values[face_of_corner]
    if interpolation == "constant":
        return np.repeat(values[:1], len(vertex_of_corner), axis=0)
    raise SystemExit(f"interpolation inconnue : {interpolation}")


class Piece:
    """Des triangles d'une seule matière : trois coins par triangle, chacun avec sa place, sa normale, sa
    coordonnée de texture."""

    def __init__(self, material, positions, normals, uvs):
        self.material, self.positions, self.normals, self.uvs = material, positions, normals, uvs


def _texture(shader_input):
    """Ce qui alimente une entrée de la surface : une image (son chemin et le canal lu) ou rien."""
    if not shader_input or not shader_input.HasConnectedSource():
        return None
    source, output, _ = shader_input.GetConnectedSource()
    shader = UsdShade.Shader(source.GetPrim())
    if shader.GetIdAttr().Get() != "UsdUVTexture":
        return None
    asset = shader.GetInput("file").Get()
    if asset is None:
        return None
    path = asset.resolvedPath or asset.path
    scale, bias = shader.GetInput("scale").Get(), shader.GetInput("bias").Get()
    return {"file": path, "channel": output,
            "scale": None if scale is None else [float(x) for x in scale],
            "bias": None if bias is None else [float(x) for x in bias]}


def read_material(material):
    """Les réglages d'une matière, lus sur sa surface « UsdPreviewSurface »."""
    out = {"name": material.GetPath().name, "color": [0.8, 0.8, 0.8], "roughness": 0.5, "metallic": 0.0,
           "opacity": 1.0, "emissive": [0.0, 0.0, 0.0], "ior": 1.5, "textures": {}}
    # Le verre et les plastiques translucides ne sont décrits que par la surface d'Omniverse (« OmniGlass ») :
    # la surface de secours les donne opaques.
    native = material.ComputeSurfaceSource("mdl")
    native = native[0] if isinstance(native, tuple) else native
    kind = ""
    if native:
        kind = str(native.GetIdAttr().Get() or "")
        named = native.GetPrim().GetAttribute("info:mdl:sourceAsset:subIdentifier")
        if named and named.Get():
            kind += " " + str(named.Get())
    out["glass"] = "Glass" in kind
    surface = material.ComputeSurfaceSource()
    shader = surface[0] if isinstance(surface, tuple) else surface
    if not shader or shader.GetIdAttr().Get() != "UsdPreviewSurface":
        out["missing"] = True
        return out
    for key, name in (("color", "diffuseColor"), ("roughness", "roughness"), ("metallic", "metallic"),
                      ("opacity", "opacity"), ("emissive", "emissiveColor"), ("normal", "normal"),
                      ("occlusion", "occlusion"), ("ior", "ior")):
        entry = shader.GetInput(name)
        if not entry:
            continue
        texture = _texture(entry)
        if texture:
            out["textures"][key] = texture
            continue
        value = entry.Get()
        if value is None or key in ("normal", "occlusion"):
            continue
        out[key] = [float(x) for x in value] if hasattr(value, "__len__") else float(value)
    return out


def read(folder):
    """Les morceaux d'un modèle, un par maillage et par matière, et ses matières par nom."""
    stage = Usd.Stage.Open(root_file(folder))
    unit = float(UsdGeom.GetStageMetersPerUnit(stage))
    up = UsdGeom.GetStageUpAxis(stage)
    cache = UsdGeom.XformCache()
    pieces, materials = [], {}
    for prim in stage.Traverse(Usd.TraverseInstanceProxies()):
        if not prim.IsA(UsdGeom.Mesh):
            continue
        image = UsdGeom.Imageable(prim)
        if image.ComputeVisibility() == UsdGeom.Tokens.invisible or image.ComputePurpose() not in ("default", "render"):
            continue
        mesh = UsdGeom.Mesh(prim)
        points = mesh.GetPointsAttr().Get()
        counts = mesh.GetFaceVertexCountsAttr().Get()
        vertex_of_corner = mesh.GetFaceVertexIndicesAttr().Get()
        if not points or not counts or not vertex_of_corner:
            continue
        points = np.asarray(points, dtype=np.float64)
        counts = np.asarray(counts, dtype=np.int64)
        vertex_of_corner = np.asarray(vertex_of_corner, dtype=np.int64)
        face_of_corner = np.repeat(np.arange(len(counts)), counts)
        triangles, face_of_triangle = _fan(counts)

        # Les places, dans le monde. USD multiplie les vecteurs en ligne : p' = p · M.
        matrix = np.array(cache.GetLocalToWorldTransform(prim), dtype=np.float64)
        world = (np.c_[points, np.ones(len(points))] @ matrix)[:, :3] * unit
        linear = matrix[:3, :3]
        flipped = np.linalg.det(linear) < 0
        if mesh.GetOrientationAttr().Get() == UsdGeom.Tokens.leftHanded:
            flipped = not flipped

        # Les normales : celles du fichier, sinon celles des faces.
        primvars = UsdGeom.PrimvarsAPI(prim)
        normals = None
        stored = primvars.GetPrimvar("normals")
        if stored and stored.HasValue():
            normals = _per_corner(stored.Get(), stored.GetInterpolation(), vertex_of_corner, face_of_corner,
                                  stored.GetIndices() if stored.IsIndexed() else None)
        elif mesh.GetNormalsAttr().HasValue():
            normals = _per_corner(mesh.GetNormalsAttr().Get(), mesh.GetNormalsInterpolation(), vertex_of_corner, face_of_corner)
        corner_positions = world[vertex_of_corner]
        if normals is not None:
            normals = normals @ np.linalg.inv(linear).T
        uvs = None
        for name in ("st", "st0", "UVMap", "uv"):
            stored = primvars.GetPrimvar(name)
            if stored and stored.HasValue():
                uvs = _per_corner(stored.Get(), stored.GetInterpolation(), vertex_of_corner, face_of_corner,
                                  stored.GetIndices() if stored.IsIndexed() else None)
                break
        if uvs is None:
            uvs = np.zeros((len(vertex_of_corner), 2))

        if up == UsdGeom.Tokens.z:
            def turn(v):
                return np.stack([v[:, 0], v[:, 2], -v[:, 1]], axis=1)
            corner_positions = turn(corner_positions)
            if normals is not None:
                normals = turn(normals)
        if flipped:
            triangles = triangles[:, ::-1]
        tri_positions = corner_positions[triangles]
        if normals is None:
            face = np.cross(tri_positions[:, 1] - tri_positions[:, 0], tri_positions[:, 2] - tri_positions[:, 0])
            tri_normals = np.repeat(face[:, None, :], 3, axis=1)
        else:
            tri_normals = normals[triangles]
        length = np.linalg.norm(tri_normals, axis=2, keepdims=True)
        tri_normals = tri_normals / np.where(length > 1e-20, length, 1)
        tri_uvs = uvs[triangles]

        # La matière de chaque face : celle du maillage, ou celle de ses sous-ensembles.
        bound = UsdShade.MaterialBindingAPI(prim).ComputeBoundMaterial()[0]
        names = np.full(len(counts), bound.GetPath().pathString if bound else "", dtype=object)
        if bound:
            materials.setdefault(bound.GetPath().pathString, bound)
        for subset in UsdGeom.Subset.GetAllGeomSubsets(image):
            if subset.GetElementTypeAttr().Get() != "face":
                continue
            chosen = UsdShade.MaterialBindingAPI(subset.GetPrim()).ComputeBoundMaterial()[0]
            if not chosen:
                continue
            materials.setdefault(chosen.GetPath().pathString, chosen)
            names[np.asarray(subset.GetIndicesAttr().Get(), dtype=np.int64)] = chosen.GetPath().pathString
        for name in sorted(set(names.tolist())):
            keep = names[face_of_triangle] == name
            if keep.any():
                pieces.append(Piece(name, tri_positions[keep], tri_normals[keep], tri_uvs[keep]))
    return pieces, {path: read_material(material) for path, material in materials.items()}
