#ifndef NATSU_CLIBUNRAR_H
#define NATSU_CLIBUNRAR_H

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
    NATSU_UNRAR_ERROR_INVALID_ARCHIVE = 3,
    NATSU_UNRAR_ERROR_INDEX_OUT_OF_RANGE = 4,
    NATSU_UNRAR_ERROR_UNSUPPORTED_COMPRESSION = 5,
    NATSU_UNRAR_ERROR_CORRUPT_ENTRY = 6,
    NATSU_UNRAR_ERROR_OOM = 7,
    NATSU_UNRAR_ERROR_ENCRYPTED = 8
} NatsuUnrarStatus;

typedef struct NatsuUnrarArchive NatsuUnrarArchive;

typedef struct {
    uint8_t *data;
    size_t size;
} NatsuUnrarBuffer;

/* Opens a RAR4 or RAR5 archive from disk using file-backed I/O (does not load full archive into RAM). */
NatsuUnrarStatus natsu_unrar_open(const char *path, NatsuUnrarArchive **out_archive);

/* Returns the number of indexed entries in the archive. */
size_t natsu_unrar_entry_count(const NatsuUnrarArchive *archive);

/* Returns the UTF-8 filename of the entry at `index`, or NULL if out of range. */
const char *natsu_unrar_entry_name(const NatsuUnrarArchive *archive, size_t index);

/* Returns true if the entry at `index` is a directory. */
bool natsu_unrar_entry_is_dir(const NatsuUnrarArchive *archive, size_t index);

/* Returns the uncompressed byte size of the entry at `index`. */
uint64_t natsu_unrar_entry_unpacked_size(const NatsuUnrarArchive *archive, size_t index);

/* Extracts a single entry by index into a newly allocated buffer. Caller must free with natsu_unrar_free_buffer. */
NatsuUnrarStatus natsu_unrar_extract_entry(
    NatsuUnrarArchive *archive,
    size_t index,
    NatsuUnrarBuffer *out_buffer
);

/* Frees a buffer returned by natsu_unrar_extract_entry. */
void natsu_unrar_free_buffer(NatsuUnrarBuffer *buffer);

/* Closes the file handle and frees all archive index memory. */
void natsu_unrar_close(NatsuUnrarArchive *archive);

#ifdef __cplusplus
}
#endif

#endif /* NATSU_CLIBUNRAR_H */
