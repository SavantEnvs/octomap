// libFuzzer harness: the plain-ASCII scan log reader behind log2graph
// (ScanGraph::readPlainASCII: NODE pose lines followed by point lines), then
// connectPrevious() and binary re-serialization.
#include <cstddef>
#include <cstdint>
#include <sstream>
#include <string>

#include <octomap/octomap.h>

using namespace octomap;

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
  std::string buf(reinterpret_cast<const char *>(data), size);
  std::istringstream ss(buf);
  ScanGraph graph;
  graph.readPlainASCII(ss);
  graph.connectPrevious();
  std::ostringstream out(std::ios::out | std::ios::binary);
  graph.writeBinary(out);
  graph.writeNodePosesASCII(out);
  graph.writeEdgesASCII(out);
  return 0;
}
