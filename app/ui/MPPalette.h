#pragma once
typedef enum { MPBase, MPPanelTone, MPPrimary, MPSecondary, MPPressed } MPTone;
static inline double MPGray(unsigned theme,MPTone role) {
    static const double tones[][5]={
        {1,1,0,.38,.85},
        {.13,.16,.93,.70,.24},
        {0,.08,.90,.67,.18}
    };
    return tones[theme<3?theme:0][role];
}
static inline unsigned MPRGB(unsigned index,int dark) {
    static const unsigned colors[][2]={{0xbe3642,0xff787e},{0x165fc4,0x74b6ff},{0x007267,0x52daca},
        {0x297638,0x78db86},{0x7440ba,0xc39aff},{0xa64b00,0xffad5c}};
    return colors[index<6?index:0][!!dark];
}
