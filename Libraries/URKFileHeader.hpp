#pragma once

#include <stdint.h>

struct RARHeaderDataEx;

int64_t URKCurrentFileHeaderOffset(void *handle);
bool URKReadFileHeaderAtOffset(void *handle, int64_t offset, RARHeaderDataEx *header);
