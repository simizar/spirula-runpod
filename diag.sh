set -x
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq; apt-get install -y -qq git python3-venv ninja-build g++-14 binutils file >/dev/null
B=/lfs/bin/LichtFeld-Studio
ls -la /lfs/bin | head -40; ls /lfs/lib | head -80
readelf -SW $B | grep -iE 'nv|fatbin'
python3 - <<'P'
import json
d=json.load(open('/lfs/bin/ptx_fatbin_inventory.json'))
print({k:(v if not isinstance(v,(list,dict)) else type(v).__name__) for k,v in d.items()})
for a in d.get('artifacts',[]): print(a['rel_path'],len(a['containers']),a.get('relocatable'))
P
cuobjdump -lelf $B | sort | uniq -c | sort -rn | head -40
cuobjdump -lptx $B | sed -E 's/^PTX file [0-9]+: //' | sed -E 's/.*\.(sm_|compute_)?/\1/' | sort | uniq -c | head
mkdir /x; cd /x
python3 - <<'P'
# Walk the relocatable section container by container.
import struct,subprocess,re
b='/lfs/bin/LichtFeld-Studio'
out=subprocess.run(['readelf','-SW',b],capture_output=True,text=True).stdout
d=open(b,'rb').read()
for m in re.finditer(r'\]\s+(\S*fatbin\S*|\S*nv\S*)\s+\S+\s+\S+\s+([0-9a-f]+)\s+([0-9a-f]+)',out):
    n,o,s=m[1],int(m[2],16),int(m[3],16); print('SECTION',n,hex(o),s)
    if 'rel' not in n: continue
    p=o; k=0
    while p<o+s:
        if d[p:p+4]!=struct.pack('<I',0xBA55ED50): p+=4; continue
        magic,ver,hs,sz=struct.unpack('<IHHQ',d[p:p+16]); q=p+hs; e=q+sz; ents=[]
        while q<e:
            kind,v,ehs,psz=struct.unpack('<HHIQ',d[q:q+16]); minor,major,arch=struct.unpack('<HHI',d[q+24:q+32]); flags=struct.unpack('<Q',d[q+40:q+48])[0]
            nameoff,namelen=struct.unpack('<II',d[q+32:q+40]) if ehs>=40 else (0,0)
            ents.append((('ptx','elf')[kind-1] if kind in(1,2) else kind,arch,f'{major}.{minor}',psz,hex(flags)))
            q+=ehs+psz
        print(k,hex(p),sz,ents); k+=1; p=e
P
python3 -m venv /v; /v/bin/pip install -q cmake==4.4.0
git clone -q --depth 1 --branch v0.5.5 https://github.com/MrNeRF/LichtFeld-Studio.git /src
for A in "75-virtual" "75-real;75-virtual" "75-real;80-real;86-real;89-real;90-real;100-real;120-real;120-virtual"; do
  rm -rf /t /tb; mkdir /t
  cat > /t/CMakeLists.txt <<C
cmake_minimum_required(VERSION 3.30)
project(t CXX CUDA)
find_package(CUDAToolkit REQUIRED)
set(LichtFeld-Studio_CUDA_ARCH "$A")
add_subdirectory(/src/external/popsift popsift)
file(WRITE \${CMAKE_BINARY_DIR}/m.cpp "#include <popsift/popsift.h>\nint main(){popsift::Config c; PopSift p(c,popsift::Config::ExtractingMode); return 0;}")
add_executable(m \${CMAKE_BINARY_DIR}/m.cpp)
target_link_libraries(m lfs::popsift)
C
  set +x; echo "##### ARCH $A"; set -x
  CC=gcc-14 CXX=g++-14 CUDAHOSTCXX=g++-14 CUDACXX=/usr/local/cuda/bin/nvcc /v/bin/cmake -S /t -B /tb -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_CUDA_ARCHITECTURES="$A" 2>&1 | tail -3
  time ninja -C /tb -v > /tb.log 2>&1; tail -3 /tb.log; grep -E 'dlink|device-link' /tb.log | cut -c1-700 | head -3
  cuobjdump -lelf /tb/m | sort | uniq -c | head -60; cuobjdump -lptx /tb/m | wc -l
  readelf -SW /tb/m | grep -iE 'nv'; ls -la /tb/m
  /tb/m; echo "exit $?"
done
grep -n 'nvlink\|warning' /tb.log | head
# Emulate the run-time link of the relocatable PTX for this GPU generation.
mkdir /l; cd /l; rm -rf /tb1; sed -i 's/set(LichtFeld-Studio_CUDA_ARCH .*/set(LichtFeld-Studio_CUDA_ARCH "75-virtual")/' /t/CMakeLists.txt
CC=gcc-14 CXX=g++-14 CUDACXX=/usr/local/cuda/bin/nvcc /v/bin/cmake -S /t -B /tb1 -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_CUDA_ARCHITECTURES=75-virtual >/dev/null; ninja -C /tb1 >/dev/null
for src in /lfs/bin/LichtFeld-Studio /tb1/m; do for arch in sm_86 sm_120; do
  rm -rf /l/*; cuobjdump -xptx $src >/dev/null 2>&1; ls | wc -l
  n=0; for f in *.ptx; do grep -q 'd_gauss\|d_consts' "$f" && n=$((n+1)); done; echo "files with popsift globals: $n"
  for f in $(grep -lE 'popsift|d_gauss|d_consts' *.ptx); do ptxas -c -arch=$arch "$f" -o "$f.o" 2>&1 | head -3; done
  nvlink --arch=$arch *.o -o out.$arch 2>&1 | head -20; ls -la out.* 2>/dev/null
done; done
