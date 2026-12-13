"""Dry-fit sight gauge in mm. CPython 3.9 + cadquery-ocp 7.7.2.0.
PCB back facing up, cables north. Export is flipped around X for support-free printing.
"""
from pathlib import Path
from math import pi, isclose
from OCP.gp import gp_Pnt, gp_Ax2, gp_Dir
from OCP.BRepPrimAPI import BRepPrimAPI_MakeBox as Box, BRepPrimAPI_MakeCylinder as Cylinder
from OCP.BRepAlgoAPI import BRepAlgoAPI_Fuse as Fuse, BRepAlgoAPI_Cut as Cut
from OCP.BRepCheck import BRepCheck_Analyzer
from OCP.BRepMesh import BRepMesh_IncrementalMesh
from OCP.BRepGProp import BRepGProp
from OCP.GProp import GProp_GProps
from OCP.STEPControl import STEPControl_Writer, STEPControl_Reader, STEPControl_AsIs
from OCP.IFSelect import IFSelect_RetDone
from OCP.StlAPI import StlAPI_Writer
import struct
from collections import Counter
out=Path(__file__).resolve().parent
L,X,Y=15.0,1.8,7.4
# Change these four offsets after checking each pad; reference TP5.
offsets=[0,L/6,2*L/6,5*L/6]
d=1.6  # sight holes only, not a probe fit
width,depth,thick=19.,11.,1.2
lip_width,lip_depth,lip_height=15.,2.,0.8
places=[(X+p,depth-Y) for p in offsets]
assert all(d/2<x<width-d/2 and d/2<y<depth-d/2 for x,y in places)
assert min(b-a for a,b in zip(offsets,offsets[1:]))>d
def block(x,y,z,w,h,t):
    return Box(gp_Pnt(x,y,z),w,h,t).Shape()
s=block(0,0,0,width,depth,thick)
lip=block(0,depth,0,lip_width,lip_depth,thick+lip_height)
op=Fuse(s,lip);op.SimplifyResult();s=op.Shape()
for x,y in places:
    axis=gp_Ax2(gp_Pnt(x,y,-1),gp_Dir(0,0,1))
    s=Cut(s,Cylinder(axis,d/2,thick+2).Shape()).Shape()
volume=width*depth*thick + lip_width*lip_depth*(thick+lip_height)-len(places)*pi*(d/2)**2*thick
def verify(shape):
    assert BRepCheck_Analyzer(shape).IsValid()
    prop=GProp_GProps();BRepGProp.VolumeProperties_s(shape,prop)
    assert isclose(prop.Mass(),volume,abs_tol=1e-5)
verify(s)
step=str(out/'TP-gauge.step')
w=STEPControl_Writer();w.Transfer(s,STEPControl_AsIs);assert w.Write(step)==IFSelect_RetDone
r=STEPControl_Reader(); assert r.ReadFile(step)==IFSelect_RetDone;r.TransferRoots();verify(r.OneShape())
m=BRepMesh_IncrementalMesh(s,0.005,False,0.10,False);assert m.IsDone()
f=out/'TP-gauge.stl'; stl=StlAPI_Writer();stl.ASCIIMode=False;assert stl.Write(s,str(f))
data=f.read_bytes();edges=Counter();verts=set()
for tri in struct.iter_unpack('<12fH',data[84:]):
    v=[tri[k:k+3] for k in (3,6,9)]
    verts.update(v)
    for a,b in zip(v,v[1:]+v[:1]):edges[a,b]+=1
assert all(a!=b and n==1 and edges[b,a]==1 for (a,b),n in edges.items())
assert len(verts)-len(edges)//2+len(edges)//3==2-2*len(places)
for x,y in places:
    ring=[(a,b) for a,b,z in verts if abs((a-x)**2+(b-y)**2-(d/2)**2)<1e-4 and z==0]
    assert len(ring)>=50
    for vals,real in zip(zip(*ring),(x,y)):assert abs((max(vals)+min(vals))/2-real)<.001
print('STEP roundtrip, STL closed manifold, 4 bores verified. Volume',round(volume,4),'mm^3. Board xy:', [(x,depth-y) for x,y in places])
