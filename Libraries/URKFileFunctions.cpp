#include "unrar/rartypes.hpp"

// Only the Windows command-line writer calls GetFreeDisk. Give it internal
// linkage so the compiler omits the unused helper and its statvfs import.
static inline int64 GetFreeDisk(const wchar *name);

#include "unrar/filefn.cpp"
