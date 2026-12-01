#include "unrar/rar.hpp"

// Xcode and SwiftPM define ErrHandler as (*URKThreadErrorHandler()) for UnRAR.
// Its global.hpp declaration thus declares this accessor, and each use of
// ErrHandler in the DLL reads or updates the calling thread's error state.
#ifndef ErrHandler
#error "The UnRAR target must redirect ErrHandler to (*URKThreadErrorHandler())"
#endif

ErrorHandler *URKThreadErrorHandler()
{
    static thread_local ErrorHandler handler;
    return &handler;
}
