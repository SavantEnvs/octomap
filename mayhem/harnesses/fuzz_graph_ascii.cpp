// libFuzzer harness: the scan-graph ASCII pose and edge readers
// (ScanGraph::readNodePosesASCII / readEdgesASCII, ScanNode::readPoseASCII,
// ScanEdge::readASCII with its node-id lookups). They update an existing graph, so each
// input starts from a fresh graph of four empty-scan nodes. The input is split at the first
// NUL byte: before it -> node poses, after it -> edges. Edges are not written back:
// readEdgesASCII keeps edges whose node id lookup failed (NULL ends) and writeEdgesASCII
// dereferences them, a shallow crash that would mask everything else in this target.
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <sstream>
#include <string>

#include <octomap/octomap.h>

using namespace octomap;

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
  const char *p = reinterpret_cast<const char *>(data);
  const char *nul = static_cast<const char *>(memchr(p, 0, size));
  size_t n1 = nul ? (size_t)(nul - p) : size;
  std::string poses(p, n1);
  std::string edges = nul ? std::string(nul + 1, size - n1 - 1) : std::string();

  ScanGraph graph;
  for (int i = 0; i < 4; i++)
    graph.addNode(new Pointcloud(), pose6d(i, 0, 0, 0, 0, 0));
  graph.connectPrevious();

  std::istringstream ps(poses);
  graph.readNodePosesASCII(ps);
  std::istringstream es(edges);
  graph.readEdgesASCII(es);

  std::ostringstream out;
  graph.writeNodePosesASCII(out);
  return 0;
}
