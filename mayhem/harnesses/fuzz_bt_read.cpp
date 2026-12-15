// libFuzzer harness: the .bt (binary occupancy, maximum-likelihood) reader used by every
// .bt-consuming tool (bt2vrml, octree2pointcloud, compare_octrees, merge_octomaps, the
// dynamicEDT3D examples): AbstractOccupancyOcTree::readBinary(), incl. the legacy header,
// then OccupancyOcTreeBase::readBinaryData(). The read tree is iterated and re-serialized.
#include <cstddef>
#include <cstdint>
#include <sstream>
#include <string>

#include <octomap/octomap.h>

using namespace octomap;

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
  std::string buf(reinterpret_cast<const char *>(data), size);
  std::istringstream ss(buf, std::ios::in | std::ios::binary);
  OcTree tree(0.1);
  if (tree.readBinary(ss)) {
    size_t occupied = 0;
    for (OcTree::leaf_iterator it = tree.begin_leafs(), end = tree.end_leafs(); it != end; ++it)
      if (tree.isNodeOccupied(*it)) occupied++;
    double x, y, z;
    tree.getMetricMin(x, y, z);
    tree.toMaxLikelihood();
    tree.prune();
    std::ostringstream out(std::ios::out | std::ios::binary);
    tree.writeBinary(out);
  }
  return 0;
}
