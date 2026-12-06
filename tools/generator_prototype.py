import random, json, sys
N,E,S,W=1,2,4,8
DIRS={N:(0,1),E:(1,0),S:(0,-1),W:(-1,0)}
OPP={N:S,E:W,S:N,W:E}
LO,HI=1,23

def make_pieces(n,rng):
    # random spanning tree on grid -> guaranteed solvable door set
    cells={(12,12)}; doors={(12,12):0}
    while len(cells)<n:
        c=rng.choice(sorted(cells)); d=rng.choice(list(DIRS))
        nc=(c[0]+DIRS[d][0],c[1]+DIRS[d][1])
        if nc in cells or not(LO<=nc[0]<=HI and LO<=nc[1]<=HI): continue
        cells.add(nc); doors[nc]=OPP[d]; doors[c]|=d
    out=[]
    for i,(c,m) in enumerate(sorted(doors.items())):
        out.append(dict(id=f"R{i:02d}",doors=m,pinned=(c==(12,12)),pos=c if c==(12,12) else None,mandatory=(i%7==0)))
    return out

def build(pieces,rng,max_attempts=20):
    for attempt in range(max_attempts):
        pos={p["id"]:(tuple(p["pos"]) if p["pinned"] else None) for p in pieces}
        by={p["id"]:p for p in pieces}
        imp={p["id"]:set() for p in pieces}
        occ=lambda:{v:k for k,v in pos.items() if v}
        only_singles=False
        guard=0
        while True:
            guard+=1
            if guard>5000: break
            o=occ()
            def sockets(pid):
                p=by[pid];c=pos[pid];r=[]
                for d,(dx,dy) in DIRS.items():
                    if p["doors"]&d and d not in imp[pid] and (c[0]+dx,c[1]+dy) not in o: r.append(d)
                return r
            solv=[pid for pid in pos if pos[pid] and sockets(pid)]
            if not solv and not only_singles:
                only_singles=True
                for k in imp: imp[k].clear()
                continue
            if not solv: break
            pid=rng.choice(solv); d=rng.choice(sockets(pid))
            # "final one": last placed piece with an open socket in this direction
            last=all(not(d in sockets(q)) or q==pid for q in pos if pos[q])
            forbid = last and not only_singles
            tgt=(pos[pid][0]+DIRS[d][0],pos[pid][1]+DIRS[d][1])
            if not(LO<=tgt[0]<=HI and LO<=tgt[1]<=HI): imp[pid].add(d); continue
            def mostly(p):
                if pos[p["id"]]: return False
                m=p["doors"]
                if bin(m).count("1")==1 and forbid and not p["mandatory"]: return False
                return bool(m&OPP[d])
            def fully(p):
                if not mostly(p): return False
                for dd,(dx,dy) in DIRS.items():
                    nb=o.get((tgt[0]+dx,tgt[1]+dy))
                    if nb:
                        has=bool(p["doors"]&dd); nbhas=bool(by[nb]["doors"]&OPP[dd])
                        if has!=nbhas: return False
                return True
            c=[p for p in pieces if fully(p)] or [p for p in pieces if mostly(p)]
            if not c: imp[pid].add(d); continue
            pos[rng.choice(c)["id"]]=tgt
        if all(pos[p["id"]] for p in pieces if p["mandatory"]): return pos,attempt
    return None,max_attempts

if __name__=="__main__":
    ok=0;total=300;att=[]
    for s in range(total):
        rng=random.Random(s)
        pcs=make_pieces(24,rng)
        pos,a=build(pcs,rng)
        if pos: ok+=1;att.append(a)
    print("success",ok,"/",total,"avg attempts",sum(att)/max(1,len(att)))
    json.dump(make_pieces(24,random.Random(7)),open("demo_pieces.json","w"))
