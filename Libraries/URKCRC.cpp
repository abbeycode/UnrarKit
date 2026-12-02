#include "unrar/rar.hpp"

// Keep the hardware CRC probe in UnRAR's startup initializer. Calling the upstream
// InitCRC32 for each legacy key would write CRC_Neon while other archives read it.
static void URKInitGlobalCRC32(uint *table);
#define InitCRC32 URKInitGlobalCRC32
#include "unrar/crc.cpp"
#undef InitCRC32

void InitCRC32(uint *table) {
    // RAR 1.5 and 2.0 decryption use private copies of the standard CRC table.
    if (table[1] == 0)
        memcpy(table, crc_tables[0], sizeof(crc_tables[0]));
}
