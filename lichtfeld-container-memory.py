#!/usr/bin/env python3
"""Make LichtFeld Studio's image cache respect the memory limit of its container.

It sizes the cache from the RAM of the whole host. A Pod may use only a part of that
(24 of 125 GB, for example), so training filled the Pod's share and was killed. Applied
to src/io/cache_image_loader.cpp by Dockerfile.lichtfeld; fails if the source changed.
"""
import sys

path = sys.argv[1]
text = open(path).read()


def replace(old, new):
    global text
    if text.count(old) != 1:
        sys.exit(f"{path}: expected exactly one match for: {old!r}")
    text = text.replace(old, new)


replace(
    "    std::size_t get_total_physical_memory() {\n#ifdef __linux__\n",
    """#ifdef __linux__
    namespace {
        // cgroup v2 limit of this container; page cache counts as free, being reclaimable.
        bool read_container_memory(std::size_t& limit, std::size_t& available) {
            std::ifstream max_file("/sys/fs/cgroup/memory.max");
            std::ifstream current_file("/sys/fs/cgroup/memory.current");
            std::ifstream stat_file("/sys/fs/cgroup/memory.stat");
            std::size_t current = 0;
            // "max" means unlimited and fails to parse as a number.
            if (!(max_file >> limit) || !(current_file >> current))
                return false;
            std::size_t reclaimable = 0;
            std::string key;
            for (std::size_t value = 0; stat_file >> key >> value;) {
                if (key == "active_file" || key == "inactive_file")
                    reclaimable += value;
            }
            const std::size_t used = current > reclaimable ? current - reclaimable : 0;
            available = limit > used ? limit - used : 0;
            return true;
        }
    } // namespace
#endif

    std::size_t get_total_physical_memory() {
#ifdef __linux__
""",
)
replace(
    "            return info.totalram * info.mem_unit;\n",
    """            const std::size_t host_total = info.totalram * info.mem_unit;
            std::size_t limit = 0;
            std::size_t available = 0;
            return read_container_memory(limit, available) && limit < host_total ? limit : host_total;
""",
)
replace(
    "            if (got_total && got_avail) {\n                return snap;\n",
    """            if (got_total && got_avail) {
                std::size_t limit = 0;
                std::size_t available = 0;
                if (read_container_memory(limit, available)) {
                    if (limit < snap.total_ram)
                        snap.total_ram = limit;
                    if (available < snap.available_ram)
                        snap.available_ram = available;
                }
                return snap;
""",
)
open(path, "w").write(text)
