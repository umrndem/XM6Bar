// The menu app is the primary reader. The optional CLI can display its latest
// value through a same-session macOS message port, without a second BT link.
#include "wear.h"
#include <sys/file.h>
#include <fcntl.h>
#include <unistd.h>
static int takeReaderLock(void) {
    NSString *path=[NSTemporaryDirectory() stringByAppendingPathComponent:@"local.xm6.reader.lock"];
    int fd=open(path.fileSystemRepresentation,O_CREAT|O_RDWR|O_CLOEXEC|O_NOFOLLOW,0600);
    if(fd<0) return -1;
    if(flock(fd,LOCK_EX|LOCK_NB)==0) return fd;
    close(fd);
    return -1;
}
