/* SDCC 4.0 Z80 / SLASH C SDK. Native ROM cells, no font copies. */
#include <stdio.h>
typedef unsigned char u8;
typedef unsigned int u16;
static u8 mode, key, oldmode, oldkanji;
static u8 mmu_index, mmu_page;
static u16 saved_sp, saved_iff;
static const char hex[] = "0123456789ABCDEF";
static u16 cell_pos, cell_value;
static u8 cell_attr;

/* IOCS must run on the system stack, not the application stack. */
static void init_screen(void) __naked
{
    __asm
    push ix
    push iy
    ld (_saved_sp),sp
    ld sp,(0xfe04)
    ld a,(_mode)
    or a
    rst 0x18
    .db 0x64
    xor a
    ld c,a
    rst 0x18
    .db 0x66
    ld a,#2
    rst 0x18
    .db 0x76
    ld sp,(_saved_sp)
    pop iy
    pop ix
    ret
    __endasm;
}

static void read_key(void) __naked
{
    __asm
    push ix
    push iy
    ld (_saved_sp),sp
    ld sp,(0xfe04)
    ld a,#1
    rst 0x18
    .db 0x0d
    ld a,b
    ld (_key),a
    ld sp,(_saved_sp)
    pop iy
    pop ix
    ret
    __endasm;
}

static void restore_kanji(void) __naked
{
    __asm
    push ix
    push iy
    ld (_saved_sp),sp
    ld sp,(0xfe04)
    ld a,(_oldkanji)
    ld c,#0
    rst 0x18
    .db 0x66
    ld a,(_oldkanji)
    or a
    jr z,fonttest_kanji_done
    ld a,(0x5e8)
    inc a
    ld e,a
    ld a,(0x5e9)
    ld d,a
    ld hl,#0
    rst 0x18
    .db 0x6d
fonttest_kanji_done:
    ld a,#3
    rst 0x18
    .db 0x76
    ld sp,(_saved_sp)
    pop iy
    pop ix
    ret
    __endasm;
}

/* The application stack may occupy slot 2. Never access it while mapped. */
static void write_cell(void) __naked
{
    __asm
    ld a,i
    push af
    pop hl
    ld (_saved_iff),hl
    di
    in a,(0xb4)
    ld (_mmu_index),a
    ld a,#2
    out (0xb4),a
    in a,(0xb5)
    ld (_mmu_page),a
    ld a,#2
    out (0xb4),a
    ld a,#0x38
    out (0xb5),a
    ld hl,(_cell_pos)
    ld de,#0x4000
    add hl,de
    ld a,(_cell_value)
    ld (hl),a
    set 3,h
    ld a,(_cell_attr)
    ld (hl),a
    res 3,h
    set 4,h
    ld a,(_cell_value+1)
    ld (hl),a
    ld a,#2
    out (0xb4),a
    ld a,(_mmu_page)
    out (0xb5),a
    ld a,(_mmu_index)
    out (0xb4),a
    ld hl,(_saved_iff)
    push hl
    pop af
    ret po
    ei
    ret
    __endasm;
}

static void cell(u16 pos, u16 value, u8 attr)
{
    cell_pos=pos; cell_value=value; cell_attr=attr;
    write_cell();
}

static void label(u8 x, u8 y, const char *text)
{
    u16 pos = (u16)y*80+x;
    u16 base = mode ? 0x8c00 : 0x8c02;
    while (*text) cell(pos++, base+4*(u8)*text++, 6);
}

static void show(u8 page)
{
    u8 x,y;
    u16 base = page==1 ? 0x8c00 : page==2 ? 0x8c02 : 0x8c03;
    mode = page==1 ? 8 : 0; /* 80 columns, 25 rows, long/short font */
    init_screen();
    label(0,0,page==1 ? "MZ-2500 8x16 / ROM 6000h + code*32" :
                page==2 ? "MZ-2500 8x8  / ROM 6010h + code*32" :
                          "MZ-2000 8x8  / ROM 6018h + code*32");
    label(0,1,"1:2500-16  2:2500-8  3:2000-8  Q/ESC:exit");
    label(0,22,"Rows=high hex digit, columns=low hex digit");
    label(0,23,"FD: GUI marker in 2500 test ROM; inverted glyph in 2000");
    for (y=0;y<16;++y) {
        cell((u16)(y+4)*80, (mode?0x8c00:0x8c02)+4*hex[y],6);
        for (x=0;x<16;++x) {
            cell(4+4*x+3*80,(mode?0x8c00:0x8c02)+4*hex[x],6);
            cell((u16)(y+4)*80+4+4*x,base+4*((u16)y*16+x),7);
        }
    }
}

int main(void)
{
    u8 page=1;
    /* Avoid altering a 256-colour graphics display's 40-column setup. */
    if (*(volatile u8 *)0xced & 0x20) {
        puts("FONTTEST requires a non-256-colour graphics mode.");
        return 1;
    }
    oldmode = *(volatile u8 *)0x5e8==39 ? 1 : 0;
    if (*(volatile u8 *)0x5e9==19) oldmode |= 2;
    if (*(volatile u8 *)0x5e9==11) oldmode |= 4;
    if (*(volatile u8 *)0x610) oldmode |= 8;
    if (*(volatile u8 *)0x5ed & 1) oldmode |= 16;
    oldkanji = *(volatile u8 *)0x60c;
    show(page);
    for (;;) {
        read_key();
        if (key=='q'||key=='Q'||key==27||key==3||key==0x93) break;
        if (key>='1' && key<='3') { page=key-'0'; show(page); }
    }
    mode=oldmode;
    init_screen();
    restore_kanji();
    return 0;
}
