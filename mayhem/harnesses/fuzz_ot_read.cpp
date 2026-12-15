// libFuzzer harness: the .ot (full octree) reader, the entry used by convert_octree,
// octovis, edit_octree etc. AbstractOcTree::read() parses the text header and dispatches
// through the tree-type factory to OcTree / ColorOcTree / CountingOcTree / OcTreeStamped
// readData(). A successfully read tree is then walked and written back out.
#include <cstddef>
#include <cstdint>
#include <sstream>
#include <string>

#include <octomap/octomap.h>
#include <octomap/ColorOcTree.h>
#include <octomap/OcTreeStamped.h>
#include <octomap/CountingOcTree.h>

using namespace octomap;

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
  std::string buf(reinterpret_cast<const char *>(data), size);
  std::istringstream ss(buf, std::ios::in | std::ios::binary);
  AbstractOcTree *tree = AbstractOcTree::read(ss);
  if (tree) {
    (void)tree->size();
    (void)tree->getTreeType();
    double x, y, z;
    tree->getMetricMin(x, y, z);
    tree->getMetricMax(x, y, z);
    (void)tree->memoryUsage();
    if (OcTree *ot = dynamic_cast<OcTree *>(tree)) {
      size_t leaves = 0;
      for (OcTree::leaf_iterator it = ot->begin_leafs(), end = ot->end_leafs(); it != end; ++it)
        leaves++;
      ot->updateInnerOccupancy();
      ot->prune();
    } else if (ColorOcTree *ct = dynamic_cast<ColorOcTree *>(tree)) {
      for (ColorOcTree::leaf_iterator it = ct->begin_leafs(), end = ct->end_leafs(); it != end; ++it)
        (void)it->getColor();
      ct->updateInnerOccupancy();
    }
    std::ostringstream out(std::ios::out | std::ios::binary);
    tree->write(out);
    delete tree;
  }
  return 0;
}
