#include "libmobi.h"

#include <ctype.h>
#include <stdlib.h>
#include <string.h>

/* PalmDB & MOBI binary constants */
#define PDB_HEADER_SIZE 78
#define PDB_RECORD_ENTRY_SIZE 8
#define PALMDOC_HEADER_SIZE 16

#define COMPRESSION_NONE 1
#define COMPRESSION_PALMDOC 2
#define COMPRESSION_HUFFCDIC 17480

#define ENCRYPTION_NONE 0

#define EXTH_FLAG 0x40
#define EXTH_RECORD_AUTHOR 100
#define EXTH_RECORD_KF8_BOUNDARY 121
#define EXTH_RECORD_UPDATED_TITLE 503

static uint16_t read_be16(const uint8_t *p) {
    return (uint16_t)(((uint16_t)p[0] << 8) | (uint16_t)p[1]);
}

static uint32_t read_be32(const uint8_t *p) {
    return ((uint32_t)p[0] << 24) |
           ((uint32_t)p[1] << 16) |
           ((uint32_t)p[2] << 8)  |
           ((uint32_t)p[3]);
}

static char *natsu_strndup_trimmed(const uint8_t *src, size_t len) {
    size_t start = 0;
    while (start < len && (src[start] == '\0' || isspace((unsigned char)src[start]))) {
        start++;
    }
    size_t end = len;
    while (end > start && (src[end - 1] == '\0' || isspace((unsigned char)src[end - 1]))) {
        end--;
    }
    size_t out_len = end - start;
    char *copy = (char *)malloc(out_len + 1);
    if (!copy) {
        return NULL;
    }
    if (out_len > 0) {
        memcpy(copy, src + start, out_len);
    }
    copy[out_len] = '\0';
    return copy;
}

static char *natsu_strdup(const char *s) {
    if (!s) {
        return NULL;
    }
    size_t len = strlen(s);
    char *copy = (char *)malloc(len + 1);
    if (!copy) {
        return NULL;
    }
    memcpy(copy, s, len + 1);
    return copy;
}

static int ascii_strncasecmp(const char *a, const char *b, size_t n) {
    for (size_t i = 0; i < n; i++) {
        unsigned char ca = (unsigned char)tolower((unsigned char)a[i]);
        unsigned char cb = (unsigned char)tolower((unsigned char)b[i]);
        if (ca != cb) {
            return (int)ca - (int)cb;
        }
        if (ca == '\0') {
            return 0;
        }
    }
    return 0;
}

typedef struct {
    uint8_t *data;
    size_t len;
    size_t cap;
} ByteBuffer;

static int buf_reserve(ByteBuffer *buf, size_t extra) {
    if (buf->len + extra <= buf->cap) {
        return 1;
    }
    size_t new_cap = buf->cap == 0 ? 4096 : buf->cap * 2;
    while (new_cap < buf->len + extra) {
        new_cap *= 2;
    }
    uint8_t *next = (uint8_t *)realloc(buf->data, new_cap);
    if (!next) {
        return 0;
    }
    buf->data = next;
    buf->cap = new_cap;
    return 1;
}

static int buf_append_byte(ByteBuffer *buf, uint8_t b) {
    if (!buf_reserve(buf, 1)) {
        return 0;
    }
    buf->data[buf->len++] = b;
    return 1;
}

static int buf_append_bytes(ByteBuffer *buf, const uint8_t *src, size_t count) {
    if (count == 0) {
        return 1;
    }
    if (!buf_reserve(buf, count)) {
        return 0;
    }
    memcpy(buf->data + buf->len, src, count);
    buf->len += count;
    return 1;
}

/**
 * PalmDOC LZ77 decompression (standard Mobipocket / PalmDOC algorithm).
 */
static int decompress_palmdoc(const uint8_t *src, size_t src_len, ByteBuffer *out) {
    size_t i = 0;
    while (i < src_len) {
        uint8_t c = src[i++];
        if (c == 0x00 || (c >= 0x09 && c <= 0x7F)) {
            if (!buf_append_byte(out, c)) {
                return 0;
            }
        } else if (c >= 0x01 && c <= 0x08) {
            size_t count = c;
            if (i + count > src_len) {
                count = src_len - i;
            }
            if (!buf_append_bytes(out, src + i, count)) {
                return 0;
            }
            i += count;
        } else if (c >= 0x80 && c <= 0xBF) {
            if (i >= src_len) {
                break;
            }
            uint16_t pair = (uint16_t)(((uint16_t)c << 8) | (uint16_t)src[i++]);
            size_t distance = (size_t)((pair >> 3) & 0x07FF);
            size_t length = (size_t)((pair & 0x0007) + 3);
            if (distance == 0 || distance > out->len) {
                continue;
            }
            if (!buf_reserve(out, length)) {
                return 0;
            }
            for (size_t k = 0; k < length; k++) {
                uint8_t prev = out->data[out->len - distance];
                out->data[out->len++] = prev;
            }
        } else {
            /* 0xC0..0xFF: space followed by (c ^ 0x80) */
            if (!buf_append_byte(out, ' ') || !buf_append_byte(out, (uint8_t)(c ^ 0x80))) {
                return 0;
            }
        }
    }
    return 1;
}

/**
 * Strips Mobipocket trailing multibyte / extra record bytes based on extra_data_flags.
 */
static size_t trim_trailing_data(const uint8_t *record, size_t record_len, uint32_t extra_flags) {
    size_t len = record_len;
    if (extra_flags == 0 || len == 0) {
        return len;
    }
    for (int bit = 15; bit >= 1; bit--) {
        if ((extra_flags & (1u << bit)) != 0) {
            size_t size = 0;
            size_t shift = 0;
            while (len > 0) {
                uint8_t b = record[--len];
                size |= (size_t)(b & 0x7F) << shift;
                shift += 7;
                if ((b & 0x80) != 0 || shift >= 28) {
                    break;
                }
            }
            if (size > 0 && size - 1 <= len) {
                len -= (size - 1);
            }
        }
    }
    if ((extra_flags & 1u) != 0 && len > 0) {
        uint8_t multibyte_count = (uint8_t)((record[len - 1] & 0x03) + 1);
        if (multibyte_count <= len) {
            len -= multibyte_count;
        }
    }
    return len;
}

typedef struct {
    uint32_t offset;
    size_t length;
} PdbRecord;

typedef struct {
    uint16_t compression;
    uint16_t text_record_count;
    uint16_t encryption;
    uint32_t mobi_header_length;
    uint32_t encoding;
    uint32_t format_version;
    uint32_t full_name_offset;
    uint32_t full_name_length;
    uint32_t exth_flags;
    uint32_t extra_data_flags;
    int has_mobi_header;
    int has_kf8_boundary;
    uint32_t kf8_boundary_record;
    char *title;
    char *author;
} MobiHeaderInfo;

static void mobi_header_info_free(MobiHeaderInfo *info) {
    free(info->title);
    free(info->author);
    info->title = NULL;
    info->author = NULL;
}

static void parse_exth(const uint8_t *rec, size_t rec_len, size_t exth_offset, MobiHeaderInfo *info) {
    if (exth_offset + 12 > rec_len) {
        return;
    }
    if (memcmp(rec + exth_offset, "EXTH", 4) != 0) {
        return;
    }
    uint32_t exth_len = read_be32(rec + exth_offset + 4);
    uint32_t count = read_be32(rec + exth_offset + 8);
    size_t pos = exth_offset + 12;
    size_t limit = exth_offset + exth_len;
    if (limit > rec_len) {
        limit = rec_len;
    }

    for (uint32_t i = 0; i < count && pos + 8 <= limit; i++) {
        uint32_t rec_type = read_be32(rec + pos);
        uint32_t rec_size = read_be32(rec + pos + 4);
        if (rec_size < 8 || pos + rec_size > limit) {
            break;
        }
        const uint8_t *val = rec + pos + 8;
        size_t val_len = rec_size - 8;

        if (rec_type == EXTH_RECORD_AUTHOR && val_len > 0) {
            char *author = natsu_strndup_trimmed(val, val_len);
            if (author && author[0] != '\0') {
                if (!info->author) {
                    info->author = author;
                } else {
                    size_t combined_len = strlen(info->author) + 2 + strlen(author) + 1;
                    char *combined = (char *)malloc(combined_len);
                    if (combined) {
                        strcpy(combined, info->author);
                        strcat(combined, ", ");
                        strcat(combined, author);
                        free(info->author);
                        info->author = combined;
                    }
                    free(author);
                }
            } else {
                free(author);
            }
        } else if (rec_type == EXTH_RECORD_UPDATED_TITLE && val_len > 0) {
            char *updated = natsu_strndup_trimmed(val, val_len);
            if (updated && updated[0] != '\0') {
                free(info->title);
                info->title = updated;
            } else {
                free(updated);
            }
        } else if (rec_type == EXTH_RECORD_KF8_BOUNDARY && val_len == 4) {
            uint32_t boundary = read_be32(val);
            if (boundary != 0xFFFFFFFFu && boundary > 0) {
                info->has_kf8_boundary = 1;
                info->kf8_boundary_record = boundary;
            }
        }

        pos += rec_size;
    }
}

static NatsuMobiStatus parse_header_record(
    const uint8_t *rec,
    size_t rec_len,
    MobiHeaderInfo *info
) {
    memset(info, 0, sizeof(*info));
    if (rec_len < PALMDOC_HEADER_SIZE) {
        return NATSU_MOBI_ERROR_CORRUPT;
    }

    info->compression = read_be16(rec + 0);
    info->text_record_count = read_be16(rec + 8);
    info->encryption = read_be16(rec + 12);

    if (info->encryption != ENCRYPTION_NONE) {
        return NATSU_MOBI_ERROR_DRM_UNSUPPORTED;
    }

    if (rec_len >= 24 && memcmp(rec + 16, "MOBI", 4) == 0) {
        info->has_mobi_header = 1;
        info->mobi_header_length = read_be32(rec + 20);
        if (rec_len >= 32) {
            info->encoding = read_be32(rec + 28);
        }
        if (rec_len >= 40) {
            info->format_version = read_be32(rec + 36);
        }
        if (rec_len >= 92) {
            info->full_name_offset = read_be32(rec + 84);
            info->full_name_length = read_be32(rec + 88);
            if (info->full_name_length > 0 &&
                (size_t)info->full_name_offset + (size_t)info->full_name_length <= rec_len) {
                info->title = natsu_strndup_trimmed(
                    rec + info->full_name_offset,
                    info->full_name_length
                );
            }
        }
        if (rec_len >= 132) {
            info->exth_flags = read_be32(rec + 128);
        }
        if (info->mobi_header_length >= 228 && rec_len >= 244) {
            info->extra_data_flags = read_be16(rec + 242);
        }
        if ((info->exth_flags & EXTH_FLAG) != 0) {
            size_t exth_offset = 16 + (size_t)info->mobi_header_length;
            parse_exth(rec, rec_len, exth_offset, info);
        }
    }

    return NATSU_MOBI_SUCCESS;
}

static void reset_document(NatsuMobiDocument *doc) {
    if (!doc) {
        return;
    }
    free(doc->title);
    free(doc->author);
    for (size_t i = 0; i < doc->chapter_count; i++) {
        free(doc->chapters[i].id);
        free(doc->chapters[i].title);
        free(doc->chapters[i].html);
    }
    free(doc->chapters);
    for (size_t i = 0; i < doc->toc_count; i++) {
        free(doc->toc[i].id);
        free(doc->toc[i].label);
        free(doc->toc[i].href);
    }
    free(doc->toc);
    memset(doc, 0, sizeof(*doc));
}

static int append_chapter(
    NatsuMobiDocument *doc,
    const char *id,
    const char *title,
    const char *html,
    size_t html_len
) {
    NatsuMobiChapter *next = (NatsuMobiChapter *)realloc(
        doc->chapters,
        (doc->chapter_count + 1) * sizeof(NatsuMobiChapter)
    );
    if (!next) {
        return 0;
    }
    doc->chapters = next;

    char *html_copy = (char *)malloc(html_len + 1);
    if (!html_copy) {
        return 0;
    }
    if (html_len > 0) {
        memcpy(html_copy, html, html_len);
    }
    html_copy[html_len] = '\0';

    NatsuMobiChapter *ch = &doc->chapters[doc->chapter_count];
    ch->id = natsu_strdup(id);
    ch->title = natsu_strdup(title);
    ch->html = html_copy;
    ch->html_length = html_len;
    if (!ch->id || !ch->title) {
        free(ch->id);
        free(ch->title);
        free(ch->html);
        return 0;
    }
    doc->chapter_count++;
    return 1;
}

static int append_toc(NatsuMobiDocument *doc, const char *id, const char *label, const char *href) {
    NatsuMobiTocEntry *next = (NatsuMobiTocEntry *)realloc(
        doc->toc,
        (doc->toc_count + 1) * sizeof(NatsuMobiTocEntry)
    );
    if (!next) {
        return 0;
    }
    doc->toc = next;
    NatsuMobiTocEntry *entry = &doc->toc[doc->toc_count];
    entry->id = natsu_strdup(id);
    entry->label = natsu_strdup(label);
    entry->href = natsu_strdup(href);
    if (!entry->id || !entry->label || !entry->href) {
        free(entry->id);
        free(entry->label);
        free(entry->href);
        return 0;
    }
    doc->toc_count++;
    return 1;
}

/**
 * Splits decoded HTML markup on <mbp:pagebreak/> markers into chapters.
 * If no pagebreak markers exist, emits a single chapter containing the whole body.
 */
static int split_html_into_chapters(NatsuMobiDocument *doc, const char *html, size_t html_len) {
    const char *needle = "<mbp:pagebreak";
    size_t needle_len = strlen(needle);

    size_t start = 0;
    size_t chapter_index = 0;

    for (size_t i = 0; i < html_len; i++) {
        if (html[i] == '<' && i + needle_len <= html_len &&
            ascii_strncasecmp(html + i, needle, needle_len) == 0) {
            size_t tag_end = i + needle_len;
            while (tag_end < html_len && html[tag_end] != '>') {
                tag_end++;
            }
            if (tag_end < html_len) {
                tag_end++;
            }

            size_t seg_len = i - start;
            if (seg_len > 0) {
                char id_buf[32];
                char title_buf[48];
                chapter_index++;
                /* Build simple ASCII id & title without snprintf locale overhead */
                size_t n = chapter_index;
                char digits[24];
                size_t dlen = 0;
                do {
                    digits[dlen++] = (char)('0' + (n % 10));
                    n /= 10;
                } while (n > 0 && dlen < sizeof(digits) - 1);

                memcpy(id_buf, "mobi-", 5);
                memcpy(title_buf, "Chapter ", 8);
                for (size_t k = 0; k < dlen; k++) {
                    id_buf[5 + k] = digits[dlen - 1 - k];
                    title_buf[8 + k] = digits[dlen - 1 - k];
                }
                id_buf[5 + dlen] = '\0';
                title_buf[8 + dlen] = '\0';

                if (!append_chapter(doc, id_buf, title_buf, html + start, seg_len) ||
                    !append_toc(doc, id_buf, title_buf, id_buf)) {
                    return 0;
                }
            }
            start = tag_end;
            i = tag_end > 0 ? tag_end - 1 : 0;
        }
    }

    if (start < html_len || doc->chapter_count == 0) {
        size_t seg_len = start < html_len ? html_len - start : 0;
        const char *seg_ptr = seg_len > 0 ? (html + start) : "<p></p>";
        size_t actual_len = seg_len > 0 ? seg_len : 7;

        chapter_index++;
        char id_buf[32];
        char title_buf[48];
        size_t n = chapter_index;
        char digits[24];
        size_t dlen = 0;
        do {
            digits[dlen++] = (char)('0' + (n % 10));
            n /= 10;
        } while (n > 0 && dlen < sizeof(digits) - 1);

        memcpy(id_buf, "mobi-", 5);
        memcpy(title_buf, "Chapter ", 8);
        for (size_t k = 0; k < dlen; k++) {
            id_buf[5 + k] = digits[dlen - 1 - k];
            title_buf[8 + k] = digits[dlen - 1 - k];
        }
        id_buf[5 + dlen] = '\0';
        title_buf[8 + dlen] = '\0';

        if (!append_chapter(doc, id_buf, title_buf, seg_ptr, actual_len) ||
            !append_toc(doc, id_buf, title_buf, id_buf)) {
            return 0;
        }
    }

    return 1;
}

static NatsuMobiStatus parse_pdb_internal(
    const uint8_t *data,
    size_t length,
    int require_kf8,
    NatsuMobiDocument *out_doc
) {
    if (!data || !out_doc || length < PDB_HEADER_SIZE) {
        return NATSU_MOBI_ERROR_INVALID_ARGS;
    }

    reset_document(out_doc);

    /* Validate PalmDB type/creator: BOOKMOBI or TEXtREAd */
    int is_bookmobi = (memcmp(data + 60, "BOOKMOBI", 8) == 0);
    int is_palmdoc = (memcmp(data + 60, "TEXtREAd", 8) == 0);
    if (!is_bookmobi && !is_palmdoc) {
        return NATSU_MOBI_ERROR_CORRUPT;
    }

    uint16_t num_records = read_be16(data + 76);
    if (num_records < 2) {
        return NATSU_MOBI_ERROR_CORRUPT;
    }

    size_t table_end = PDB_HEADER_SIZE + (size_t)num_records * PDB_RECORD_ENTRY_SIZE;
    if (table_end > length) {
        return NATSU_MOBI_ERROR_CORRUPT;
    }

    PdbRecord *records = (PdbRecord *)calloc(num_records, sizeof(PdbRecord));
    if (!records) {
        return NATSU_MOBI_ERROR_OOM;
    }

    for (uint16_t i = 0; i < num_records; i++) {
        uint32_t offset = read_be32(data + PDB_HEADER_SIZE + (size_t)i * PDB_RECORD_ENTRY_SIZE);
        if (offset >= length) {
            free(records);
            return NATSU_MOBI_ERROR_CORRUPT;
        }
        records[i].offset = offset;
    }

    for (uint16_t i = 0; i < num_records; i++) {
        size_t next_offset = (i + 1 < num_records) ? records[i + 1].offset : length;
        if (next_offset < records[i].offset) {
            free(records);
            return NATSU_MOBI_ERROR_CORRUPT;
        }
        records[i].length = next_offset - records[i].offset;
    }

    MobiHeaderInfo header;
    NatsuMobiStatus status = parse_header_record(
        data + records[0].offset,
        records[0].length,
        &header
    );
    if (status != NATSU_MOBI_SUCCESS) {
        mobi_header_info_free(&header);
        free(records);
        return status;
    }

    uint16_t active_header_record = 0;
    if (require_kf8) {
        if (header.format_version >= 8) {
            active_header_record = 0;
        } else if (header.has_kf8_boundary &&
                   header.kf8_boundary_record < num_records &&
                   header.kf8_boundary_record > 0) {
            /* Dual-format MOBI+KF8: switch to KF8 header record */
            uint32_t kf8_record_index = header.kf8_boundary_record;
            MobiHeaderInfo kf8_header;
            NatsuMobiStatus kf8_status = parse_header_record(
                data + records[kf8_record_index].offset,
                records[kf8_record_index].length,
                &kf8_header
            );
            if (kf8_status == NATSU_MOBI_SUCCESS && kf8_header.format_version >= 8) {
                if (!kf8_header.title && header.title) {
                    kf8_header.title = natsu_strdup(header.title);
                }
                if (!kf8_header.author && header.author) {
                    kf8_header.author = natsu_strdup(header.author);
                }
                mobi_header_info_free(&header);
                header = kf8_header;
                active_header_record = (uint16_t)kf8_record_index;
            } else {
                mobi_header_info_free(&kf8_header);
                mobi_header_info_free(&header);
                free(records);
                return NATSU_MOBI_ERROR_FORMAT_MISMATCH;
            }
        } else {
            mobi_header_info_free(&header);
            free(records);
            return NATSU_MOBI_ERROR_FORMAT_MISMATCH;
        }
    }

    /* Fall back to PalmDB database name (first 32 bytes) if no MOBI/EXTH title */
    if (!header.title || header.title[0] == '\0') {
        free(header.title);
        header.title = natsu_strndup_trimmed(data, 32);
    }

    ByteBuffer text_buf = { NULL, 0, 0 };
    uint16_t first_text = (uint16_t)(active_header_record + 1);
    uint16_t max_text = header.text_record_count;
    if ((size_t)first_text + (size_t)max_text > num_records) {
        max_text = (uint16_t)(num_records - first_text);
    }

    for (uint16_t i = 0; i < max_text; i++) {
        PdbRecord rec = records[first_text + i];
        const uint8_t *rec_ptr = data + rec.offset;
        size_t clean_len = trim_trailing_data(rec_ptr, rec.length, header.extra_data_flags);

        int ok = 1;
        if (header.compression == COMPRESSION_NONE) {
            ok = buf_append_bytes(&text_buf, rec_ptr, clean_len);
        } else if (header.compression == COMPRESSION_PALMDOC) {
            ok = decompress_palmdoc(rec_ptr, clean_len, &text_buf);
        } else {
            /* Unsupported compression such as HUFF/CDIC without dictionaries */
            free(text_buf.data);
            mobi_header_info_free(&header);
            free(records);
            return NATSU_MOBI_ERROR_CORRUPT;
        }

        if (!ok) {
            free(text_buf.data);
            mobi_header_info_free(&header);
            free(records);
            return NATSU_MOBI_ERROR_OOM;
        }
    }

    if (!buf_append_byte(&text_buf, '\0')) {
        free(text_buf.data);
        mobi_header_info_free(&header);
        free(records);
        return NATSU_MOBI_ERROR_OOM;
    }

    out_doc->format = require_kf8
        ? NATSU_MOBI_FORMAT_KF8
        : (header.has_mobi_header ? NATSU_MOBI_FORMAT_MOBI7 : NATSU_MOBI_FORMAT_PALMDOC);
    out_doc->title = header.title ? natsu_strdup(header.title) : NULL;
    out_doc->author = header.author ? natsu_strdup(header.author) : NULL;
    out_doc->text_encoding = header.encoding ? header.encoding : 65001u;

    int split_ok = split_html_into_chapters(
        out_doc,
        (const char *)text_buf.data,
        text_buf.len > 0 ? text_buf.len - 1 : 0
    );

    free(text_buf.data);
    mobi_header_info_free(&header);
    free(records);

    if (!split_ok) {
        reset_document(out_doc);
        return NATSU_MOBI_ERROR_OOM;
    }

    return NATSU_MOBI_SUCCESS;
}

NatsuMobiDocument *natsu_mobi_init(void) {
    return (NatsuMobiDocument *)calloc(1, sizeof(NatsuMobiDocument));
}

void natsu_mobi_free(NatsuMobiDocument *doc) {
    if (!doc) {
        return;
    }
    reset_document(doc);
    free(doc);
}

NatsuMobiStatus natsu_mobi_parse_kf8_buffer(
    const uint8_t *data,
    size_t length,
    NatsuMobiDocument *out_doc
) {
    return parse_pdb_internal(data, length, 1, out_doc);
}

NatsuMobiStatus natsu_mobi_parse_palmdoc_buffer(
    const uint8_t *data,
    size_t length,
    NatsuMobiDocument *out_doc
) {
    return parse_pdb_internal(data, length, 0, out_doc);
}
