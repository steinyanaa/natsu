#include "libunrar.h"

#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>

/* ─── Internal types ──────────────────────────────────────────────────────── */

typedef struct {
    char *name;
    bool is_directory;
    uint64_t packed_size;
    uint64_t unpacked_size;
    uint64_t data_offset;
    uint8_t compression_method;
    bool is_stored;
    bool is_rar5;
} NatsuUnrarEntry;

struct NatsuUnrarArchive {
    int fd;
    char *file_path;
    uint64_t file_size;
    bool is_rar5;
    NatsuUnrarEntry *entries;
    size_t entry_count;
    size_t entry_capacity;
};

/* ─── Low-level POSIX pread helpers (zero full-file buffering) ────────────── */

static bool pread_exact(int fd, void *buf, size_t count, uint64_t offset) {
    uint8_t *dst = (uint8_t *)buf;
    size_t total = 0;
    while (total < count) {
        ssize_t n = pread(fd, dst + total, count - total, (off_t)(offset + total));
        if (n < 0) {
            if (errno == EINTR) continue;
            return false;
        }
        if (n == 0) {
            return false;
        }
        total += (size_t)n;
    }
    return true;
}

static uint16_t read_le16(const uint8_t *p) {
    return (uint16_t)p[0] | ((uint16_t)p[1] << 8);
}

static uint32_t read_le32(const uint8_t *p) {
    return (uint32_t)p[0]
        | ((uint32_t)p[1] << 8)
        | ((uint32_t)p[2] << 16)
        | ((uint32_t)p[3] << 24);
}

static bool read_vint(const uint8_t *buf, size_t len, size_t *pos, uint64_t *out) {
    uint64_t value = 0;
    unsigned shift = 0;
    while (*pos < len && shift < 64) {
        uint8_t byte = buf[*pos];
        (*pos)++;
        value |= (uint64_t)(byte & 0x7F) << shift;
        if ((byte & 0x80) == 0) {
            *out = value;
            return true;
        }
        shift += 7;
    }
    return false;
}

static bool read_vint_from_fd(int fd, uint64_t file_size, uint64_t *offset, uint64_t *out) {
    uint64_t value = 0;
    unsigned shift = 0;
    while (*offset < file_size && shift < 64) {
        uint8_t byte = 0;
        if (!pread_exact(fd, &byte, 1, *offset)) {
            return false;
        }
        (*offset)++;
        value |= (uint64_t)(byte & 0x7F) << shift;
        if ((byte & 0x80) == 0) {
            *out = value;
            return true;
        }
        shift += 7;
    }
    return false;
}

static NatsuUnrarStatus append_entry(NatsuUnrarArchive *archive, const NatsuUnrarEntry *entry) {
    if (archive->entry_count >= archive->entry_capacity) {
        size_t new_cap = archive->entry_capacity == 0 ? 32 : archive->entry_capacity * 2;
        NatsuUnrarEntry *grown = (NatsuUnrarEntry *)realloc(
            archive->entries,
            new_cap * sizeof(NatsuUnrarEntry)
        );
        if (!grown) {
            return NATSU_UNRAR_ERROR_OOM;
        }
        archive->entries = grown;
        archive->entry_capacity = new_cap;
    }
    archive->entries[archive->entry_count++] = *entry;
    return NATSU_UNRAR_OK;
}

/* ─── RAR4 (Rar!\x1A\x07\x00) index parser ────────────────────────────────── */

static NatsuUnrarStatus index_rar4(NatsuUnrarArchive *archive) {
    uint64_t pos = 7; /* after 7-byte RAR4 marker */

    while (pos + 7 <= archive->file_size) {
        uint8_t base[7];
        if (!pread_exact(archive->fd, base, 7, pos)) {
            return NATSU_UNRAR_ERROR_IO;
        }

        uint8_t head_type = base[2];
        uint16_t head_flags = read_le16(base + 3);
        uint16_t head_size = read_le16(base + 5);

        if (head_size < 7 || pos + head_size > archive->file_size) {
            return NATSU_UNRAR_ERROR_FORMAT;
        }

        /* End of archive block */
        if (head_type == 0x7B) {
            break;
        }

        uint64_t add_size = 0;
        if (head_type == 0x74) {
            /* FILE_HEAD */
            if (head_size < 32) {
                return NATSU_UNRAR_ERROR_FORMAT;
            }
            uint8_t *hdr = (uint8_t *)malloc(head_size);
            if (!hdr) {
                return NATSU_UNRAR_ERROR_OOM;
            }
            if (!pread_exact(archive->fd, hdr, head_size, pos)) {
                free(hdr);
                return NATSU_UNRAR_ERROR_IO;
            }

            uint64_t pack_size = read_le32(hdr + 7);
            uint64_t unp_size = read_le32(hdr + 11);
            uint8_t method = hdr[25];
            uint16_t name_size = read_le16(hdr + 26);
            size_t name_offset = 32;

            if ((head_flags & 0x0100) != 0) {
                if (head_size < 40) {
                    free(hdr);
                    return NATSU_UNRAR_ERROR_FORMAT;
                }
                pack_size |= ((uint64_t)read_le32(hdr + 32) << 32);
                unp_size |= ((uint64_t)read_le32(hdr + 36) << 32);
                name_offset = 40;
            }

            if (name_offset + name_size > head_size) {
                free(hdr);
                return NATSU_UNRAR_ERROR_FORMAT;
            }

            char *name = (char *)malloc((size_t)name_size + 1);
            if (!name) {
                free(hdr);
                return NATSU_UNRAR_ERROR_OOM;
            }
            memcpy(name, hdr + name_offset, name_size);
            name[name_size] = '\0';
            /* Normalize backslash separators to forward slashes */
            for (size_t i = 0; i < name_size; ++i) {
                if (name[i] == '\\') name[i] = '/';
            }

            NatsuUnrarEntry entry;
            memset(&entry, 0, sizeof(entry));
            entry.name = name;
            entry.is_directory = ((head_flags & 0x00E0) == 0x00E0);
            entry.packed_size = pack_size;
            entry.unpacked_size = unp_size;
            entry.data_offset = pos + head_size;
            entry.compression_method = method;
            entry.is_stored = (method == 0x30);
            entry.is_rar5 = false;

            free(hdr);

            if (entry.data_offset + pack_size > archive->file_size) {
                free(name);
                return NATSU_UNRAR_ERROR_FORMAT;
            }

            NatsuUnrarStatus st = append_entry(archive, &entry);
            if (st != NATSU_UNRAR_OK) {
                free(name);
                return st;
            }

            add_size = pack_size;
        } else if ((head_flags & 0x8000) != 0) {
            if (head_size < 11) {
                return NATSU_UNRAR_ERROR_FORMAT;
            }
            uint8_t add_buf[4];
            if (!pread_exact(archive->fd, add_buf, 4, pos + 7)) {
                return NATSU_UNRAR_ERROR_IO;
            }
            add_size = read_le32(add_buf);
        }

        uint64_t next_pos = pos + head_size + add_size;
        if (next_pos <= pos) {
            return NATSU_UNRAR_ERROR_FORMAT;
        }
        pos = next_pos;
    }

    return NATSU_UNRAR_OK;
}

/* ─── RAR5 (Rar!\x1A\x07\x01\x00) index parser ────────────────────────────── */

static NatsuUnrarStatus index_rar5(NatsuUnrarArchive *archive) {
    uint64_t pos = 8; /* after 8-byte RAR5 signature */

    while (pos + 5 <= archive->file_size) {
        /* 4-byte header CRC32 */
        pos += 4;

        uint64_t head_size = 0;
        if (!read_vint_from_fd(archive->fd, archive->file_size, &pos, &head_size)) {
            return NATSU_UNRAR_ERROR_FORMAT;
        }
        if (head_size == 0 || head_size > (16ULL * 1024ULL * 1024ULL) || pos + head_size > archive->file_size) {
            return NATSU_UNRAR_ERROR_FORMAT;
        }

        uint8_t *hdr = (uint8_t *)malloc((size_t)head_size);
        if (!hdr) {
            return NATSU_UNRAR_ERROR_OOM;
        }
        if (!pread_exact(archive->fd, hdr, (size_t)head_size, pos)) {
            free(hdr);
            return NATSU_UNRAR_ERROR_IO;
        }

        uint64_t data_offset = pos + head_size;
        size_t cursor = 0;
        uint64_t head_type = 0;
        uint64_t head_flags = 0;
        uint64_t extra_size = 0;
        uint64_t data_size = 0;

        if (!read_vint(hdr, (size_t)head_size, &cursor, &head_type) ||
            !read_vint(hdr, (size_t)head_size, &cursor, &head_flags)) {
            free(hdr);
            return NATSU_UNRAR_ERROR_FORMAT;
        }

        if ((head_flags & 0x0001) != 0) {
            if (!read_vint(hdr, (size_t)head_size, &cursor, &extra_size)) {
                free(hdr);
                return NATSU_UNRAR_ERROR_FORMAT;
            }
        }
        if ((head_flags & 0x0002) != 0) {
            if (!read_vint(hdr, (size_t)head_size, &cursor, &data_size)) {
                free(hdr);
                return NATSU_UNRAR_ERROR_FORMAT;
            }
        }

        /* End of archive header (type 5) */
        if (head_type == 5) {
            free(hdr);
            break;
        }

        /* File header (type 2) */
        if (head_type == 2) {
            uint64_t file_flags = 0;
            uint64_t unp_size = 0;
            uint64_t file_attr = 0;
            uint64_t comp_info = 0;
            uint64_t host_os = 0;
            uint64_t name_len = 0;

            if (!read_vint(hdr, (size_t)head_size, &cursor, &file_flags) ||
                !read_vint(hdr, (size_t)head_size, &cursor, &unp_size) ||
                !read_vint(hdr, (size_t)head_size, &cursor, &file_attr)) {
                free(hdr);
                return NATSU_UNRAR_ERROR_FORMAT;
            }

            if ((file_flags & 0x0002) != 0) {
                if (cursor + 4 > head_size) {
                    free(hdr);
                    return NATSU_UNRAR_ERROR_FORMAT;
                }
                cursor += 4; /* mtime */
            }
            if ((file_flags & 0x0004) != 0) {
                if (cursor + 4 > head_size) {
                    free(hdr);
                    return NATSU_UNRAR_ERROR_FORMAT;
                }
                cursor += 4; /* crc32 */
            }

            if (!read_vint(hdr, (size_t)head_size, &cursor, &comp_info) ||
                !read_vint(hdr, (size_t)head_size, &cursor, &host_os) ||
                !read_vint(hdr, (size_t)head_size, &cursor, &name_len)) {
                free(hdr);
                return NATSU_UNRAR_ERROR_FORMAT;
            }

            if (cursor + name_len > head_size) {
                free(hdr);
                return NATSU_UNRAR_ERROR_FORMAT;
            }

            char *name = (char *)malloc((size_t)name_len + 1);
            if (!name) {
                free(hdr);
                return NATSU_UNRAR_ERROR_OOM;
            }
            memcpy(name, hdr + cursor, (size_t)name_len);
            name[name_len] = '\0';
            for (size_t i = 0; i < (size_t)name_len; ++i) {
                if (name[i] == '\\') name[i] = '/';
            }

            uint8_t method = (uint8_t)((comp_info >> 7) & 0x07);

            NatsuUnrarEntry entry;
            memset(&entry, 0, sizeof(entry));
            entry.name = name;
            entry.is_directory = ((file_flags & 0x0001) != 0);
            entry.packed_size = data_size;
            entry.unpacked_size = unp_size;
            entry.data_offset = data_offset;
            entry.compression_method = method;
            entry.is_stored = (method == 0);
            entry.is_rar5 = true;

            if (data_offset + data_size > archive->file_size) {
                free(name);
                free(hdr);
                return NATSU_UNRAR_ERROR_FORMAT;
            }

            NatsuUnrarStatus st = append_entry(archive, &entry);
            if (st != NATSU_UNRAR_OK) {
                free(name);
                free(hdr);
                return st;
            }
        }

        free(hdr);
        uint64_t next_pos = data_offset + data_size;
        if (next_pos <= pos) {
            return NATSU_UNRAR_ERROR_FORMAT;
        }
        pos = next_pos;
    }

    return NATSU_UNRAR_OK;
}

/* ─── Dynamic libunrar.dylib bridge for compressed RAR entries ────────────── */

/* Standard UnRAR C ABI constants & structs */
#define NATSU_RAR_OM_EXTRACT 1
#define NATSU_RAR_SKIP 0
#define NATSU_RAR_TEST 1
#define NATSU_UCM_PROCESSDATA 1

typedef int (*NatsuUnrarCallback)(unsigned int msg, intptr_t user_data, intptr_t p1, intptr_t p2);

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
    NatsuUnrarCallback Callback;
    intptr_t UserData;
    unsigned int Reserved[28];
} NatsuRarOpenArchiveDataEx;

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
} NatsuRarHeaderDataEx;

typedef void *(*RAROpenArchiveExFn)(NatsuRarOpenArchiveDataEx *);
typedef int (*RARReadHeaderExFn)(void *, NatsuRarHeaderDataEx *);
typedef int (*RARProcessFileFn)(void *, int, char *, char *);
typedef int (*RARCloseArchiveFn)(void *);

typedef struct {
    uint8_t *data;
    size_t length;
    size_t capacity;
    bool oom;
} NatsuStreamBuffer;

static int stream_data_callback(unsigned int msg, intptr_t user_data, intptr_t p1, intptr_t p2) {
    if (msg != NATSU_UCM_PROCESSDATA) {
        return 1;
    }
    NatsuStreamBuffer *buf = (NatsuStreamBuffer *)user_data;
    const uint8_t *chunk = (const uint8_t *)p1;
    size_t chunk_len = (size_t)p2;
    if (!buf || !chunk || chunk_len == 0) {
        return 1;
    }
    if (buf->length + chunk_len > buf->capacity) {
        size_t new_cap = buf->capacity == 0 ? 65536 : buf->capacity * 2;
        while (new_cap < buf->length + chunk_len) {
            new_cap *= 2;
        }
        uint8_t *grown = (uint8_t *)realloc(buf->data, new_cap);
        if (!grown) {
            buf->oom = true;
            return -1;
        }
        buf->data = grown;
        buf->capacity = new_cap;
    }
    memcpy(buf->data + buf->length, chunk, chunk_len);
    buf->length += chunk_len;
    return 1;
}

static NatsuUnrarStatus extract_compressed_via_libunrar(
    const char *file_path,
    const char *target_name,
    uint8_t **out_data,
    size_t *out_length
) {
    static const char *const candidate_libs[] = {
        "libunrar.dylib",
        "/opt/homebrew/lib/libunrar.dylib",
        "/usr/local/lib/libunrar.dylib",
        "libunrar.so",
        NULL
    };

    void *handle = NULL;
    for (size_t i = 0; candidate_libs[i] != NULL; ++i) {
        handle = dlopen(candidate_libs[i], RTLD_LAZY);
        if (handle) break;
    }
    if (!handle) {
        return NATSU_UNRAR_ERROR_UNSUPPORTED_COMPRESSION;
    }

    RAROpenArchiveExFn open_fn = (RAROpenArchiveExFn)dlsym(handle, "RAROpenArchiveEx");
    RARReadHeaderExFn read_fn = (RARReadHeaderExFn)dlsym(handle, "RARReadHeaderEx");
    RARProcessFileFn proc_fn = (RARProcessFileFn)dlsym(handle, "RARProcessFile");
    RARCloseArchiveFn close_fn = (RARCloseArchiveFn)dlsym(handle, "RARCloseArchive");

    if (!open_fn || !read_fn || !proc_fn || !close_fn) {
        dlclose(handle);
        return NATSU_UNRAR_ERROR_UNSUPPORTED_COMPRESSION;
    }

    NatsuStreamBuffer stream_buf;
    memset(&stream_buf, 0, sizeof(stream_buf));

    NatsuRarOpenArchiveDataEx open_data;
    memset(&open_data, 0, sizeof(open_data));
    open_data.ArcName = (char *)file_path;
    open_data.OpenMode = NATSU_RAR_OM_EXTRACT;
    open_data.Callback = stream_data_callback;
    open_data.UserData = (intptr_t)&stream_buf;

    void *rar = open_fn(&open_data);
    if (!rar || open_data.OpenResult != 0) {
        dlclose(handle);
        return NATSU_UNRAR_ERROR_IO;
    }

    NatsuRarHeaderDataEx *header = (NatsuRarHeaderDataEx *)calloc(1, sizeof(NatsuRarHeaderDataEx));
    if (!header) {
        close_fn(rar);
        dlclose(handle);
        return NATSU_UNRAR_ERROR_OOM;
    }

    bool found = false;
    while (read_fn(rar, header) == 0) {
        /* Normalize path separators for matching */
        char normalized[1024];
        size_t n = strlen(header->FileName);
        if (n >= sizeof(normalized)) n = sizeof(normalized) - 1;
        for (size_t i = 0; i < n; ++i) {
            normalized[i] = (header->FileName[i] == '\\') ? '/' : header->FileName[i];
        }
        normalized[n] = '\0';

        if (strcmp(normalized, target_name) == 0) {
            if (proc_fn(rar, NATSU_RAR_TEST, NULL, NULL) == 0 && !stream_buf.oom) {
                found = true;
            }
            break;
        } else {
            if (proc_fn(rar, NATSU_RAR_SKIP, NULL, NULL) != 0) {
                break;
            }
        }
    }

    free(header);
    close_fn(rar);
    dlclose(handle);

    if (stream_buf.oom) {
        free(stream_buf.data);
        return NATSU_UNRAR_ERROR_OOM;
    }
    if (!found) {
        free(stream_buf.data);
        return NATSU_UNRAR_ERROR_IO;
    }

    *out_data = stream_buf.data;
    *out_length = stream_buf.length;
    return NATSU_UNRAR_OK;
}

/* ─── Public C API ────────────────────────────────────────────────────────── */

NatsuUnrarStatus natsu_unrar_open(
    const char *file_path,
    NatsuUnrarArchive **out_archive
) {
    if (!file_path || !out_archive) {
        return NATSU_UNRAR_ERROR_INVALID_ARGS;
    }
    *out_archive = NULL;

    int fd = open(file_path, O_RDONLY);
    if (fd < 0) {
        return NATSU_UNRAR_ERROR_IO;
    }

    struct stat st;
    if (fstat(fd, &st) != 0 || st.st_size < 7) {
        close(fd);
        return NATSU_UNRAR_ERROR_FORMAT;
    }

    uint8_t sig[8];
    memset(sig, 0, sizeof(sig));
    size_t sig_read = (st.st_size >= 8) ? 8 : 7;
    if (!pread_exact(fd, sig, sig_read, 0)) {
        close(fd);
        return NATSU_UNRAR_ERROR_IO;
    }

    static const uint8_t rar4_sig[7] = { 0x52, 0x61, 0x72, 0x21, 0x1A, 0x07, 0x00 };
    static const uint8_t rar5_sig[8] = { 0x52, 0x61, 0x72, 0x21, 0x1A, 0x07, 0x01, 0x00 };

    bool is_rar5 = false;
    if (sig_read == 8 && memcmp(sig, rar5_sig, 8) == 0) {
        is_rar5 = true;
    } else if (memcmp(sig, rar4_sig, 7) == 0) {
        is_rar5 = false;
    } else {
        close(fd);
        return NATSU_UNRAR_ERROR_FORMAT;
    }

    NatsuUnrarArchive *archive = (NatsuUnrarArchive *)calloc(1, sizeof(NatsuUnrarArchive));
    if (!archive) {
        close(fd);
        return NATSU_UNRAR_ERROR_OOM;
    }

    archive->fd = fd;
    archive->file_size = (uint64_t)st.st_size;
    archive->is_rar5 = is_rar5;
    archive->file_path = strdup(file_path);
    if (!archive->file_path) {
        natsu_unrar_close(archive);
        return NATSU_UNRAR_ERROR_OOM;
    }

    NatsuUnrarStatus status = is_rar5 ? index_rar5(archive) : index_rar4(archive);
    if (status != NATSU_UNRAR_OK) {
        natsu_unrar_close(archive);
        return status;
    }

    *out_archive = archive;
    return NATSU_UNRAR_OK;
}

size_t natsu_unrar_entry_count(const NatsuUnrarArchive *archive) {
    return archive ? archive->entry_count : 0;
}

NatsuUnrarStatus natsu_unrar_entry_info(
    const NatsuUnrarArchive *archive,
    size_t index,
    NatsuUnrarEntryInfo *out_info
) {
    if (!archive || !out_info) {
        return NATSU_UNRAR_ERROR_INVALID_ARGS;
    }
    if (archive->fd < 0) {
        return NATSU_UNRAR_ERROR_CLOSED;
    }
    if (index >= archive->entry_count) {
        return NATSU_UNRAR_ERROR_OUT_OF_RANGE;
    }

    const NatsuUnrarEntry *e = &archive->entries[index];
    out_info->name = e->name;
    out_info->is_directory = e->is_directory;
    out_info->packed_size = e->packed_size;
    out_info->unpacked_size = e->unpacked_size;
    out_info->data_offset = e->data_offset;
    out_info->compression_method = e->compression_method;
    out_info->is_stored = e->is_stored;
    out_info->is_rar5 = e->is_rar5;
    return NATSU_UNRAR_OK;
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

    if (archive->fd < 0) {
        return NATSU_UNRAR_ERROR_CLOSED;
    }
    if (index >= archive->entry_count) {
        return NATSU_UNRAR_ERROR_OUT_OF_RANGE;
    }

    const NatsuUnrarEntry *e = &archive->entries[index];
    if (e->is_directory) {
        return NATSU_UNRAR_ERROR_INVALID_ARGS;
    }

    if (e->is_stored) {
        size_t size = (size_t)e->packed_size;
        uint8_t *buf = (uint8_t *)malloc(size > 0 ? size : 1);
        if (!buf) {
            return NATSU_UNRAR_ERROR_OOM;
        }
        if (size > 0 && !pread_exact(archive->fd, buf, size, e->data_offset)) {
            free(buf);
            return NATSU_UNRAR_ERROR_IO;
        }
        *out_data = buf;
        *out_length = size;
        return NATSU_UNRAR_OK;
    }

    return extract_compressed_via_libunrar(archive->file_path, e->name, out_data, out_length);
}

void natsu_unrar_free_buffer(uint8_t *buffer) {
    free(buffer);
}

void natsu_unrar_close(NatsuUnrarArchive *archive) {
    if (!archive) return;
    if (archive->fd >= 0) {
        close(archive->fd);
        archive->fd = -1;
    }
    free(archive->file_path);
    archive->file_path = NULL;
    for (size_t i = 0; i < archive->entry_count; ++i) {
        free(archive->entries[i].name);
    }
    free(archive->entries);
    archive->entries = NULL;
    archive->entry_count = 0;
    archive->entry_capacity = 0;
    free(archive);
}

int natsu_unrar_file_descriptor(const NatsuUnrarArchive *archive) {
    return archive ? archive->fd : -1;
}
