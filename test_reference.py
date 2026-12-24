"""Cross-check Godot results against a separate HiGHS program on all eight corners."""
import json
from pathlib import Path
import numpy as np
from scipy.optimize import linprog

def reference(case, rays=8):
    mode, mu, normal, c, corners, palms, directions, actual, slope, yaw = case
    n = np.asarray(normal)
    n /= np.linalg.norm(n)
    up = np.array([0.,1.,0.])
    a = up - n*n[1] if slope else np.array([1.,0.,0.])
    a /= np.linalg.norm(a)
    angles = np.arange(rays)[:, None]*(2*np.pi/rays)
    forces = n + mu*(a*np.cos(angles)+np.cross(n,a)*np.sin(angles))
    left, right = np.split(np.array(corners),2)
    points = np.vstack([left, left+(right-left)*.12/.53, right-(right-left)*.12/.53, right])
    force = np.tile(forces, (8,1))
    torque = np.cross(np.repeat(points, rays, axis=0), force)
    hand = np.r_[np.mean(directions,axis=0),np.cross(palms,directions).mean(axis=0)]
    A = np.vstack([np.hstack([force, torque]), hand]).T
    cost = np.zeros(A.shape[1])
    cost[-1] = 1
    solution = linprog(cost, A_eq=A, b_eq=np.r_[up,np.cross(c,up)],
                       bounds=[(0,None)]*(len(cost)-1)+[(0,None if mode else 0)],
                       method="highs", options={"primal_feasibility_tolerance":1e-7})
    assert solution.status in (0,2), solution.message
    return solution.fun*75*9.81 if solution.success else -1

if __name__ == "__main__":
    errors=[]
    for i,line in enumerate(Path("build/cases.jsonl").read_text().splitlines()):
        case=json.loads(line)
        expected=reference(case)
        if abs(expected-case[7])>.02:
            errors.append((case[0],case[1],*case[-2:],case[7],expected))
    print(i+1, "comparisons,",len(errors),"differences",errors[:5])
    assert not errors
