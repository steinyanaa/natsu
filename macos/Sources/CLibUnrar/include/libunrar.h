#ifndef NATSU_LIBUNRAR_H
#define NATSU_LIBUNRAR_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    NATSU_UNRAR_OK = 0,
    NATSU_UNRAR_ERROR_INVALID_ARGS = 1,
    NATSU_UNRAR_ERROR_IO = 2,
    NATSU_UNRAR_ERROR_FORMAT = 3,
    NATSU_UNRAR_ERROR_UNSUPPORTED_COMPRESSION = 4,
    NATSU_UNRAR_ERROR_OOM = 5,
    NATSU_UNRAR_ERROR_OUT_OF_RANGE = 6,
    NATSU_UNRAR_ERROR_CLOSED = 7
} NatsuUnrarStatus;

typedef struct {
    const char *name;
    bool is_directory;
    uint64_t packed_size;
    uint64_t unpacked_size;
    uint64_t data_offset;
    uint8_t compression_method;
    bool is_stored;
    bool is_rar5;
} NatsuUnrarEntryInfo;

typedef struct NatsuUnrarArchive NatsuUnrarArchive;

/**
 * Opens a RAR/CBR archive on disk via a POSIX file descriptor and indexes its
 * entries without loading the archive payload into memory.
 */
NatsuUnrarStatus natsu_unrar_open(
    const char *file_path,
    NatsuUnrarArchive **out_archive
);

/**
 * Returns the number of indexed file/directory entries in the archive.
 */
size_t natsu_unrar_entry_count(const NatsuUnrarArchive *archive);

/**
 * Populates metadata for the entry at `index`. The returned `name` pointer
 * remains valid until `natsu_unrar_close()` is called.
 */
NatsuUnrarStatus natsu_unrar_entry_info(
    const NatsuUnrarArchive *archive,
    size_t index,
    NatsuUnrarEntryInfo *out_info
);

/**
 * Streams a single entry's bytes from disk into a newly allocated buffer.
 * Caller must free `*out_data` via `natsu_unrar_free_buffer()`.
 */
NatsuUnrarStatus natsu_unrar_extract_entry(
    NatsuUnrarArchive *archive,
    size_t index,
    uint8_t **out_data,
    size_t *out_length
);

/**
 * Frees a buffer allocated by `natsu_unrar_extract_entry()`.
 */
void natsu_unrar_free_buffer(uint8_t *buffer);

/**
 * Closes the underlying file descriptor and releases all indexed metadata.
 */
void natsu_unrar_close(NatsuUnrarArchive *archive);

/**
 * Returns the open POSIX file descriptor (or -1 if closed) for diagnostics/tests.
 */
int natsu_unrar_file_descriptor(const NatsuUnrarArchive *archive);

#ifdef __cplusplus
}
#endif

#endif /* NATSU_LIBUNRAR_H */
