#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <wayland-client.h>
#include "vp.h"
static struct zwlr_virtual_pointer_manager_v1 *m;
static void g(void*d,struct wl_registry*r,uint32_t n,const char*i,uint32_t v){if(!strcmp(i,zwlr_virtual_pointer_manager_v1_interface.name))m=wl_registry_bind(r,n,&zwlr_virtual_pointer_manager_v1_interface,1);}
static void gr(void*d,struct wl_registry*r,uint32_t n){}
static const struct wl_registry_listener L={g,gr};
/* reads "x y" lines: move there and click */
int main(){struct wl_display*d=wl_display_connect(0);struct wl_registry*r=wl_display_get_registry(d);wl_registry_add_listener(r,&L,0);wl_display_roundtrip(d);
struct zwlr_virtual_pointer_v1*p=zwlr_virtual_pointer_manager_v1_create_virtual_pointer(m,0);wl_display_roundtrip(d);usleep(300000);int x,y;uint32_t t=1000;
while(scanf("%d %d",&x,&y)==2){for(int k=1;k>=0;k--){zwlr_virtual_pointer_v1_motion_absolute(p,t+=10,x-k,y,1280,800);zwlr_virtual_pointer_v1_frame(p);wl_display_roundtrip(d);usleep(40000);}
for(int s=1;s>=0;s--){zwlr_virtual_pointer_v1_button(p,t+=10,0x110,s);zwlr_virtual_pointer_v1_frame(p);wl_display_roundtrip(d);usleep(40000);}usleep(200000);}
usleep(300000);return 0;}
