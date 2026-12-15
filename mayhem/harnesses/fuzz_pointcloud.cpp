// libFuzzer harness: the point-cloud readers. The first byte selects the format:
// Pointcloud::readPCD (PCD header + ascii points, pcd_to_bt_example), Pointcloud::read
// (plain ascii x y z), or Pointcloud::readBinary (count + floats, the per-scan payload of
// .graph files). The cloud is then transformed and re-serialized.
//
// Pointcloud::readPCD reports a malformed or unsupported PCD header by throwing
// std::runtime_error (Pointcloud.cpp: "Invalid input stream", "Unsupported data type",
// "Incomplete or missing header", ...). That is its documented error contract, which every
// caller (e.g. pcd_to_bt_example) must handle, so the harness catches exactly that type and
// rejects the input with -1. Any other exception still escapes and aborts.
#include <cstddef>
#include <stdexcept>
#include <cstdint>
#include <sstream>
#include <string>

#include <octomap/octomap.h>

using namespace octomap;

extern "C" int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
  if (size < 1) return -1;
  uint8_t mode = data[0] % 3;
  std::string buf(reinterpret_cast<const char *>(data + 1), size - 1);
  std::istringstream ss(buf, std::ios::in | std::ios::binary);
  Pointcloud pc;
  if (mode == 0) {
    try {
      pc.readPCD(ss);
    } catch (const std::runtime_error &) {
      return -1;
    }
  } else if (mode == 1) pc.read(ss);
  else pc.readBinary(ss);
  if (pc.size() > 0) {
    point3d lo, hi;
    pc.calcBBX(lo, hi);
    pc.rotate(0.1, 0.2, 0.3);
    pc.crop(lo, hi);
    pc.transform(pose6d(1, 2, 3, 0.1, 0.2, 0.3));
    pc.minDist(0.5);
  }
  std::ostringstream out(std::ios::out | std::ios::binary);
  pc.writeBinary(out);
  return 0;
}
