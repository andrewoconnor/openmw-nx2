#include <switch.h>

int main(void)
{
    FsFileSystem fs;
    return R_FAILED(fsOpenBisFileSystem(&fs, FsBisPartitionId_System, ""));
}
