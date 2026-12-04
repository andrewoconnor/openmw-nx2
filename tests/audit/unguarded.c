#include <switch.h>

int main(void)
{
    FsFileSystem fs;
    if (R_FAILED(fsOpenSdCardFileSystem(&fs)))
        return 1;
    return R_FAILED(fsFsCreateFile(&fs, "/x", 0, 0));
}
