/* tmpfile() in $TMPDIR instead of /tmp, for ngspice (LD_PRELOAD).
 * ngspice copies its input deck into tmpfile() in main(), and glibc always puts that file in /tmp
 * (it ignores TMPDIR): with /tmp full every job fails with "incomplete or empty netlist".
 * src/adc_char.py builds this with cc into the result directory and preloads it for ngspice, with
 * TMPDIR=<result dir>/tmp, so the simulations only write inside the result directory. */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

static FILE *shim_tmpfile(void)
{
    const char *dir = getenv("TMPDIR");
    char path[4096];
    if (!dir || !*dir)
        dir = "/tmp";
    if (snprintf(path, sizeof path, "%s/ngspiceXXXXXX", dir) >= (int)sizeof path)
        return NULL;
    int fd = mkstemp(path);
    if (fd < 0)
        return NULL;
    unlink(path);  /* anonymous, as tmpfile(): gone when closed */
    FILE *f = fdopen(fd, "w+");
    if (!f)
        close(fd);
    return f;
}

FILE *tmpfile(void) { return shim_tmpfile(); }
FILE *tmpfile64(void) { return shim_tmpfile(); }
