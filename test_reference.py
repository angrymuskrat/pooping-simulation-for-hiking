"""Cross-check Godot results against a separate HiGHS program on all eight corners."""
import json
from pathlib import Path
import numpy as np
from scipy.optimize import linprog

def reference(case):
    mode, mu, normal, c, corners, palms, directions, actual, slope, yaw, palm_mu, hook, rays, kg = case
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
    if mode >= 2:
        # Independent outer approximation of the two circular cones.
        eq = np.zeros((6, len(force)+4))
        eq[:, :-4] = np.hstack([force, torque]).T
        eq[:, -4:-1] = np.vstack([np.eye(3), np.cross(np.mean(palms, axis=0), np.eye(3)).T])
        cost = np.zeros(eq.shape[1])
        cost[-1] = 1
        bounds = [(0, None)]*len(force)+[(None, None),(0,None),(None,None),(0,None)]
        cuts, limits = [], []
        for _ in range(100):
            sol = linprog(cost, A_eq=eq, b_eq=np.r_[up,np.cross(c,up)],
                          A_ub=np.pad(cuts, ((0,0),(len(force),0))) if cuts else None,
                          b_ub=limits or None, bounds=bounds, method="highs",
                          options={"primal_feasibility_tolerance":1e-9})
            if sol.status == 2:
                return -1
            assert sol.success, sol.message
            h = sol.x[-4:-1]
            norm = np.linalg.norm(h)
            shear = np.hypot(h[0],h[2])
            if norm-sol.fun <= 1e-7 and shear-palm_mu*h[1]-hook/(kg*9.81) <= 1e-9:
                return norm*kg*9.81
            if norm-sol.fun > 1e-7:
                cuts.append([*(h/norm), -1])
                limits.append(0)
            if shear-palm_mu*h[1]-hook/(kg*9.81) > 1e-9:
                cuts.append([h[0]/shear, -palm_mu, h[2]/shear, 0])
                limits.append(hook/(kg*9.81))
        raise AssertionError("rock reference failed to converge")
    hand = np.r_[np.mean(directions,axis=0),np.cross(palms,directions).mean(axis=0)]
    A = np.vstack([np.hstack([force, torque]), hand]).T
    cost = np.zeros(A.shape[1])
    cost[-1] = 1
    solution = linprog(cost, A_eq=A, b_eq=np.r_[up,np.cross(c,up)],
                       bounds=[(0,None)]*(len(cost)-1)+[(0,None if mode else 0)],
                       method="highs", options={"primal_feasibility_tolerance":1e-7})
    assert solution.status in (0,2), solution.message
    return solution.fun*kg*9.81 if solution.success else -1

if __name__ == "__main__":
    errors=[]
    for i,line in enumerate(Path("build/cases.jsonl").read_text().splitlines()):
        case=json.loads(line)
        expected=reference(case)
        if abs(expected-case[7])>.02:
            errors.append((case[0],case[1],*case[8:],case[7],expected))
    print(i+1, "comparisons,",len(errors),"differences",errors[:5])
    assert not errors
