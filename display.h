#import <Foundation/Foundation.h>
#include <signal.h>
#include <termios.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <poll.h>
#include <time.h>

#include "wear.h"
static volatile sig_atomic_t done;
static BOOL interactive, demo, once, plain, useColor, raw;
static struct termios saved;
static State state;
static double since, lastRead, nextPaint;
static int width, height;
static char readAt[9] = "--:--:--";
static struct { State s; char at[9]; } recent[3];

static void clockText(char *out) {
    time_t t = time(NULL);
    struct tm tm;
    localtime_r(&t, &tm);
    strftime(out, 9, "%H:%M:%S", &tm);
}
static void quit(int sig) { (void)sig; done = 1; }
static void restore(void) {
    if (interactive) {
        fputs("\033[0m\033[?25h\033[?1049l", stdout);
        fflush(stdout);
        if (raw) tcsetattr(STDIN_FILENO, TCSANOW, &saved);
    }
}
static void setupUI(void) {
    setbuf(stdout, NULL);
    signal(SIGINT,quit); signal(SIGTERM,quit); signal(SIGHUP,quit); signal(SIGPIPE,quit);
    const char *term=getenv("TERM");
    interactive = !once && !plain && isatty(1) && (!term || strcmp(term,"dumb"));
    useColor = !getenv("NO_COLOR");
    if (!interactive) return;
    atexit(restore);
    if (isatty(0) && !tcgetattr(0,&saved)) {
        struct termios t = saved;
        t.c_lflag &= ~(ICANON|ECHO);
        t.c_cc[VMIN] = 0; t.c_cc[VTIME] = 0;
        raw = tcsetattr(0,TCSANOW,&t) == 0;
    }
    fputs("\033[?1049h\033[?25l\033[2J",stdout);
}
static void keys(void) {
    if (!raw) return;
    struct pollfd p = {0,POLLIN,0};
    if (poll(&p,1,0)>0) {
        if (p.revents & (POLLERR|POLLHUP|POLLNVAL)) {done=1; return;}
        char buf[64]; ssize_t n = read(0,buf,sizeof(buf));
        for (int i=0; i<n; i++) if (strchr("qQ\003\004",buf[i])) done=1;
    }
}
static NSString *tone(State s) {
    if (!useColor) return @"\033[1m";
    if (s==Worn) return @"\033[1;32m";
    if (s==Removed) return @"\033[1;36m";
    return @"\033[1;33m";
}
static void put(NSMutableString *out, int y, int x, NSString *style, NSString *text) {
    if (y<1 || y>height || x<1 || x>=width) return;
    NSUInteger max=width-x;
    if (text.length>max) text=[text substringToIndex:max];
    [out appendFormat:@"\033[%d;%dH%@%@\033[0m",y,x,style,text];
}
static void center(NSMutableString *out,int y,NSString *style,NSString *text) {
    put(out,y,MAX(1,(width-(int)text.length)/2+1),style,text);
}
// Seven-pixel letter forms, two pixel rows per terminal line.
static NSString *banner(const char *word,int line) {
    static const unsigned char letters[128][8] = {
        ['W']={17,17,17,21,21,21,10}, ['O']={14,17,17,17,17,17,14},
        ['R']={30,17,17,30,20,18,17}, ['N']={17,25,25,21,19,19,17},
        ['T']={31,4,4,4,4,4,4}
    };
    NSString *blocks[]={@" ",@"▀",@"▄",@"█"};
    NSMutableString *s=[NSMutableString string];
    for (const unsigned char *p=(const unsigned char *)word; *p; p++) {
        const unsigned char *glyph=letters[*p];
        if (*p==' ') { [s appendString:@"  "]; continue; }
        for(int mask=16; mask; mask>>=1) {
            int b=!!(glyph[2*line]&mask) + 2*!!(glyph[2*line+1]&mask);
            [s appendString:blocks[b]];
        }
        if(p[1]) [s appendString:@" "];
    }
    return s;
}
static void paint(BOOL force) {
    if (!interactive || !state || done) return;
    double t=now();
    if (!force && t<nextPaint) return;
    nextPaint=t+0.2;
    struct winsize win={0};
    ioctl(1,TIOCGWINSZ,&win);
    int w=win.ws_col ?: 80, h=win.ws_row ?: 24;
    static NSString *prev;
    BOOL resized=w!=width || h!=height;
    width=w; height=h;
    const BOOL live=state==Worn || state==Removed;
    int secs=MAX(0,(int)(t-since));
    NSString *duration=secs<3600 ? [NSString stringWithFormat:@"%02d:%02d",secs/60,secs%60] :
        [NSString stringWithFormat:@"%d:%02d:%02d",secs/3600,secs/60%60,secs%60];
    NSString *bold=@"\033[1m", *dim=@"\033[2m";
    NSString *title=demo ? @"WH-1000XM6   /   DEMO" : @"SONY   WH-1000XM6";
    NSString *tag=demo ? @"DEMO" : live ? @"● LIVE" : @"○ WAITING";
    NSString *status=[NSString stringWithUTF8String:label[state]];
    NSString *info=live ? [NSString stringWithFormat:@"Last read  %s",readAt] :
        state==Disconnected ? @"Connect the XM6 to this Mac" :
        state==Connecting ? @"Reading wear sensor…" : @"Waiting for a reply…";
    NSMutableString *out=[NSMutableString string];
    int span=MIN(50,width-3), x=(width-span)/2+1;
    BOOL big=width>=50 && height>=18;
    if (width<33 || height<7) {
        center(out,MAX(1,height/2),tone(state),demo ? [@"DEMO " stringByAppendingString:status] : status);
        if (height>=3) center(out,height,dim,@"q  Quit");
    } else {
        int top=big ? MAX(1,(height-17)/2+1) : MAX(1,(height-7)/2+1);
        put(out,top,x,bold,title);
        put(out,top,x+span-(int)tag.length,tone(state),tag);
        NSString *rule=[@"" stringByPaddingToLength:span withString:@"─" startingAtIndex:0];
        put(out,top+1,x,dim,rule);
        if (big) {
            if (live) {
                for (int i=0;i<4;i++) center(out,top+3+i,tone(state),banner(label[state],i));
                center(out,top+7,bold,[NSString stringWithFormat:@"%@   ·   %@",status,duration]);
            } else {
                center(out,top+4,tone(state),status);
                center(out,top+6,@"",info);
            }
            put(out,top+9,x,dim,@"RECENT CHANGES");
            for (int i=0;i<3 && recent[i].s;i++) {
                put(out,top+10+i,x,@"",[NSString stringWithUTF8String:recent[i].at]);
                put(out,top+10+i,x+12,tone(recent[i].s),[NSString stringWithUTF8String:label[recent[i].s]]);
                if(!i) put(out,top+10+i,x+span-3,dim,@"now");
            }
            put(out,top+14,x,dim,rule);
            if (!live) info=@"Retrying automatically";
        } else {
            center(out,top+3,tone(state),live ? [NSString stringWithFormat:@"%@   ·   %@",status,duration] : status);
        }
        int bottom=top+(big ? 15:5);
        put(out,bottom,x,@"",@"q  Quit");
        if ((int)info.length<=span-8) put(out,bottom,x+span-(int)info.length,dim,info);
        else center(out,bottom+1,dim,info);
    }
    if (!resized && [prev isEqualToString:out]) return;
    prev=[out copy];
    // One terminal write per frame. Keep the scrollback and shell prompt intact.
    NSString *frame=(force || resized) ? [@"\033[H\033[2J" stringByAppendingString:out] : out;
    fputs(frame.UTF8String,stdout);
}
static void update(State s) {
    if (done) return;
    double t=now();
    BOOL valid=s==Worn || s==Removed;
    if (valid) { lastRead=t; clockText(readAt); }
    if (state==s) return;
    state=s; since=t;
    if (once) {
        if (valid || s==Disconnected) { puts(label[s]); done=1; }
        return;
    }
    if (s!=Connecting) {
        memmove(&recent[1],&recent[0],sizeof(recent[0])*2);
        recent[0].s=s; clockText(recent[0].at);
        if (!interactive) printf("%s  %s%s\n",recent[0].at,demo?"DEMO  ":"",label[s]);
    }
    paint(YES);
}
