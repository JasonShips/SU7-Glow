"""A fit coupon only. Millimetres. cp39 + cadquery-ocp 7.7.2.0."""
from pathlib import Path
from math import pi, isclose
from OCP.gp import gp_Pnt, gp_Ax2, gp_Dir
from OCP.BRepPrimAPI import BRepPrimAPI_MakeBox as Box, BRepPrimAPI_MakeCylinder as Cylinder
from OCP.BRepAlgoAPI import BRepAlgoAPI_Cut as Cut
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
t=6.0
s=Box(gp_Pnt(0,0,0),32.,9.,t).Shape()
bores=[(4.+i*4,4.5,(135+i*5)/100) for i in range(7)]
for x,y,d in [(0,4.5,3.)]+bores:
    axis=gp_Ax2(gp_Pnt(x,y,-1),gp_Dir(0,0,1))
    s=Cut(s,Cylinder(axis,d/2,t+2).Shape()).Shape()
volume=(32*9-pi*(1.5**2/2+sum((d/2)**2 for x,y,d in bores)))*t
def check(s):
    assert BRepCheck_Analyzer(s).IsValid()
    p=GProp_GProps();BRepGProp.VolumeProperties_s(s,p)
    assert isclose(p.Mass(),volume,abs_tol=1e-5)
check(s)
path=str(out/'R75-fit.step')
w=STEPControl_Writer();w.Transfer(s,STEPControl_AsIs);assert w.Write(path)==IFSelect_RetDone
r=STEPControl_Reader();assert r.ReadFile(path)==IFSelect_RetDone;r.TransferRoots();check(r.OneShape())
mesh=BRepMesh_IncrementalMesh(s,0.005,False,0.10,False);assert mesh.IsDone()
f=out/'R75-fit.stl'; writer=StlAPI_Writer();writer.ASCIIMode=False;assert writer.Write(s,str(f))
data=f.read_bytes();edges=Counter();verts=set()
for tri in struct.iter_unpack('<12fH',data[84:]):
    v=[tri[k:k+3] for k in (3,6,9)]
    verts.update(v)
    for a,b in zip(v,v[1:]+v[:1]):edges[a,b]+=1
assert all(a!=b and n==1 and edges[b,a]==1 for (a,b),n in edges.items())
assert len(verts)-len(edges)//2+len(edges)//3==2-2*len(bores)
for x,y,d in bores:
    ring=[a for a,b,z in verts if abs((a-x)**2+(b-y)**2-(d/2)**2)<1e-4 and z==0]
    assert len(ring)>=50 and abs(max(ring)-min(ring)-d)<.001
print('STEP reimport and volume OK; STL manifold and hole diameters OK',bores)
