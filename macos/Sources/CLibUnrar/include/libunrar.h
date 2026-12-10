#ifndef NATSU_LIBUNRAR_H
#define NATSU_LIBUNRAR_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    NATSU_UNRAR_SUCCESS = 0,
    NATSU_UNRAR_ERROR_INVALID_ARGS = 1,
    NATSU_UNRAR_ERROR_IO = 2,
    NATSU_UNRAR_ERROR_CORRUPT = 3,
    NATSU_UNRAR_ERROR_UNSUPPORTED_COMPRESSION = 4,
    NATSU_UNRAR_ERROR_OUT_OF_RANGE = 5,
    NATSU_UNRAR_ERROR_OOM = 6,
    NATSU_UNRAR_ERROR_CLOSED = 7
} NatsuUnrarStatus;

typedef enum {
    NATSU_UNRAR_FORMAT_UNKNOWN = 0,
    NATSU_UNRAR_FORMAT_RAR4 = 4,
    NATSU_UNRAR_FORMAT_RAR5 = 5
} NatsuUnrarFormat;

typedef struct {
    const char *name;
    uint64_t unpacked_size;
    uint64_t packed_size;
    bool is_directory;
    bool is_stored;
} NatsuUnrarEntryInfo;

typedef struct NatsuUnrarArchive NatsuUnrarArchive;

/**
 * Opens a RAR4 or RAR5 archive from a filesystem path without extracting entries into memory.
 */
NatsuUnrarStatus natsu_unrar_open_file(
    const char *file_path,
    NatsuUnrarArchive **out_archive
);

/**
 * Returns the detected RAR container version (RAR4 or RAR5).
 */
NatsuUnrarFormat natsu_unrar_get_format(const NatsuUnrarArchive *archive);

/**
 * Returns the total number of indexed entries in the archive.
 */
size_t natsu_unrar_entry_count(const NatsuUnrarArchive *archive);

/**
 * Populates metadata for entry at `index`. The `name` pointer remains valid until
 * `natsu_unrar_close()` is called on `archive`.
 */
NatsuUnrarStatus natsu_unrar_entry_info(
    const NatsuUnrarArchive *archive,
    size_t index,
    NatsuUnrarEntryInfo *out_info
);

/**
 * Extracts raw bytes for entry at `index` into a newly allocated buffer.
 * Caller must release `*out_data` via `natsu_unrar_free_buffer()`.
 */
NatsuUnrarStatus natsu_unrar_extract_entry(
    NatsuUnrarArchive *archive,
    size_t index,
    uint8_t **out_data,
    size_t *out_length
);

/**
 * Closes the archive, releases its FILE* handle, and frees all internal index structures.
 */
void natsu_unrar_close(NatsuUnrarArchive *archive);

/**
 * Frees a buffer allocated by `natsu_unrar_extract_entry()`.
 */
void natsu_unrar_free_buffer(uint8_t *buffer);

/**
 * Returns the number of currently open NatsuUnrarArchive file handles process-wide.
 * Used by integration tests to verify zero leaked archive file handles.
 */
int64_t natsu_unrar_active_handle_count(void);

#ifdef __cplusplus
}
#endif

#endif /* NATSU_LIBUNRAR_H */
