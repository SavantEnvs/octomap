// libFuzzer harness: the .graph scan-graph reader (graph2tree, eval_octree_accuracy,
// offset_graph). ScanGraph::readBinary only takes a filename / std::ifstream, so the input
// is written to a private temp file under $TMPDIR. Each read scan is then inserted into an
// OcTree the way graph2tree does (insertPointCloud + ray casting), bounded to the first
// scans so one input stays a few ms.
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <sstream>
#include <string>
#include <unistd.h>

#include <octomap/octomap.h>

using namespace octomap;

static std::string g_path;

extern "C" int LLVMFuzzerInitialize(int *, char ***) {
  const char *tmp = getenv("TMPDIR");
  std::string tmpl = std::string(tmp && *tmp ? tmp : "/tmp") + "/octomap_graph_XXXXXX";
  int fd = mkstemp(&tmpl[0]);
  if (fd < 0) abort();
  close(fd);
  g_path = tmpl;
  return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
  FILE *f = fopen(g_path.c_str(), "wb");
  if (!f) abort();
  if (size && fwrite(data, 1, size, f) != size) abort();
  fclose(f);

  ScanGraph graph;
  if (graph.readBinary(g_path)) {
    OcTree tree(0.1);
    unsigned n = 0;
    for (ScanGraph::iterator it = graph.begin(); it != graph.end() && n < 4; ++it, ++n) {
      if ((*it)->scan->size() > 2000) continue;
      tree.insertPointCloud((*it)->scan, (*it)->pose.trans(), 10.0);
    }
    std::ostringstream out(std::ios::out | std::ios::binary);
    graph.writeBinary(out);
  }
  return 0;
}
