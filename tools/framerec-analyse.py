import sys
rows=[tuple(map(float,l.split())) for l in open(sys.argv[1]) if l.strip()]
I=1/75
# group openings: change bursts separated by >0.3s of no change
bursts=[];cur=[]
for t,d in rows:
    if d<0.3: continue
    if cur and t-cur[-1][0]>0.3: bursts.append(cur);cur=[]
    cur.append((t,d))
if cur: bursts.append(cur)
for k,b in enumerate(bursts):
    kind='open ' if k%2==0 else 'close'
    t0=b[0][0]; dur=b[-1][0]-t0
    missed=sum(round((b[i][0]-b[i-1][0])/I)-1 for i in range(1,len(b)))
    # jerk: count of reversals where change rises by >40% vs previous (stall then catch-up)
    jumps=sum(1 for i in range(1,len(b)) if b[i][1]>b[i-1][1]*1.4 and b[i][1]>1)
    print(f"{kind} {k//2}: {dur*1000:4.0f} ms, {len(b):2d} frames, missed {missed}, jumps {jumps}  "+" ".join(f"{d:.1f}" for _,d in b[:14]))
# roughness of openings: total variation of the change sequence beyond a single rise and fall
import statistics
rs=[]
for k,b in enumerate(bursts):
    if k%2: continue
    d=[x for _,x in b]
    tv=sum(abs(d[i]-d[i-1]) for i in range(1,len(d)))
    ideal=2*max(d)-d[0]-d[-1]
    rs.append((tv-ideal)/sum(d))
print("roughness(open) median %.3f  first-frame %.2f" % (statistics.median(rs[1:]) if len(rs)>1 else rs[0], statistics.median([b[0][1] for k,b in enumerate(bursts) if k%2==0])))
