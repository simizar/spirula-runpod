set -ex
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq; apt-get install -y -qq git python3-venv ninja-build g++-14 binutils >/dev/null
python3 -m venv /v; /v/bin/pip install -q cmake==4.4.0
git clone -q --depth 1 --branch v0.5.5 https://github.com/MrNeRF/LichtFeld-Studio.git /src
mkdir -p /w/out
for V in "old:75-virtual" "new:75-real;80-real;86-real;89-real;90-real;100-real;120-real"; do
  N=${V%%:*}; A=${V#*:}; rm -rf /t; mkdir /t; cp /w/test.cpp /t/
  cat > /t/CMakeLists.txt <<C
cmake_minimum_required(VERSION 3.30)
project(t CXX CUDA)
find_package(CUDAToolkit REQUIRED)
set(LichtFeld-Studio_CUDA_ARCH "$A")
add_subdirectory(/src/external/popsift popsift)
file(WRITE \${CMAKE_BINARY_DIR}/k.cu "__global__ void k(int*p){*p=1;} void run_k(int*p){k<<<1,1>>>(p);}")
add_library(k OBJECT \${CMAKE_BINARY_DIR}/k.cu)
set_target_properties(k PROPERTIES CUDA_ARCHITECTURES 75-virtual)
add_executable(popsift-$N test.cpp \$<TARGET_OBJECTS:k>)
target_link_libraries(popsift-$N lfs::popsift)
C
  CC=gcc-14 CXX=g++-14 CUDACXX=/usr/local/cuda/bin/nvcc /v/bin/cmake -S /t -B /tb-$N -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_SKIP_RPATH=ON -DCMAKE_CUDA_ARCHITECTURES=75-virtual | tail -1
  ninja -C /tb-$N > /tb.log 2>&1 || { tail -30 /tb.log; exit 1; }
  echo "=== $N"; cuobjdump -lelf /tb-$N/popsift-$N || true; readelf -d /tb-$N/popsift-$N | grep NEEDED
  python3 /src/tools/generate_ptx_inventory.py --exe /tb-$N/popsift-$N --root /tb-$N --ptx-arch 75 && python3 -c "import json;d=json.load(open('/tb-$N/ptx_fatbin_inventory.json'));print('has_rdc',d['has_rdc'],[(a['rel_path'],len(a['containers']),bool(a.get('relocatable'))) for a in d['artifacts']])" || echo "inventory rc=$?"
  strip /tb-$N/popsift-$N; cp /tb-$N/popsift-$N /w/out/
done
ls -la /w/out
