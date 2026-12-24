"""Build a separate GLB for the supplied winter walker. Python 3 + numpy + scipy.
Motion data from DeepMimic/data/motions/humanoid3d_{walk,run}.txt, see docs/DeepMimic-LICENSE.txt.
"""
import json
import struct
from pathlib import Path
import numpy as np
from scipy.sparse import coo_matrix, diags
from scipy.spatial.transform import Rotation as R

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1] / 'assets/models/characters'
raw = (ROOT / 'winter_walker.glb').read_bytes()
size, = struct.unpack_from('<I', raw, 12)
doc = json.loads(raw[20:20 + size])
data = bytearray(raw[28 + size:])
nodes = doc['nodes']
skin = doc['skins'][0]
by_name = {n['name']: i for i, n in enumerate(nodes)}
attrs = doc['meshes'][0]['primitives'][0]['attributes']


def read(index, dtype, width):
    a = doc['accessors'][index]
    v = doc['bufferViews'][a['bufferView']]
    assert 'byteStride' not in v
    return np.frombuffer(data, dtype, a['count'] * width,
                         v.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(-1, width).copy()


def append(array, kind, component=5126):
    data.extend(bytes(-len(data) % 4))
    view = dict(buffer=0, byteOffset=len(data), byteLength=array.nbytes)
    data.extend(array.tobytes())
    a = dict(bufferView=len(doc['bufferViews']), componentType=component,
             count=len(array), type=kind)
    if kind == 'SCALAR':
        a.update(min=[float(array.min())], max=[float(array.max())])
    doc['bufferViews'].append(view)
    doc['accessors'].append(a)
    return len(doc['accessors']) - 1


# Rest frames are computed from the actual inverse binds, including shoulder rolls.
bind = read(skin['inverseBindMatrices'], '<f', 16).reshape(-1, 4, 4).transpose(0, 2, 1)
rest = {nodes[i]['name']: np.linalg.inv(b) for i, b in zip(skin['joints'], bind)}
assert len(rest) == 17 and doc['accessors'][attrs['JOINTS_0']]['componentType'] == 5121
p = read(attrs['POSITION'], '<f', 3)
x, y, z = p.T
j = read(attrs['JOINTS_0'], 'u1', 4)
w = read(attrs['WEIGHTS_0'], '<f', 4)
weights = np.zeros((len(p), len(rest) + 9))
np.add.at(weights, (np.arange(len(p))[:, None], j), w)
matrices = list(bind)


def smooth(a, b, t):
    u = np.clip((t - a) / (b - a), 0., 1.)
    return u * u * (3 - 2 * u)


def joint(name, parent, pivot, mask):
    frame = np.eye(4)
    frame[:3, 3] = pivot
    local = np.linalg.inv(rest[parent]) @ frame
    rest[name] = frame
    nodes[by_name[parent]].setdefault('children', []).append(len(nodes))
    by_name[name] = len(nodes)
    skin['joints'].append(len(nodes))
    nodes.append(dict(name=name, translation=local[:3, 3].tolist(),
                      rotation=R.from_matrix(local[:3, :3]).as_quat().tolist()))
    weights[:] *= 1.0 - mask[:, None]
    weights[:, len(matrices)] = mask
    matrices.append(np.linalg.inv(frame))


# Continuous masks in rest space preserve duplicated vertices along UV seams.
arm_zone = smooth(.57, 1.00, y) * (1 - .83 * smooth(.05, .42, z))
arm_ids = [index for index, node in enumerate(skin['joints'])
           if 'arm_' in nodes[node]['name'] or 'hand_' in nodes[node]['name']]
body_share = weights[:, arm_ids].sum(axis=1) * (1 - arm_zone)
weights[:, arm_ids] *= arm_zone[:, None]
weights[:, 0] += body_share
for s, sign in [('l', -1), ('r', 1)]:
    side = sign * x
    hem = smooth(.84, .49, y) * smooth(.12, .36, z + .4 * side) * smooth(-.06, .12, side)
    joint('hem_' + s, 'hips', (.12 * sign, .79, .05), hem * .76)
    sleeve = smooth(.12, .29, side) * arm_zone * smooth(1.34, 1.04, y)
    joint('silk_' + s, 'lower_arm_' + s, (.22 * sign, 1.06, .0), sleeve * .83)
    tail = smooth(.24, .50, np.maximum(z, side * .78)) * smooth(.45, .73, y)
    joint('ribbon_' + s, 'spine', (.31 * sign, .94, .18),
          smooth(.14, .32, side) * smooth(.46, .73, y) * smooth(1.27, .97, y) * tail * .92)
hair = smooth(1.04, 1.21, y) * smooth(.065, .22, z) * smooth(1.65, 1.41, y)
joint('locks', 'head', (.0, 1.50, .07), hair)
joint('locks_tip', 'locks', (.09, 1.37, .24), hair * smooth(.22, .43, z))
joint('train', 'hips', (.0, .74, .12), smooth(.20, .43, z) * smooth(.73, .44, y) * .76)
points, inverse = np.unique(p.round(5), axis=0, return_inverse=True)
inverse = inverse.ravel()
faces = inverse[read(doc['meshes'][0]['primitives'][0]['indices'], '<u2', 1).reshape(-1, 3)]
edges = coo_matrix((np.ones(faces.size), (faces.ravel(), np.roll(faces, 1, axis=1).ravel())),
                   shape=(len(points), len(points))).tocsr()
edges = edges.maximum(edges.T)
average = diags(1 / np.maximum(np.asarray(edges.sum(axis=1)).ravel(), 1)) @ edges
merged = np.zeros((len(points), weights.shape[1]))
np.add.at(merged, inverse, weights)
merged /= np.bincount(inverse)[:, None]
blend = (.53 * smooth(.38, .68, points[:, 1]) * smooth(1.50, 1.14, points[:, 1]))[:, None]
for iteration in range(7):
    merged += blend * (average @ merged - merged)
weights = merged[inverse]
shoe = smooth(-.05, -.115, z) * smooth(.59, .21, y) * smooth(.19, .095, abs(x - .045))
weights *= 1 - shoe[:, None]
boot = smooth(.17, .08, y)
weights[:, skin['joints'].index(by_name['foot_r'])] += shoe * boot
weights[:, skin['joints'].index(by_name['shin_r'])] += shoe * (1 - boot)
ids = np.argsort(-weights, axis=1)[:, :4]
w4 = np.take_along_axis(weights, ids, axis=1)
assert np.all(w4.sum(axis=1) > .001) and np.all(weights.sum(axis=0)[17:] > 1)
attrs['JOINTS_0'] = append(ids.astype('u1'), 'VEC4', 5121)
attrs['WEIGHTS_0'] = append((w4 / w4.sum(axis=1)[:, None]).astype('<f'), 'VEC4')
skin['inverseBindMatrices'] = append(np.array(matrices, dtype='<f').transpose(0, 2, 1), 'MAT4')


def motion(src, name):
    frames = np.array(json.loads((HERE / (src + '.txt')).read_text())['Frames'])
    # Match the right heel strike between clips before blending. Wrap at exactly 1 stride.
    first = np.argmax(frames[:-1, 19] - .35 * abs(frames[:-1, 20]))
    frames = np.roll(frames[:-1], -first, axis=0)
    frames = np.vstack((frames, frames[0]))
    seconds = append(np.linspace(0, 1, len(frames), dtype='<f'), 'SCALAR')
    clip = dict(name=name, channels=[], samplers=[])
    doc['animations'].append(clip)

    def channel(bone, path, values):
        target = dict(node=by_name[bone], path=path)
        clip['channels'].append(dict(sampler=len(clip['samplers']), target=target))
        output = append(values.astype('<f'), 'VEC3' if path == 'translation' else 'VEC4')
        clip['samplers'].append(dict(input=seconds, output=output, interpolation='LINEAR'))

    def swing(i):
        # DeepMimic forward +X maps to Godot -Z. Axial rotation is limited for the long skirt.
        return R.from_quat(frames[:, [i+1, i+2, i+3, i]]).as_rotvec()[:, [2, 1, 0]] * [1, 1, -1]

    def hinge(i):
        return np.column_stack((frames[:, i], np.zeros((len(frames), 2))))

    def pose(bone, rot):
        basis = R.from_matrix(rest[bone][:3, :3])
        neutral = R.from_quat(nodes[by_name[bone]].get('rotation', [0, 0, 0, 1]))
        q = (neutral * basis.inv() * R.from_rotvec(rot) * basis).as_quat()
        channel(bone, 'rotation', q)

    pos = np.zeros((len(frames), 3))
    pos[:, 1] = .869 + (frames[:, 2] - frames[:, 2].mean()) * .66
    pos[:, 0] = (frames[:, 3] - frames[:, 3].mean()) * .55
    channel('hips', 'translation', pos)
    pelvis = swing(4) * [.30, .72, .52]
    pose('hips', pelvis)
    pose('spine', swing(8) * .28)
    pose('chest', swing(8) * .48)
    pose('neck', -pelvis * .30)
    pose('head', -pelvis * .30 + swing(12) * .6)
    for s, i in [('r', 16), ('l', 30)]:
        gain = .83 if src == 'walk' else .65
        pose('thigh_' + s, swing(i) * [gain, .27, .31] + swing(4) * [.36, 0, 0])
        pose('shin_' + s, hinge(i+4) * gain)
        pose('foot_' + s, swing(i+5) * [gain, .24, .25])
        pose('upper_arm_' + s, swing(i+9) * [.54, .12, .16])
        pose('lower_arm_' + s, hinge(i+13) * .48)


motion('walk', 'LakeWalk')
motion('run', 'LakeRun')
doc['buffers'][0]['byteLength'] = len(data)
payload = json.dumps(doc, separators=(',', ':')).encode()
payload += b' ' * (-len(payload) % 4)
header = struct.pack('<4sIII4s', b'glTF', 2, 28 + len(payload) + len(data), len(payload), b'JSON')
(ROOT / 'winter_performer.glb').write_bytes(header + payload + struct.pack('<I4s', len(data), b'BIN\0') + data)
print(len(matrices), 'joints,', len(doc['animations']), 'clips')
