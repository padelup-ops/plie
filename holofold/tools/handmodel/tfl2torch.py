"""Relit un modèle TFLite (les deux modèles de main de MediaPipe) et le rejoue en PyTorch, opération par opération,
pour le comparer au moteur TFLite puis le convertir en Core ML. Ne connaît que les opérations de ces deux modèles."""
import numpy as np
import torch
import torch.nn.functional as F
import tflite
from tflite.Model import Model

OPS = {v: k for k, v in tflite.BuiltinOperator.__dict__.items() if not k.startswith('_')}
NP = {tflite.TensorType.FLOAT32: np.float32, tflite.TensorType.FLOAT16: np.float16, tflite.TensorType.INT32: np.int32,
      tflite.TensorType.INT64: np.int64}


def same_pad(size, k, s, d=1):
    out = -(-size // s)
    total = max(0, (out - 1) * s + (k - 1) * d + 1 - size)
    return total // 2, total - total // 2


def act(x, code):
    if code == tflite.ActivationFunctionType.NONE:
        return x
    if code == tflite.ActivationFunctionType.RELU:
        return F.relu(x)
    if code == tflite.ActivationFunctionType.RELU6:
        return F.relu6(x)
    raise NotImplementedError(code)


class Net(torch.nn.Module):
    def __init__(self, path):
        super().__init__()
        buf = open(path, 'rb').read()
        self.m = Model.GetRootAsModel(buf, 0)
        self.g = self.m.Subgraphs(0)
        self.consts = {}
        self.params = torch.nn.ParameterDict()
        self.inputs = [self.g.Inputs(i) for i in range(self.g.InputsLength())]
        self.outputs = [self.g.Outputs(i) for i in range(self.g.OutputsLength())]
        self.summary = []

    def const(self, i):
        """Un tenseur constant (poids), en float32 ; None s'il est calculé."""
        if i in self.consts:
            return self.consts[i]
        t = self.g.Tensors(i)
        b = self.m.Buffers(t.Buffer())
        if b is None or b.DataLength() == 0:
            return None
        a = np.frombuffer(b.DataAsNumpy().tobytes(), dtype=NP[t.Type()]).reshape(t.ShapeAsNumpy())
        self.consts[i] = a
        return a

    def weight(self, name, a):
        key = name.replace('.', '_')
        if key not in self.params:
            self.params[key] = torch.nn.Parameter(torch.from_numpy(np.ascontiguousarray(a.astype(np.float32))), requires_grad=False)
        return self.params[key]

    def forward(self, x):
        g, m = self.g, self.m
        val = {self.inputs[0]: x}          # x est déjà en NCHW
        four = {self.inputs[0]: True}      # vrai : tenseur à 4 dimensions rangé en NCHW
        for k in range(g.OperatorsLength()):
            op = g.Operators(k)
            code = m.OperatorCodes(op.OpcodeIndex())
            name = OPS[max(code.BuiltinCode(), code.DeprecatedBuiltinCode())]
            ins = [op.Inputs(i) for i in range(op.InputsLength())]
            out = op.Outputs(0)

            def get(i):
                return val[i] if i in val else None

            if name == 'DEQUANTIZE':
                self.consts[out] = self.const(ins[0]).astype(np.float32)
                continue
            opt = op.BuiltinOptions()
            if name in ('CONV_2D', 'DEPTHWISE_CONV_2D'):
                if name == 'CONV_2D':
                    o = tflite.Conv2DOptions(); o.Init(opt.Bytes, opt.Pos)
                else:
                    o = tflite.DepthwiseConv2DOptions(); o.Init(opt.Bytes, opt.Pos)
                xin = get(ins[0])
                w = self.const(ins[1])
                b = self.const(ins[2]) if len(ins) > 2 and ins[2] >= 0 else None
                if name == 'CONV_2D':
                    wt = np.transpose(w, (0, 3, 1, 2)); groups = 1
                else:
                    wt = np.transpose(w, (3, 0, 1, 2)); groups = int(xin.shape[1])
                    assert wt.shape[0] == groups * o.DepthMultiplier()
                kh, kw = wt.shape[2], wt.shape[3]
                sh, sw, dh, dw = o.StrideH(), o.StrideW(), o.DilationHFactor(), o.DilationWFactor()
                if o.Padding() == tflite.Padding.SAME:
                    pt, pb = same_pad(int(xin.shape[2]), kh, sh, dh)
                    pl, pr = same_pad(int(xin.shape[3]), kw, sw, dw)
                    if pt or pb or pl or pr:
                        xin = F.pad(xin, (pl, pr, pt, pb))
                y = F.conv2d(xin, self.weight(f'w{k}', wt), None if b is None else self.weight(f'b{k}', b),
                             stride=(sh, sw), dilation=(dh, dw), groups=groups)
                val[out] = act(y, o.FusedActivationFunction()); four[out] = True
            elif name == 'PRELU':
                a = self.const(ins[1]).reshape(-1)
                val[out] = F.prelu(get(ins[0]), self.weight(f'a{k}', a)); four[out] = True
            elif name == 'ADD':
                o = tflite.AddOptions(); o.Init(opt.Bytes, opt.Pos)
                a, b = get(ins[0]), get(ins[1])
                assert a is not None and b is not None
                val[out] = act(a + b, o.FusedActivationFunction()); four[out] = four.get(ins[0], False)
            elif name == 'MAX_POOL_2D':
                o = tflite.Pool2DOptions(); o.Init(opt.Bytes, opt.Pos)
                xin = get(ins[0])
                kh, kw, sh, sw = o.FilterHeight(), o.FilterWidth(), o.StrideH(), o.StrideW()
                if o.Padding() == tflite.Padding.SAME:
                    pt, pb = same_pad(int(xin.shape[2]), kh, sh); pl, pr = same_pad(int(xin.shape[3]), kw, sw)
                    assert pt == pb == pl == pr == 0, 'max_pool avec bourrage'
                val[out] = act(F.max_pool2d(xin, (kh, kw), (sh, sw)), o.FusedActivationFunction()); four[out] = True
            elif name == 'PAD':
                p = self.const(ins[1]).astype(int)          # NHWC : [[n],[h],[w],[c]]
                assert p.shape == (4, 2) and not p[0].any()
                val[out] = F.pad(get(ins[0]), (int(p[2][0]), int(p[2][1]), int(p[1][0]), int(p[1][1]), int(p[3][0]), int(p[3][1])))
                four[out] = True
            elif name == 'RESIZE_BILINEAR':
                o = tflite.ResizeBilinearOptions(); o.Init(opt.Bytes, opt.Pos)
                size = [int(v) for v in self.const(ins[1])]
                xin = get(ins[0])
                self.summary.append(('resize', size, o.AlignCorners(), o.HalfPixelCenters()))
                assert not o.AlignCorners()
                if o.HalfPixelCenters():
                    val[out] = F.interpolate(xin, size=size, mode='bilinear', align_corners=False)
                else:
                    # Convention d'origine de TensorFlow (ni coins alignés, ni demi-pixel) : pour un doublement exact,
                    # chaque point de sortie pair recopie l'entrée, chaque impair est la moyenne avec le suivant.
                    assert size[0] == 2 * xin.shape[2] and size[1] == 2 * xin.shape[3]
                    nxt_h = torch.cat([xin[:, :, 1:, :], xin[:, :, -1:, :]], dim=2)
                    rows = torch.stack([xin, (xin + nxt_h) / 2], dim=3).reshape(xin.shape[0], xin.shape[1], size[0], xin.shape[3])
                    nxt_w = torch.cat([rows[:, :, :, 1:], rows[:, :, :, -1:]], dim=3)
                    val[out] = torch.stack([rows, (rows + nxt_w) / 2], dim=4).reshape(xin.shape[0], xin.shape[1], size[0], size[1])
                four[out] = True
            elif name == 'RESHAPE':
                shape = [int(v) for v in g.Tensors(out).ShapeAsNumpy()]
                xin = get(ins[0])
                if four.get(ins[0], False):
                    xin = xin.permute(0, 2, 3, 1)
                val[out] = xin.reshape(shape); four[out] = False
                assert len(shape) != 4
            elif name == 'CONCATENATION':
                o = tflite.ConcatenationOptions(); o.Init(opt.Bytes, opt.Pos)
                parts = [get(i) for i in ins]
                assert not four.get(ins[0], False)
                val[out] = act(torch.cat(parts, dim=o.Axis()), o.FusedActivationFunction()); four[out] = False
            elif name == 'MEAN':
                o = tflite.ReducerOptions(); o.Init(opt.Bytes, opt.Pos)
                axes = sorted(int(v) for v in self.const(ins[1]).reshape(-1))
                assert axes == [1, 2] and four.get(ins[0], False)
                y = get(ins[0]).mean(dim=(2, 3), keepdim=o.KeepDims())
                val[out] = y; four[out] = bool(o.KeepDims())
            elif name == 'FULLY_CONNECTED':
                o = tflite.FullyConnectedOptions(); o.Init(opt.Bytes, opt.Pos)
                xin = get(ins[0])
                w = self.const(ins[1]); b = self.const(ins[2]) if len(ins) > 2 and ins[2] >= 0 else None
                xin = xin.reshape(1, -1)       # [1, C, 1, 1] ou [1, C] : même ordre qu'en NHWC
                y = F.linear(xin, self.weight(f'w{k}', w), None if b is None else self.weight(f'b{k}', b))
                val[out] = act(y, o.FusedActivationFunction()); four[out] = False
                assert not o.KeepNumDims()
            elif name == 'LOGISTIC':
                val[out] = torch.sigmoid(get(ins[0])); four[out] = four.get(ins[0], False)
            else:
                raise NotImplementedError(name)
        return tuple(val[o] for o in self.outputs)
