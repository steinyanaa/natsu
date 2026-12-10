#ifndef _POSIX_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif

#include "unrar.h"

#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <wchar.h>

#define NATSU_UNRAR_MAX_ENTRY_BYTES (256ULL * 1024ULL * 1024ULL)

static const uint8_t RAR4_SIG[7] = { 0x52, 0x61, 0x72, 0x21, 0x1A, 0x07, 0x00 };
static const uint8_t RAR5_SIG[8] = { 0x52, 0x61, 0x72, 0x21, 0x1A, 0x07, 0x01, 0x00 };

typedef enum {
    RAR_FORMAT_4 = 4,
    RAR_FORMAT_5 = 5
} RarFormatVersion;

typedef struct {
    char *name;
    bool is_dir;
    bool is_stored;
    bool is_encrypted;
    uint64_t data_offset;
    uint64_t packed_size;
    uint64_t unpacked_size;
} NatsuUnrarEntry;

struct NatsuUnrarArchive {
    char *path;
    FILE *file;
    RarFormatVersion version;
    NatsuUnrarEntry *entries;
    size_t count;
    size_t capacity;
};

static uint16_t read_le16(const uint8_t *p) {
    return (uint16_t)p[0] | ((uint16_t)p[1] << 8);
}

static uint32_t read_le32(const uint8_t *p) {
    return (uint32_t)p[0]
        | ((uint32_t)p[1] << 8)
        | ((uint32_t)p[2] << 16)
        | ((uint32_t)p[3] << 24);
}

static char *natsu_strdup_len(const char *src, size_t len) {
    char *copy = (char *)malloc(len + 1);
    if (!copy) return NULL;
    memcpy(copy, src, len);
    copy[len] = '\0';
    for (size_t i = 0; i < len; ++i) {
        if (copy[i] == '\\') {
            copy[i] = '/';
        }
    }
    return copy;
}

static bool append_entry(NatsuUnrarArchive *archive, NatsuUnrarEntry entry) {
    if (archive->count == archive->capacity) {
        size_t next_cap = archive->capacity == 0 ? 16 : archive->capacity * 2;
        NatsuUnrarEntry *next = (NatsuUnrarEntry *)realloc(
            archive->entries,
            next_cap * sizeof(NatsuUnrarEntry)
        );
        if (!next) return false;
        archive->entries = next;
        archive->capacity = next_cap;
    }
    archive->entries[archive->count++] = entry;
    return true;
}

static bool read_exact(FILE *f, void *buf, size_t len) {
    if (len == 0) return true;
    return fread(buf, 1, len, f) == len;
}

/* RAR5 variable-length integer reader from memory buffer. */
static bool read_vint_buf(const uint8_t *buf, size_t len, size_t *pos, uint64_t *out_val) {
    uint64_t val = 0;
    unsigned int shift = 0;
    while (*pos < len && shift < 64) {
        uint8_t byte = buf[(*pos)++];
        val |= (uint64_t)(byte & 0x7FU) << shift;
        if ((byte & 0x80U) == 0) {
            *out_val = val;
            return true;
        }
        shift += 7;
    }
    return false;
}

/* RAR5 variable-length integer reader directly from FILE *. */
static bool read_vint_file(FILE *f, uint64_t *out_val) {
    uint64_t val = 0;
    unsigned int shift = 0;
    while (shift < 64) {
        int ch = fgetc(f);
        if (ch == EOF) return false;
        uint8_t byte = (uint8_t)ch;
        val |= (uint64_t)(byte & 0x7FU) << shift;
        if ((byte & 0x80U) == 0) {
            *out_val = val;
            return true;
        }
        shift += 7;
    }
    return false;
}

static NatsuUnrarStatus index_rar4(NatsuUnrarArchive *archive) {
    if (fseeko(archive->file, (off_t)sizeof(RAR4_SIG), SEEK_SET) != 0) {
        return NATSU_UNRAR_ERROR_IO;
    }

    for (;;) {
        off_t header_start = ftello(archive->file);
        if (header_start < 0) return NATSU_UNRAR_ERROR_IO;

        uint8_t base[7];
        size_t got = fread(base, 1, sizeof(base), archive->file);
        if (got == 0) break;
        if (got < sizeof(base)) break;

        uint8_t head_type = base[2];
        uint16_t head_flags = read_le16(base + 3);
        uint16_t head_size = read_le16(base + 5);

        if (head_size < 7) {
            return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
        }

        if (head_type == 0x7B) {
            /* End of archive block */
            break;
        }

        if (head_type == 0x74) {
            /* File header block */
            size_t extra_len = (size_t)head_size - 7;
            uint8_t *hdr = (uint8_t *)malloc(extra_len);
            if (!hdr) return NATSU_UNRAR_ERROR_OOM;

            if (!read_exact(archive->file, hdr, extra_len)) {
                free(hdr);
                return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
            }

            if (extra_len < 25) {
                free(hdr);
                return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
            }

            uint64_t packed_size = read_le32(hdr + 0);
            uint64_t unpacked_size = read_le32(hdr + 4);
            uint8_t method = hdr[18];
            uint16_t name_size = read_le16(hdr + 19);
            size_t name_offset = 25;

            if ((head_flags & 0x0100U) != 0) {
                /* LHD_LARGE: 64-bit high words for packed/unpacked sizes */
                if (extra_len < 33) {
                    free(hdr);
                    return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
                }
                uint64_t high_pack = read_le32(hdr + 25);
                uint64_t high_unp = read_le32(hdr + 29);
                packed_size |= (high_pack << 32);
                unpacked_size |= (high_unp << 32);
                name_offset = 33;
            }

            if (name_offset + name_size > extra_len) {
                free(hdr);
                return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
            }

            /* RAR4 directory flag: (head_flags & 0xE0) == 0xE0 */
            bool is_dir = ((head_flags & 0x00E0U) == 0x00E0U);
            bool is_encrypted = ((head_flags & 0x0004U) != 0);
            bool is_stored = (method == 0x30);

            char *name = natsu_strdup_len((const char *)(hdr + name_offset), name_size);
            free(hdr);
            if (!name) return NATSU_UNRAR_ERROR_OOM;

            uint64_t data_offset = (uint64_t)header_start + (uint64_t)head_size;
            NatsuUnrarEntry entry = {
                .name = name,
                .is_dir = is_dir,
                .is_stored = is_stored,
                .is_encrypted = is_encrypted,
                .data_offset = data_offset,
                .packed_size = packed_size,
                .unpacked_size = unpacked_size
            };

            if (!append_entry(archive, entry)) {
                free(name);
                return NATSU_UNRAR_ERROR_OOM;
            }

            if (fseeko(archive->file, (off_t)(data_offset + packed_size), SEEK_SET) != 0) {
                return NATSU_UNRAR_ERROR_IO;
            }
        } else {
            uint64_t add_size = 0;
            if ((head_flags & 0x8000U) != 0 && head_size >= 11) {
                uint8_t add_buf[4];
                if (!read_exact(archive->file, add_buf, 4)) {
                    return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
                }
                add_size = read_le32(add_buf);
            }
            uint64_t next_pos = (uint64_t)header_start + (uint64_t)head_size + add_size;
            if (fseeko(archive->file, (off_t)next_pos, SEEK_SET) != 0) {
                return NATSU_UNRAR_ERROR_IO;
            }
        }
    }

    return NATSU_UNRAR_SUCCESS;
}

static NatsuUnrarStatus index_rar5(NatsuUnrarArchive *archive) {
    if (fseeko(archive->file, (off_t)sizeof(RAR5_SIG), SEEK_SET) != 0) {
        return NATSU_UNRAR_ERROR_IO;
    }

    for (;;) {
        uint8_t crc_buf[4];
        size_t got = fread(crc_buf, 1, sizeof(crc_buf), archive->file);
        if (got == 0) break;
        if (got < sizeof(crc_buf)) break;

        uint64_t header_size = 0;
        if (!read_vint_file(archive->file, &header_size)) {
            return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
        }
        if (header_size == 0 || header_size > 16ULL * 1024ULL * 1024ULL) {
            return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
        }

        uint8_t *hdr = (uint8_t *)malloc((size_t)header_size);
        if (!hdr) return NATSU_UNRAR_ERROR_OOM;

        if (!read_exact(archive->file, hdr, (size_t)header_size)) {
            free(hdr);
            return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
        }

        off_t after_header = ftello(archive->file);
        if (after_header < 0) {
            free(hdr);
            return NATSU_UNRAR_ERROR_IO;
        }

        size_t pos = 0;
        uint64_t header_type = 0;
        uint64_t header_flags = 0;
        if (!read_vint_buf(hdr, (size_t)header_size, &pos, &header_type) ||
            !read_vint_buf(hdr, (size_t)header_size, &pos, &header_flags)) {
            free(hdr);
            return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
        }

        uint64_t extra_area_size = 0;
        uint64_t data_area_size = 0;
        if ((header_flags & 0x0001ULL) != 0) {
            if (!read_vint_buf(hdr, (size_t)header_size, &pos, &extra_area_size)) {
                free(hdr);
                return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
            }
        }
        if ((header_flags & 0x0002ULL) != 0) {
            if (!read_vint_buf(hdr, (size_t)header_size, &pos, &data_area_size)) {
                free(hdr);
                return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
            }
        }

        if (header_type == 5) {
            /* End of archive */
            free(hdr);
            break;
        }

        if (header_type == 2) {
            /* File header */
            uint64_t file_flags = 0;
            uint64_t unpacked_size = 0;
            uint64_t attributes = 0;
            uint64_t compression_info = 0;
            uint64_t host_os = 0;
            uint64_t name_len = 0;

            if (!read_vint_buf(hdr, (size_t)header_size, &pos, &file_flags) ||
                !read_vint_buf(hdr, (size_t)header_size, &pos, &unpacked_size) ||
                !read_vint_buf(hdr, (size_t)header_size, &pos, &attributes)) {
                free(hdr);
                return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
            }

            if ((file_flags & 0x0002ULL) != 0) {
                /* mtime (4 bytes) */
                if (pos + 4 > (size_t)header_size) {
                    free(hdr);
                    return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
                }
                pos += 4;
            }
            if ((file_flags & 0x0004ULL) != 0) {
                /* Data CRC32 (4 bytes) */
                if (pos + 4 > (size_t)header_size) {
                    free(hdr);
                    return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
                }
                pos += 4;
            }

            if (!read_vint_buf(hdr, (size_t)header_size, &pos, &compression_info) ||
                !read_vint_buf(hdr, (size_t)header_size, &pos, &host_os) ||
                !read_vint_buf(hdr, (size_t)header_size, &pos, &name_len)) {
                free(hdr);
                return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
            }

            if (pos + name_len > (size_t)header_size) {
                free(hdr);
                return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
            }

            bool is_dir = ((file_flags & 0x0001ULL) != 0);
            /* Compression method is bits 7..9 of compression_info; 0 means stored (uncompressed). */
            uint64_t method = (compression_info >> 7) & 0x07ULL;
            bool is_stored = (method == 0);
            bool is_encrypted = false;

            char *name = natsu_strdup_len((const char *)(hdr + pos), (size_t)name_len);
            free(hdr);
            if (!name) return NATSU_UNRAR_ERROR_OOM;

            NatsuUnrarEntry entry = {
                .name = name,
                .is_dir = is_dir,
                .is_stored = is_stored,
                .is_encrypted = is_encrypted,
                .data_offset = (uint64_t)after_header,
                .packed_size = data_area_size,
                .unpacked_size = unpacked_size
            };

            if (!append_entry(archive, entry)) {
                free(name);
                return NATSU_UNRAR_ERROR_OOM;
            }
        } else {
            free(hdr);
        }

        if (data_area_size > 0) {
            if (fseeko(archive->file, (off_t)((uint64_t)after_header + data_area_size), SEEK_SET) != 0) {
                return NATSU_UNRAR_ERROR_IO;
            }
        }
    }

    return NATSU_UNRAR_SUCCESS;
}

/* Optional dynamic libunrar.dylib / libunrar.so bridge for compressed RAR entries. */
typedef struct {
    char *ArcName;
    wchar_t *ArcNameW;
    unsigned int OpenMode;
    unsigned int OpenResult;
    char *CmtBuf;
    unsigned int CmtBufSize;
    unsigned int CmtSize;
    unsigned int CmtState;
    unsigned int Flags;
    int (*Callback)(unsigned int msg, intptr_t UserData, intptr_t P1, intptr_t P2);
    intptr_t UserData;
    unsigned int Reserved[28];
} LibUnrarOpenArchiveDataEx;

typedef struct {
    char ArcName[1024];
    wchar_t ArcNameW[1024];
    char FileName[1024];
    wchar_t FileNameW[1024];
    unsigned int Flags;
    unsigned int PackSize;
    unsigned int PackSizeHigh;
    unsigned int UnpSize;
    unsigned int UnpSizeHigh;
    unsigned int HostOS;
    unsigned int FileCRC;
    unsigned int FileTime;
    unsigned int UnpVer;
    unsigned int Method;
    unsigned int FileAttr;
    char *CmtBuf;
    unsigned int CmtBufSize;
    unsigned int CmtSize;
    unsigned int CmtState;
    unsigned int DictSize;
    unsigned int HashType;
    char Hash[32];
    unsigned int RedirType;
    wchar_t *RedirName;
    unsigned int RedirNameSize;
    unsigned int DirTarget;
    unsigned int MtimeLow;
    unsigned int MtimeHigh;
    unsigned int CtimeLow;
    unsigned int CtimeHigh;
    unsigned int AtimeLow;
    unsigned int AtimeHigh;
    unsigned int Reserved[988];
} LibUnrarHeaderDataEx;

typedef void *(*FnRAROpenArchiveEx)(LibUnrarOpenArchiveDataEx *);
typedef int (*FnRARCloseArchive)(void *);
typedef int (*FnRARReadHeaderEx)(void *, LibUnrarHeaderDataEx *);
typedef int (*FnRARProcessFile)(void *, int, char *, char *);

typedef struct {
    uint8_t *data;
    size_t size;
    size_t capacity;
    bool oom;
} DynamicExtractSink;

static int libunrar_extract_callback(unsigned int msg, intptr_t user_data, intptr_t p1, intptr_t p2) {
    /* UCM_PROCESSDATA == 1 */
    if (msg != 1) return 1;
    DynamicExtractSink *sink = (DynamicExtractSink *)user_data;
    const uint8_t *chunk = (const uint8_t *)p1;
    size_t chunk_len = (size_t)p2;
    if (!sink || !chunk || chunk_len == 0) return 1;

    if (sink->size + chunk_len > NATSU_UNRAR_MAX_ENTRY_BYTES) {
        sink->oom = true;
        return -1;
    }

    if (sink->size + chunk_len > sink->capacity) {
        size_t next_cap = sink->capacity == 0 ? 65536 : sink->capacity * 2;
        while (next_cap < sink->size + chunk_len) {
            next_cap *= 2;
        }
        uint8_t *next = (uint8_t *)realloc(sink->data, next_cap);
        if (!next) {
            sink->oom = true;
            return -1;
        }
        sink->data = next;
        sink->capacity = next_cap;
    }

    memcpy(sink->data + sink->size, chunk, chunk_len);
    sink->size += chunk_len;
    return 1;
}

static void *load_libunrar_handle(void) {
    static const char *candidates[] = {
#ifdef __APPLE__
        "@rpath/libunrar.dylib",
        "/opt/homebrew/lib/libunrar.dylib",
        "/usr/local/lib/libunrar.dylib",
        "libunrar.dylib",
#else
        "libunrar.so",
        "libunrar.so.5",
#endif
        NULL
    };
    for (size_t i = 0; candidates[i] != NULL; ++i) {
        void *handle = dlopen(candidates[i], RTLD_LAZY | RTLD_LOCAL);
        if (handle) return handle;
    }
    return NULL;
}

static NatsuUnrarStatus extract_via_libunrar(
    const char *archive_path,
    const char *target_name,
    NatsuUnrarBuffer *out_buffer
) {
    void *dl = load_libunrar_handle();
    if (!dl) {
        return NATSU_UNRAR_ERROR_UNSUPPORTED_COMPRESSION;
    }

    FnRAROpenArchiveEx fn_open = (FnRAROpenArchiveEx)dlsym(dl, "RAROpenArchiveEx");
    FnRARCloseArchive fn_close = (FnRARCloseArchive)dlsym(dl, "RARCloseArchive");
    FnRARReadHeaderEx fn_read = (FnRARReadHeaderEx)dlsym(dl, "RARReadHeaderEx");
    FnRARProcessFile fn_process = (FnRARProcessFile)dlsym(dl, "RARProcessFile");

    if (!fn_open || !fn_close || !fn_read || !fn_process) {
        dlclose(dl);
        return NATSU_UNRAR_ERROR_UNSUPPORTED_COMPRESSION;
    }

    DynamicExtractSink sink = { 0 };
    LibUnrarOpenArchiveDataEx open_data;
    memset(&open_data, 0, sizeof(open_data));
    open_data.ArcName = (char *)archive_path;
    open_data.OpenMode = 1; /* RAR_OM_EXTRACT */
    open_data.Callback = libunrar_extract_callback;
    open_data.UserData = (intptr_t)&sink;

    void *handle = fn_open(&open_data);
    if (!handle || open_data.OpenResult != 0) {
        dlclose(dl);
        return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
    }

    LibUnrarHeaderDataEx *header = (LibUnrarHeaderDataEx *)calloc(1, sizeof(LibUnrarHeaderDataEx));
    if (!header) {
        fn_close(handle);
        dlclose(dl);
        return NATSU_UNRAR_ERROR_OOM;
    }

    bool found = false;
    while (fn_read(handle, header) == 0) {
        char normalized[1024];
        size_t n = strlen(header->FileName);
        if (n >= sizeof(normalized)) n = sizeof(normalized) - 1;
        for (size_t i = 0; i < n; ++i) {
            normalized[i] = header->FileName[i] == '\\' ? '/' : header->FileName[i];
        }
        normalized[n] = '\0';

        if (strcmp(normalized, target_name) == 0) {
            /* RAR_TEST == 1 invokes Callback with decoded bytes without writing temp files */
            int rc = fn_process(handle, 1, NULL, NULL);
            found = (rc == 0 && !sink.oom);
            break;
        } else {
            /* RAR_SKIP == 0 */
            if (fn_process(handle, 0, NULL, NULL) != 0) {
                break;
            }
        }
    }

    free(header);
    fn_close(handle);
    dlclose(dl);

    if (sink.oom) {
        free(sink.data);
        return NATSU_UNRAR_ERROR_OOM;
    }
    if (!found) {
        free(sink.data);
        return NATSU_UNRAR_ERROR_CORRUPT_ENTRY;
    }

    out_buffer->data = sink.data;
    out_buffer->size = sink.size;
    return NATSU_UNRAR_SUCCESS;
}

NatsuUnrarStatus natsu_unrar_open(const char *path, NatsuUnrarArchive **out_archive) {
    if (!path || !out_archive) {
        return NATSU_UNRAR_ERROR_INVALID_ARGS;
    }
    *out_archive = NULL;

    FILE *f = fopen(path, "rb");
    if (!f) {
        return NATSU_UNRAR_ERROR_IO;
    }

    uint8_t sig[8];
    size_t sig_read = fread(sig, 1, sizeof(sig), f);
    RarFormatVersion version;
    if (sig_read >= sizeof(RAR5_SIG) && memcmp(sig, RAR5_SIG, sizeof(RAR5_SIG)) == 0) {
        version = RAR_FORMAT_5;
    } else if (sig_read >= sizeof(RAR4_SIG) && memcmp(sig, RAR4_SIG, sizeof(RAR4_SIG)) == 0) {
        version = RAR_FORMAT_4;
    } else {
        fclose(f);
        return NATSU_UNRAR_ERROR_INVALID_ARCHIVE;
    }

    NatsuUnrarArchive *archive = (NatsuUnrarArchive *)calloc(1, sizeof(NatsuUnrarArchive));
    if (!archive) {
        fclose(f);
        return NATSU_UNRAR_ERROR_OOM;
    }

    archive->path = natsu_strdup_len(path, strlen(path));
    if (!archive->path) {
        fclose(f);
        free(archive);
        return NATSU_UNRAR_ERROR_OOM;
    }
    archive->file = f;
    archive->version = version;

    NatsuUnrarStatus status = (version == RAR_FORMAT_5)
        ? index_rar5(archive)
        : index_rar4(archive);

    if (status != NATSU_UNRAR_SUCCESS) {
        natsu_unrar_close(archive);
        return status;
    }

    *out_archive = archive;
    return NATSU_UNRAR_SUCCESS;
}

size_t natsu_unrar_entry_count(const NatsuUnrarArchive *archive) {
    return archive ? archive->count : 0;
}

const char *natsu_unrar_entry_name(const NatsuUnrarArchive *archive, size_t index) {
    if (!archive || index >= archive->count) return NULL;
    return archive->entries[index].name;
}

bool natsu_unrar_entry_is_dir(const NatsuUnrarArchive *archive, size_t index) {
    if (!archive || index >= archive->count) return false;
    return archive->entries[index].is_dir;
}

uint64_t natsu_unrar_entry_unpacked_size(const NatsuUnrarArchive *archive, size_t index) {
    if (!archive || index >= archive->count) return 0;
    return archive->entries[index].unpacked_size;
}

NatsuUnrarStatus natsu_unrar_extract_entry(
    NatsuUnrarArchive *archive,
    size_t index,
    NatsuUnrarBuffer *out_buffer
) {
    if (!archive || !out_buffer) {
        return NATSU_UNRAR_ERROR_INVALID_ARGS;
    }
    out_buffer->data = NULL;
    out_buffer->size = 0;

    if (index >= archive->count) {
        return NATSU_UNRAR_ERROR_INDEX_OUT_OF_RANGE;
    }

    const NatsuUnrarEntry *entry = &archive->entries[index];
    if (entry->is_encrypted) {
        return NATSU_UNRAR_ERROR_ENCRYPTED;
    }
    if (entry->is_dir) {
        return NATSU_UNRAR_SUCCESS;
    }

    if (entry->is_stored) {
        if (entry->packed_size > NATSU_UNRAR_MAX_ENTRY_BYTES) {
            return NATSU_UNRAR_ERROR_OOM;
        }
        size_t size = (size_t)entry->packed_size;
        uint8_t *buf = (uint8_t *)malloc(size > 0 ? size : 1);
        if (!buf) {
            return NATSU_UNRAR_ERROR_OOM;
        }
        if (fseeko(archive->file, (off_t)entry->data_offset, SEEK_SET) != 0 ||
            !read_exact(archive->file, buf, size)) {
            free(buf);
            return NATSU_UNRAR_ERROR_IO;
        }
        out_buffer->data = buf;
        out_buffer->size = size;
        return NATSU_UNRAR_SUCCESS;
    }

    return extract_via_libunrar(archive->path, entry->name, out_buffer);
}

void natsu_unrar_free_buffer(NatsuUnrarBuffer *buffer) {
    if (!buffer) return;
    free(buffer->data);
    buffer->data = NULL;
    buffer->size = 0;
}

void natsu_unrar_close(NatsuUnrarArchive *archive) {
    if (!archive) return;
    if (archive->file) {
        fclose(archive->file);
    }
    for (size_t i = 0; i < archive->count; ++i) {
        free(archive->entries[i].name);
    }
    free(archive->entries);
    free(archive->path);
    free(archive);
}
