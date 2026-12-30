// Upload a file to a folder (by object id) on the first MTP device. Usage: mtp_put <local> <folder_id>
// Build: P=$(brew --prefix libmtp); cc mtp_put.c -o /tmp/mtp_put -I$P/include -L$P/lib -lmtp
#include <libmtp.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <libgen.h>

int main(int argc, char **argv) {
    if (argc != 3) { fprintf(stderr, "usage: %s <local> <folder_id>\n", argv[0]); return 2; }
    LIBMTP_Init();
    LIBMTP_mtpdevice_t *dev = LIBMTP_Get_First_Device();
    if (!dev) { fprintf(stderr, "no MTP device\n"); return 1; }
    LIBMTP_Get_Storage(dev, 0);
    struct stat st;
    if (stat(argv[1], &st)) { perror("stat"); return 1; }
    char *copy = strdup(argv[1]);
    LIBMTP_file_t *f = LIBMTP_new_file_t();
    f->filename = strdup(basename(copy));
    f->filesize = st.st_size;
    f->filetype = LIBMTP_FILETYPE_UNKNOWN;
    f->parent_id = (uint32_t)strtoul(argv[2], NULL, 10);
    f->storage_id = dev->storage->id;
    int r = LIBMTP_Send_File_From_File(dev, argv[1], f, NULL, NULL);
    if (r) { LIBMTP_Dump_Errorstack(dev); LIBMTP_Clear_Errorstack(dev); fprintf(stderr, "send failed\n"); return 1; }
    printf("uploaded %s (%lld bytes) as object %u\n", f->filename, (long long)st.st_size, f->item_id);
    LIBMTP_Release_Device(dev);
    return 0;
}
