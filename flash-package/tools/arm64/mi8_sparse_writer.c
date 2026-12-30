#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <fcntl.h>
#include <string.h>
#include <sys/stat.h>
#include <errno.h>

int main(int argc, char **argv) {
    if (argc != 2) { fprintf(stderr, "usage: %s OUT\n", argv[0]); return 2; }
    int fd = open(argv[1], O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd < 0) { perror("open"); return 3; }
    unsigned char buf[1 << 20];
    unsigned char zero[4096] = {0};
    long long total = 0;
    ssize_t n;
    while ((n = read(0, buf, sizeof(buf))) > 0) {
        size_t off = 0;
        while (off < (size_t)n) {
            size_t chunk = (size_t)n - off;
            if (chunk > sizeof(zero)) chunk = sizeof(zero);
            if (memcmp(buf + off, zero, chunk) == 0) {
                if (lseek(fd, (off_t)chunk, SEEK_CUR) < 0) { perror("lseek"); return 4; }
            } else {
                size_t done = 0;
                while (done < chunk) {
                    ssize_t w = write(fd, buf + off + done, chunk - done);
                    if (w < 0) { if (errno == EINTR) continue; perror("write"); return 5; }
                    if (w == 0) { fprintf(stderr, "short write\n"); return 5; }
                    done += (size_t)w;
                }
            }
            off += chunk;
            total += (long long)chunk;
        }
    }
    if (n < 0) { perror("read"); return 6; }
    if (ftruncate(fd, (off_t)total) < 0) { perror("ftruncate"); return 7; }
    if (fsync(fd) < 0) { perror("fsync"); return 8; }
    close(fd);
    fprintf(stdout, "WRITE_OK bytes=%lld\n", total);
    fflush(stdout);
    return 0;
}