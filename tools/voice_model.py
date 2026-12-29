# makes assets/models/voice/emotion.onnx runnable on ONNX Runtime 1.15, which lacks ConvInteger:
# replaces each ConvInteger -> Cast -> Mul(scale) with a float Conv on the unquantized input
# usage: python3 tools/voice_model.py <quantized model from the old app> <out.onnx>  (needs onnx and numpy)
import sys, collections, numpy as np, onnx
from onnx import numpy_helper, helper
src, dst = sys.argv[1], sys.argv[2]
m = onnx.load(src); g = m.graph
init = {t.name: t for t in g.initializer}
prod = {o: n for n in g.node for o in n.output}
cons = collections.defaultdict(list)
for n in g.node:
    for i in n.input: cons[i].append(n)
drop, add = set(), []
for n in [n for n in g.node if n.op_type == 'ConvInteger']:
    xq, wq, _, wzp = n.input
    x = prod[xq].input[0]
    cast = cons[n.output[0]][0]; mul = cons[cast.output[0]][0]
    scales = prod[[i for i in mul.input if i != cast.output[0]][0]]
    wscale = [i for i in scales.input if i in init][0]
    w = (numpy_helper.to_array(init[wq]).astype(np.float32) - numpy_helper.to_array(init[wzp]).astype(np.float32).reshape(-1, *[1] * (numpy_helper.to_array(init[wq]).ndim - 1))) * numpy_helper.to_array(init[wscale]).astype(np.float32).reshape(-1, *[1] * (numpy_helper.to_array(init[wq]).ndim - 1))
    name = wq.replace('_quantized', '_float')
    g.initializer.append(numpy_helper.from_array(w.astype(np.float32), name))
    add.append(helper.make_node('Conv', [x, name], [mul.output[0]], name=n.name + '_float', **{a.name: helper.get_attribute_value(a) for a in n.attribute}))
    drop |= {id(n), id(cast), id(mul)}
nodes = [n for n in g.node if id(n) not in drop] + add
# drop nodes whose outputs nobody reads, repeatedly
outs = {o.name for o in g.output}
while True:
    used = {i for n in nodes for i in n.input} | outs
    keep = [n for n in nodes if any(o in used for o in n.output)]
    if len(keep) == len(nodes): break
    nodes = keep
used = {i for n in nodes for i in n.input}
del g.node[:]
# keep a valid topological order
order, ready, pending = [], {i.name for i in g.input} | {t.name for t in g.initializer} | {''}, list(nodes)
while pending:
    for n in list(pending):
        if all(i in ready for i in n.input):
            order.append(n); ready |= set(n.output); pending.remove(n)
g.node.extend(order)
keepinit = [t for t in g.initializer if t.name in used]
del g.initializer[:]; g.initializer.extend(keepinit)
onnx.checker.check_model(m)
onnx.save(m, dst)
print('replaced', len(add), 'convs')
