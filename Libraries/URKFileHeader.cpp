#include "URKFileHeader.hpp"

// Build UnRAR's DLL here to access its real handle type without patching the vendor source.
#include "unrar/dll.cpp"

int64_t URKCurrentFileHeaderOffset(void *handle) {
    return static_cast<DataSet *>(handle)->Arc.CurBlockPos;
}

bool URKReadFileHeaderAtOffset(void *handle, int64_t offset, RARHeaderDataEx *header) {
    Archive &archive = static_cast<DataSet *>(handle)->Arc;
    try {
        archive.Seek(offset, SEEK_SET);
        return RARReadHeaderEx(handle, header) == ERAR_SUCCESS && archive.CurBlockPos == offset;
    } catch (RAR_EXIT) {
        return false;
    }
}
