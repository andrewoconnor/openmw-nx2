#include <switch.h>

Result rawfsOpen(FsFileSystem* fs, FsFile* file)
{
    return fsFsOpenFile(fs, "/x", FsOpenMode_Read, file);
}
