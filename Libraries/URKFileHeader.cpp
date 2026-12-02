#include "URKFileHeader.hpp"
#include "unrar/rar.hpp"

namespace {
class URKDllArchive final : public Archive {
public:
    using Archive::Archive;

    // ProcessFile probes for service records here and rewinds any other block.
    // Defer that block's CRC error until RARReadHeaderEx consumes it through
    // Archive::SearchBlock, which calls the base Archive::ReadHeader.
    size_t ReadHeader() {
        const ErrorHandler previousErrors = ErrHandler;
        const bool wasBroken = BrokenHeader;
        const bool decryptionHadFailed = FailedHeaderDecryption;
        const size_t headerSize = Archive::ReadHeader();
        if (GetHeaderType() != HEAD_SERVICE && BrokenHeader && ErrHandler.GetErrorCode() == RARX_CRC) {
            ErrHandler = previousErrors;
            BrokenHeader = wasBroken;
            FailedHeaderDecryption = decryptionHadFailed;
        }
        return headerSize;
    }
};
}

// The DLL's private DataSet owns the Archive that performs the lookahead.
#define Archive URKDllArchive
#include "unrar/dll.cpp"
#undef Archive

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
