#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/syscall.h>
#include <sys/types.h>
#include <unistd.h>

/* Test child only. No product code/ABI or unrelated rename behavior changes. */
static bool absolute_name(int dirfd, const char *name, char result[PATH_MAX]) {
    if (!name) return false;
    if (name[0] == '/') return snprintf(result, PATH_MAX, "%s", name) < PATH_MAX;
    char directory[PATH_MAX];
    if (dirfd == AT_FDCWD) {
        if (!getcwd(directory, sizeof(directory))) return false;
    } else {
        char descriptor[80];
        snprintf(descriptor, sizeof(descriptor), "/proc/self/fd/%d", dirfd);
        ssize_t n = readlink(descriptor, directory, sizeof(directory)-1);
        if (n < 0) return false;
        directory[n] = '\0';
    }
    return snprintf(result, PATH_MAX, "%s/%s", directory, name) < PATH_MAX;
}
static bool quote_json(const char *input, char *output, size_t capacity) {
    size_t used=0;
    if (capacity < 3) return false;
    output[used++]='"';
    for (const unsigned char *p=(const unsigned char *)input; *p; ++p) {
        if (*p < 32) return false;
        if (*p=='"' || *p=='\\') { if(used+2>=capacity)return false; output[used++]='\\'; }
        if(used+1>=capacity)return false;
        output[used++]=(char)*p;
    }
    output[used++]='"';output[used]='\0';return true;
}
static bool valid_uuid(const char *value) {
    if(strlen(value)!=36)return false;
    for(size_t i=0;i<36;i++){
        if(i==8||i==13||i==18||i==23){if(value[i]!='-')return false;}
        else if(!((value[i]>='0'&&value[i]<='9')||(value[i]>='A'&&value[i]<='F')||(value[i]>='a'&&value[i]<='f')))return false;
    }
    return true;
}
static bool checkpoint_before_move(int sourcefd,const char *source,int targetfd,const char *target,const char *api,const char *phase) {
    const char *selected=getenv("OTZ_INTERRUPT_PHASE");
    if(!selected||strcmp(selected,phase)!=0)return false;
    const char *expected=getenv("OTZ_INTERRUPT_DESTINATION");
    const char *checkpoint=getenv("OTZ_INTERRUPT_CHECKPOINT");
    if(!expected||!checkpoint)return false;
    char src[PATH_MAX],dst[PATH_MAX],prefix[PATH_MAX];
    if(!absolute_name(sourcefd,source,src)||!absolute_name(targetfd,target,dst))return false;
    if(strcmp(dst,expected)!=0)return false;
    int n=snprintf(prefix,sizeof(prefix),"%s.migrating.%ld-",expected,(long)getpid());
    if(n<0||n>=(int)sizeof(prefix)||strncmp(src,prefix,(size_t)n)!=0||!valid_uuid(src+n))return false;
    char src_json[PATH_MAX*2+3],dst_json[PATH_MAX*2+3],body[PATH_MAX*4+1024],temporary[PATH_MAX];
    if(!quote_json(src,src_json,sizeof(src_json))||!quote_json(dst,dst_json,sizeof(dst_json)))_exit(121);
    int bytes=snprintf(body,sizeof(body),
      "{\"schema\":\"otz-pro02.owned-child-publication-checkpoint/1\","
      "\"mechanism\":\"test-child-libc-rename-interposition\","
      "\"pid\":%ld,\"effective_uid\":%ld,\"api\":\"%s\","
      "\"boundary\":\"%s-final-payload-move-after-metadata-publication\","
      "\"source\":%s,\"destination\":%s}\n",
      (long)getpid(),(long)geteuid(),api,phase,src_json,dst_json);
    int temp_size=snprintf(temporary,sizeof(temporary),"%s.writing.%ld",checkpoint,(long)getpid());
    if(bytes<0||bytes>=(int)sizeof(body)||temp_size<0||temp_size>=(int)sizeof(temporary))_exit(122);
    int fd=open(temporary,O_WRONLY|O_CREAT|O_EXCL,0600);
    if(fd<0)_exit(123);
    size_t written=0;
    while(written<(size_t)bytes){
        ssize_t nwrite=write(fd,body+written,(size_t)bytes-written);
        if(nwrite<0&&errno==EINTR)continue;
        if(nwrite<=0)_exit(124);
        written+=(size_t)nwrite;
    }
    if(close(fd)!=0)_exit(125);
    if(syscall(SYS_renameat,AT_FDCWD,temporary,AT_FDCWD,checkpoint)!=0)_exit(126);
    /* Only this exact owned process stops itself; the verified parent kills it. */
    if(kill(getpid(),SIGSTOP)!=0)_exit(127);
    errno=ECANCELED;
    return true;
}
int rename(const char *source,const char *target) {
    if(checkpoint_before_move(AT_FDCWD,source,AT_FDCWD,target,"rename","before"))return -1;
    int (*original)(const char *,const char *)=dlsym(RTLD_NEXT,"rename");
    if(!original){errno=ENOSYS;return -1;}
    int result=original(source,target);
    int saved_errno=errno;
    if(result==0&&checkpoint_before_move(AT_FDCWD,source,AT_FDCWD,target,"rename","after"))return -1;
    errno=saved_errno;
    return result;
}
int renameat(int sourcefd,const char *source,int targetfd,const char *target) {
    if(checkpoint_before_move(sourcefd,source,targetfd,target,"renameat","before"))return -1;
    int (*original)(int,const char *,int,const char *)=dlsym(RTLD_NEXT,"renameat");
    if(!original){errno=ENOSYS;return -1;}
    int result=original(sourcefd,source,targetfd,target);
    int saved_errno=errno;
    if(result==0&&checkpoint_before_move(sourcefd,source,targetfd,target,"renameat","after"))return -1;
    errno=saved_errno;
    return result;
}
