#ifndef NATSU_LIBMOBI_H
#define NATSU_LIBMOBI_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    NATSU_MOBI_SUCCESS = 0,
    NATSU_MOBI_ERROR_INVALID_ARGS = 1,
    NATSU_MOBI_ERROR_CORRUPT = 2,
    NATSU_MOBI_ERROR_DRM_UNSUPPORTED = 3,
    NATSU_MOBI_ERROR_FORMAT_MISMATCH = 4,
    NATSU_MOBI_ERROR_OOM = 5,
    NATSU_MOBI_ERROR_IO = 6
} NatsuMobiStatus;

typedef enum {
    NATSU_MOBI_FORMAT_UNKNOWN = 0,
    NATSU_MOBI_FORMAT_PALMDOC = 1,
    NATSU_MOBI_FORMAT_MOBI7 = 2,
    NATSU_MOBI_FORMAT_KF8 = 3
} NatsuMobiFormat;

typedef struct {
    char *id;
    char *title;
    char *html;
    size_t html_length;
} NatsuMobiChapter;

typedef struct {
    char *id;
    char *label;
    char *href;
} NatsuMobiTocEntry;

typedef struct {
    NatsuMobiFormat format;
    char *title;
    char *author;
    uint32_t text_encoding;
    NatsuMobiChapter *chapters;
    size_t chapter_count;
    NatsuMobiTocEntry *toc;
    size_t toc_count;
} NatsuMobiDocument;

/**
 * Allocates an empty NatsuMobiDocument handle.
 */
NatsuMobiDocument *natsu_mobi_init(void);

/**
 * Releases all memory owned by a NatsuMobiDocument handle.
 */
void natsu_mobi_free(NatsuMobiDocument *doc);

/**
 * Parses a KF8 / AZW3 container from raw bytes.
 * Returns NATSU_MOBI_ERROR_FORMAT_MISMATCH if the buffer is not KF8/AZW3
 * (e.g. a legacy MOBI7 or PalmDOC file), allowing callers to fall back to
 * natsu_mobi_parse_palmdoc_buffer().
 */
NatsuMobiStatus natsu_mobi_parse_kf8_buffer(
    const uint8_t *data,
    size_t length,
    NatsuMobiDocument *out_doc
);

/**
 * Parses a PalmDOC or MOBI7 container from raw bytes.
 */
NatsuMobiStatus natsu_mobi_parse_palmdoc_buffer(
    const uint8_t *data,
    size_t length,
    NatsuMobiDocument *out_doc
);

#ifdef __cplusplus
}
#endif

#endif /* NATSU_LIBMOBI_H */
