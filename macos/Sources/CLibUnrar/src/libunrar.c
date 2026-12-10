#ifndef _POSIX_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif

#include "libunrar.h"

#include <dlfcn.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>

typedef struct {
    char *name;
    uint64_t data_offset;
    uint64_t packed_size;
    uint64_t unpacked_size;
    bool is_directory;
    bool is_stored;
} NatsuUnrarEntry;

struct NatsuUnrarArchive {
    FILE *file;
    char *file_path;
    NatsuUnrarFormat format;
    NatsuUnrarEntry *entries;
    size_t entry_count;
    size_t entry_capacity;
    pthread_mutex_t lock;
};

static pthread_mutex_t g_handle_count_lock = PTHREAD_MUTEX_INITIALIZER;
static int64_t g_active_handle_count = 0;

static void increment_handle_count(void) {
    pthread_mutex_lock(&g_handle_count_lock);
    g_active_handle_count += 1;
    pthread_mutex_unlock(&g_handle_count_lock);
}

static void decrement_handle_count(void) {
    pthread_mutex_lock(&g_handle_count_lock);
    if (g_active_handle_count > 0) {
        g_active_handle_count -= 1;
    }
    pthread_mutex_unlock(&g_handle_count_lock);
}

int64_t natsu_unrar_active_handle_count(void) {
    pthread_mutex_lock(&g_handle_count_lock);
    int64_t count = g_active_handle_count;
    pthread_mutex_unlock(&g_handle_count_lock);
    return count;
}

static uint16_t read_u16_le(const uint8_t *p) {
    return (uint16_t)p[0] | ((uint16_t)p[1] << 8);
}

static uint32_t read_u32_le(const uint8_t *p) {
    return (uint32_t)p[0]
        | ((uint32_t)p[1] << 8)
        | ((uint32_t)p[2] << 16)
        | ((uint32_t)p[3] << 24);
}

static bool read_exact(FILE *fp, uint8_t *buf, size_t len) {
    if (len == 0) {
        return true;
    }
    return fread(buf, 1, len, fp) == len;
}

static bool seek_abs(FILE *fp, uint64_t offset) {
    return fseeko(fp, (off_t)offset, SEEK_SET) == 0;
}

static uint64_t tell_abs(FILE *fp) {
    off_t pos = ftello(fp);
    return pos < 0 ? 0 : (uint64_t)pos;
}

static bool read_vint(FILE *fp, uint64_t *out_value, size_t *out_bytes_read) {
    uint64_t value = 0;
    unsigned int shift = 0;
    size_t count = 0;

    for (int i = 0; i < 10; i++) {
        uint8_t byte = 0;
        if (fread(&byte, 1, 1, fp) != 1) {
            return false;
        }
        count += 1;
        value |= ((uint64_t)(byte & 0x7Fu)) << shift;
        if ((byte & 0x80u) == 0) {
            if (out_value) *out_value = value;
            if (out_bytes_read) *out_bytes_read = count;
            return true;
        }
        shift += 7;
    }
    return false;
}

static bool append_entry(NatsuUnrarArchive *archive, NatsuUnrarEntry entry) {
    if (archive->entry_count >= archive->entry_capacity) {
        size_t next_cap = archive->entry_capacity == 0 ? 16 : archive->entry_capacity * 2;
        NatsuUnrarEntry *grown = (NatsuUnrarEntry *)realloc(
            archive->entries,
            next_cap * sizeof(NatsuUnrarEntry)
        );
        if (!grown) {
            return false;
        }
        archive->entries = grown;
        archive->entry_capacity = next_cap;
    }
    archive->entries[archive->entry_count++] = entry;
    return true;
}

static NatsuUnrarStatus parse_rar4(NatsuUnrarArchive *archive, uint64_t file_size) {
    uint64_t offset = 7; /* Past "Rar!\x1a\x07\x00" */

    while (offset + 7 <= file_size) {
        if (!seek_abs(archive->file, offset)) {
            return NATSU_UNRAR_ERROR_IO;
        }
        uint8_t base[7];
        if (!read_exact(archive->file, base, sizeof(base))) {
            break;
        }

        uint8_t head_type = base[2];
        uint16_t head_flags = read_u16_le(base + 3);
        uint16_t head_size = read_u16_le(base + 5);

        if (head_size < 7) {
            return NATSU_UNRAR_ERROR_CORRUPT;
        }
        if (head_type == 0x7B) {
            /* End-of-archive marker */
            break;
        }

        uint64_t add_size = 0;
        if (head_type == 0x74) {
            /* File header */
            if (head_size < 32) {
                return NATSU_UNRAR_ERROR_CORRUPT;
            }
            uint8_t fhdr[25];
            if (!read_exact(archive->file, fhdr, sizeof(fhdr))) {
                return NATSU_UNRAR_ERROR_CORRUPT;
            }
            uint64_t pack_size = read_u32_le(fhdr + 0);
            uint64_t unp_size = read_u32_le(fhdr + 4);
            uint8_t method = fhdr[18];
            uint16_t name_size = read_u16_le(fhdr + 19);

            if ((head_flags & 0x0100u) != 0) {
                /* 64-bit high sizes */
                uint8_t high[8];
                if (!read_exact(archive->file, high, sizeof(high))) {
                    return NATSU_UNRAR_ERROR_CORRUPT;
                }
                pack_size |= ((uint64_t)read_u32_le(high + 0)) << 32;
                unp_size |= ((uint64_t)read_u32_le(high + 4)) << 32;
            }

            if (name_size > head_size) {
                return NATSU_UNRAR_ERROR_CORRUPT;
            }

            char *name = (char *)malloc((size_t)name_size + 1);
            if (!name) {
                return NATSU_UNRAR_ERROR_OOM;
            }
            if (!read_exact(archive->file, (uint8_t *)name, name_size)) {
                free(name);
                return NATSU_UNRAR_ERROR_CORRUPT;
            }
            name[name_size] = '\0';

            /* Normalize Windows backslashes to forward slashes */
            for (size_t i = 0; i < name_size; i++) {
                if (name[i] == '\\') name[i] = '/';
            }

            bool is_dir = (head_flags & 0x00E0u) == 0x00E0u;
            uint64_t data_offset = offset + head_size;
            if (data_offset + pack_size > file_size) {
                free(name);
                return NATSU_UNRAR_ERROR_CORRUPT;
            }

            NatsuUnrarEntry entry;
            entry.name = name;
            entry.data_offset = data_offset;
            entry.packed_size = pack_size;
            entry.unpacked_size = unp_size;
            entry.is_directory = is_dir;
            entry.is_stored = (method == 0x30);

            if (!append_entry(archive, entry)) {
                free(name);
                return NATSU_UNRAR_ERROR_OOM;
            }

            add_size = pack_size;
        } else if ((head_flags & 0x8000u) != 0) {
            uint8_t sz[4];
            if (!read_exact(archive->file, sz, sizeof(sz))) {
                break;
            }
            add_size = read_u32_le(sz);
        }

        uint64_t next_offset = offset + head_size + add_size;
        if (next_offset <= offset || next_offset > file_size) {
            break;
        }
        offset = next_offset;
    }

    return NATSU_UNRAR_SUCCESS;
}

static NatsuUnrarStatus parse_rar5(NatsuUnrarArchive *archive, uint64_t file_size) {
    uint64_t offset = 8; /* Past "Rar!\x1a\x07\x01\x00" */

    while (offset + 5 <= file_size) {
        if (!seek_abs(archive->file, offset)) {
            return NATSU_UNRAR_ERROR_IO;
        }

        uint8_t crc_buf[4];
        if (!read_exact(archive->file, crc_buf, sizeof(crc_buf))) {
            break;
        }

        uint64_t head_size = 0;
        size_t head_size_len = 0;
        if (!read_vint(archive->file, &head_size, &head_size_len)) {
            return NATSU_UNRAR_ERROR_CORRUPT;
        }

        uint64_t header_body_start = offset + 4 + head_size_len;
        uint64_t header_end = header_body_start + head_size;
        if (header_end > file_size) {
            return NATSU_UNRAR_ERROR_CORRUPT;
        }

        uint64_t head_type = 0;
        uint64_t head_flags = 0;
        if (!read_vint(archive->file, &head_type, NULL) ||
            !read_vint(archive->file, &head_flags, NULL)) {
            return NATSU_UNRAR_ERROR_CORRUPT;
        }

        uint64_t extra_size = 0;
        uint64_t data_size = 0;
        if ((head_flags & 0x0001u) != 0) {
            if (!read_vint(archive->file, &extra_size, NULL)) {
                return NATSU_UNRAR_ERROR_CORRUPT;
            }
        }
        if ((head_flags & 0x0002u) != 0) {
            if (!read_vint(archive->file, &data_size, NULL)) {
                return NATSU_UNRAR_ERROR_CORRUPT;
            }
        }

        if (head_type == 5) {
            /* End of archive */
            break;
        }

        if (head_type == 2) {
            /* File header */
            uint64_t file_flags = 0;
            uint64_t unp_size = 0;
            uint64_t attr = 0;
            if (!read_vint(archive->file, &file_flags, NULL) ||
                !read_vint(archive->file, &unp_size, NULL) ||
                !read_vint(archive->file, &attr, NULL)) {
                return NATSU_UNRAR_ERROR_CORRUPT;
            }

            if ((file_flags & 0x0002u) != 0) {
                uint8_t mtime[4];
                if (!read_exact(archive->file, mtime, sizeof(mtime))) {
                    return NATSU_UNRAR_ERROR_CORRUPT;
                }
            }
            if ((file_flags & 0x0004u) != 0) {
                uint8_t data_crc[4];
                if (!read_exact(archive->file, data_crc, sizeof(data_crc))) {
                    return NATSU_UNRAR_ERROR_CORRUPT;
                }
            }

            uint64_t comp_info = 0;
            uint64_t host_os = 0;
            uint64_t name_len = 0;
            if (!read_vint(archive->file, &comp_info, NULL) ||
                !read_vint(archive->file, &host_os, NULL) ||
                !read_vint(archive->file, &name_len, NULL)) {
                return NATSU_UNRAR_ERROR_CORRUPT;
            }

            uint64_t cur_pos = tell_abs(archive->file);
            if (cur_pos + name_len > header_end) {
                return NATSU_UNRAR_ERROR_CORRUPT;
            }

            char *name = (char *)malloc((size_t)name_len + 1);
            if (!name) {
                return NATSU_UNRAR_ERROR_OOM;
            }
            if (!read_exact(archive->file, (uint8_t *)name, (size_t)name_len)) {
                free(name);
                return NATSU_UNRAR_ERROR_CORRUPT;
            }
            name[name_len] = '\0';

            for (size_t i = 0; i < (size_t)name_len; i++) {
                if (name[i] == '\\') name[i] = '/';
            }

            uint64_t method = (comp_info >> 7) & 0x07u;
            bool is_dir = (file_flags & 0x0001u) != 0;
            if (header_end + data_size > file_size) {
                free(name);
                return NATSU_UNRAR_ERROR_CORRUPT;
            }

            NatsuUnrarEntry entry;
            entry.name = name;
            entry.data_offset = header_end;
            entry.packed_size = data_size;
            entry.unpacked_size = unp_size;
            entry.is_directory = is_dir;
            entry.is_stored = (method == 0);

            if (!append_entry(archive, entry)) {
                free(name);
                return NATSU_UNRAR_ERROR_OOM;
            }
        }

        uint64_t next_offset = header_end + data_size;
        if (next_offset <= offset || next_offset > file_size) {
            break;
        }
        offset = next_offset;
    }

    return NATSU_UNRAR_SUCCESS;
}

/* Optional dynamic libunrar.dylib fallback for LZ-compressed RAR4/RAR5 entries */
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
    int (*Callback)(unsigned int msg, long user_data, long p1, long p2);
    long UserData;
    unsigned int Reserved[28];
} NatsuDynamicRarOpenDataEx;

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
} NatsuDynamicRarHeaderDataEx;

typedef struct {
    uint8_t *buffer;
    size_t length;
    size_t capacity;
    bool oom;
} NatsuDynamicCollectState;

static int dynamic_unrar_callback(unsigned int msg, long user_data, long p1, long p2) {
    /* UCM_PROCESSDATA == 1 */
    if (msg != 1) {
        return 1;
    }
    NatsuDynamicCollectState *state = (NatsuDynamicCollectState *)user_data;
    const uint8_t *chunk = (const uint8_t *)p1;
    size_t chunk_len = (size_t)p2;
    if (!state || !chunk || chunk_len == 0) {
        return 1;
    }
    if (state->length + chunk_len > state->capacity) {
        size_t next_cap = state->capacity == 0 ? 4096 : state->capacity * 2;
        while (next_cap < state->length + chunk_len) {
            next_cap *= 2;
        }
        uint8_t *grown = (uint8_t *)realloc(state->buffer, next_cap);
        if (!grown) {
            state->oom = true;
            return -1;
        }
        state->buffer = grown;
        state->capacity = next_cap;
    }
    memcpy(state->buffer + state->length, chunk, chunk_len);
    state->length += chunk_len;
    return 1;
}

static NatsuUnrarStatus extract_via_dynamic_libunrar(
    const char *file_path,
    const char *target_name,
    uint8_t **out_data,
    size_t *out_length
) {
    static const char *const kLibPaths[] = {
        "libunrar.dylib",
        "/opt/homebrew/lib/libunrar.dylib",
        "/usr/local/lib/libunrar.dylib",
        "libunrar.so"
    };

    void *handle = NULL;
    for (size_t i = 0; i < sizeof(kLibPaths) / sizeof(kLibPaths[0]); i++) {
        handle = dlopen(kLibPaths[i], RTLD_LAZY);
        if (handle) break;
    }
    if (!handle) {
        return NATSU_UNRAR_ERROR_UNSUPPORTED_COMPRESSION;
    }

    typedef void *(*OpenFn)(NatsuDynamicRarOpenDataEx *);
    typedef int (*ReadHeaderFn)(void *, NatsuDynamicRarHeaderDataEx *);
    typedef int (*ProcessFn)(void *, int, char *, char *);
    typedef int (*CloseFn)(void *);

    OpenFn open_fn = (OpenFn)dlsym(handle, "RAROpenArchiveEx");
    ReadHeaderFn read_fn = (ReadHeaderFn)dlsym(handle, "RARReadHeaderEx");
    ProcessFn proc_fn = (ProcessFn)dlsym(handle, "RARProcessFile");
    CloseFn close_fn = (CloseFn)dlsym(handle, "RARCloseArchive");

    if (!open_fn || !read_fn || !proc_fn || !close_fn) {
        dlclose(handle);
        return NATSU_UNRAR_ERROR_UNSUPPORTED_COMPRESSION;
    }

    NatsuDynamicCollectState state;
    memset(&state, 0, sizeof(state));

    NatsuDynamicRarOpenDataEx open_data;
    memset(&open_data, 0, sizeof(open_data));
    open_data.ArcName = (char *)file_path;
    open_data.OpenMode = 1; /* RAR_OM_EXTRACT */
    open_data.Callback = dynamic_unrar_callback;
    open_data.UserData = (long)&state;

    void *rar = open_fn(&open_data);
    if (!rar || open_data.OpenResult != 0) {
        dlclose(handle);
        return NATSU_UNRAR_ERROR_IO;
    }

    NatsuDynamicRarHeaderDataEx *hdr = (NatsuDynamicRarHeaderDataEx *)calloc(1, sizeof(*hdr));
    if (!hdr) {
        close_fn(rar);
        dlclose(handle);
        return NATSU_UNRAR_ERROR_OOM;
    }

    bool found = false;
    while (read_fn(rar, hdr) == 0) {
        /* Normalize backslashes for comparison */
        for (size_t i = 0; hdr->FileName[i] != '\0'; i++) {
            if (hdr->FileName[i] == '\\') hdr->FileName[i] = '/';
        }
        if (strcmp(hdr->FileName, target_name) == 0) {
            /* RAR_TEST == 1 triggers UCM_PROCESSDATA callback without writing to disk */
            int rc = proc_fn(rar, 1, NULL, NULL);
            found = (rc == 0 && !state.oom);
            break;
        } else {
            /* RAR_SKIP == 0 */
            if (proc_fn(rar, 0, NULL, NULL) != 0) {
                break;
            }
        }
    }

    free(hdr);
    close_fn(rar);
    dlclose(handle);

    if (state.oom) {
        free(state.buffer);
        return NATSU_UNRAR_ERROR_OOM;
    }
    if (!found) {
        free(state.buffer);
        return NATSU_UNRAR_ERROR_UNSUPPORTED_COMPRESSION;
    }

    *out_data = state.buffer;
    *out_length = state.length;
    return NATSU_UNRAR_SUCCESS;
}

NatsuUnrarStatus natsu_unrar_open_file(
    const char *file_path,
    NatsuUnrarArchive **out_archive
) {
    if (!file_path || !out_archive) {
        return NATSU_UNRAR_ERROR_INVALID_ARGS;
    }
    *out_archive = NULL;

    FILE *fp = fopen(file_path, "rb");
    if (!fp) {
        return NATSU_UNRAR_ERROR_IO;
    }

    if (fseeko(fp, 0, SEEK_END) != 0) {
        fclose(fp);
        return NATSU_UNRAR_ERROR_IO;
    }
    uint64_t file_size = tell_abs(fp);
    if (!seek_abs(fp, 0)) {
        fclose(fp);
        return NATSU_UNRAR_ERROR_IO;
    }

    uint8_t sig[8];
    if (file_size < 7 || !read_exact(fp, sig, file_size >= 8 ? 8 : 7)) {
        fclose(fp);
        return NATSU_UNRAR_ERROR_CORRUPT;
    }

    static const uint8_t kRar4Sig[7] = { 0x52, 0x61, 0x72, 0x21, 0x1A, 0x07, 0x00 };
    static const uint8_t kRar5Sig[8] = { 0x52, 0x61, 0x72, 0x21, 0x1A, 0x07, 0x01, 0x00 };

    NatsuUnrarFormat format = NATSU_UNRAR_FORMAT_UNKNOWN;
    if (file_size >= 8 && memcmp(sig, kRar5Sig, sizeof(kRar5Sig)) == 0) {
        format = NATSU_UNRAR_FORMAT_RAR5;
    } else if (memcmp(sig, kRar4Sig, sizeof(kRar4Sig)) == 0) {
        format = NATSU_UNRAR_FORMAT_RAR4;
    } else {
        fclose(fp);
        return NATSU_UNRAR_ERROR_CORRUPT;
    }

    NatsuUnrarArchive *archive = (NatsuUnrarArchive *)calloc(1, sizeof(NatsuUnrarArchive));
    if (!archive) {
        fclose(fp);
        return NATSU_UNRAR_ERROR_OOM;
    }

    size_t path_len = strlen(file_path);
    archive->file_path = (char *)malloc(path_len + 1);
    if (!archive->file_path) {
        free(archive);
        fclose(fp);
        return NATSU_UNRAR_ERROR_OOM;
    }
    memcpy(archive->file_path, file_path, path_len + 1);
    archive->file = fp;
    archive->format = format;
    pthread_mutex_init(&archive->lock, NULL);
    increment_handle_count();

    NatsuUnrarStatus status = (format == NATSU_UNRAR_FORMAT_RAR5)
        ? parse_rar5(archive, file_size)
        : parse_rar4(archive, file_size);

    if (status != NATSU_UNRAR_SUCCESS) {
        natsu_unrar_close(archive);
        return status;
    }

    *out_archive = archive;
    return NATSU_UNRAR_SUCCESS;
}

NatsuUnrarFormat natsu_unrar_get_format(const NatsuUnrarArchive *archive) {
    if (!archive) return NATSU_UNRAR_FORMAT_UNKNOWN;
    return archive->format;
}

size_t natsu_unrar_entry_count(const NatsuUnrarArchive *archive) {
    if (!archive) return 0;
    return archive->entry_count;
}

NatsuUnrarStatus natsu_unrar_entry_info(
    const NatsuUnrarArchive *archive,
    size_t index,
    NatsuUnrarEntryInfo *out_info
) {
    if (!archive || !out_info) {
        return NATSU_UNRAR_ERROR_INVALID_ARGS;
    }
    if (index >= archive->entry_count) {
        return NATSU_UNRAR_ERROR_OUT_OF_RANGE;
    }
    const NatsuUnrarEntry *e = &archive->entries[index];
    out_info->name = e->name;
    out_info->unpacked_size = e->unpacked_size;
    out_info->packed_size = e->packed_size;
    out_info->is_directory = e->is_directory;
    out_info->is_stored = e->is_stored;
    return NATSU_UNRAR_SUCCESS;
}

NatsuUnrarStatus natsu_unrar_extract_entry(
    NatsuUnrarArchive *archive,
    size_t index,
    uint8_t **out_data,
    size_t *out_length
) {
    if (!archive || !out_data || !out_length) {
        return NATSU_UNRAR_ERROR_INVALID_ARGS;
    }
    *out_data = NULL;
    *out_length = 0;

    pthread_mutex_lock(&archive->lock);
    if (!archive->file) {
        pthread_mutex_unlock(&archive->lock);
        return NATSU_UNRAR_ERROR_CLOSED;
    }
    if (index >= archive->entry_count) {
        pthread_mutex_unlock(&archive->lock);
        return NATSU_UNRAR_ERROR_OUT_OF_RANGE;
    }

    const NatsuUnrarEntry *e = &archive->entries[index];
    if (e->is_directory) {
        pthread_mutex_unlock(&archive->lock);
        return NATSU_UNRAR_ERROR_INVALID_ARGS;
    }

    if (e->is_stored) {
        size_t len = (size_t)e->packed_size;
        uint8_t *buf = (uint8_t *)malloc(len > 0 ? len : 1);
        if (!buf) {
            pthread_mutex_unlock(&archive->lock);
            return NATSU_UNRAR_ERROR_OOM;
        }
        if (!seek_abs(archive->file, e->data_offset) || !read_exact(archive->file, buf, len)) {
            free(buf);
            pthread_mutex_unlock(&archive->lock);
            return NATSU_UNRAR_ERROR_IO;
        }
        *out_data = buf;
        *out_length = len;
        pthread_mutex_unlock(&archive->lock);
        return NATSU_UNRAR_SUCCESS;
    }

    char *path_copy = archive->file_path ? strdup(archive->file_path) : NULL;
    char *name_copy = e->name ? strdup(e->name) : NULL;
    pthread_mutex_unlock(&archive->lock);

    if (!path_copy || !name_copy) {
        free(path_copy);
        free(name_copy);
        return NATSU_UNRAR_ERROR_OOM;
    }

    NatsuUnrarStatus status = extract_via_dynamic_libunrar(
        path_copy,
        name_copy,
        out_data,
        out_length
    );
    free(path_copy);
    free(name_copy);
    return status;
}

void natsu_unrar_close(NatsuUnrarArchive *archive) {
    if (!archive) return;

    pthread_mutex_lock(&archive->lock);
    if (archive->file) {
        fclose(archive->file);
        archive->file = NULL;
        decrement_handle_count();
    }
    pthread_mutex_unlock(&archive->lock);

    for (size_t i = 0; i < archive->entry_count; i++) {
        free(archive->entries[i].name);
    }
    free(archive->entries);
    free(archive->file_path);
    pthread_mutex_destroy(&archive->lock);
    free(archive);
}

void natsu_unrar_free_buffer(uint8_t *buffer) {
    free(buffer);
}
