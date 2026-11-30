import sys,collections,statistics as st
d=collections.defaultdict(lambda: collections.defaultdict(list))
for l in open(sys.argv[1]):
    t,k,v=l.split(); d[k][t].append(float(v))
rows=[]
for k,m in d.items():
    i=[x for x in m['idle'] if x!=0]; L=[x for x in m['load'] if x!=0]
    zi=m['idle'].count(0); zl=m['load'].count(0)
    mi=st.mean(i) if i else 0; ml=st.mean(L) if L else 0
    rows.append((ml-mi,k,mi,ml,max(m['load']),zi,zl,len(set(m['idle']+m['load']))))
rows.sort(reverse=True)
for r in rows: print("%s d=%+6.1f idle=%5.1f load=%5.1f max=%5.1f zeroI=%d zeroL=%d uniq=%d"%(r[1],r[0],r[2],r[3],r[4],r[5],r[6],r[7]))
