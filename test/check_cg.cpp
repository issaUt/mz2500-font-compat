// Optional external test of the emulator's TVRAM-to-ROM address mapping.
#include "text_frame.h"
#include <fstream>
#include <iostream>
int main(int argc,char**argv) {
    if(argc!=3) return 2;
    static std::uint8_t rom[0x40000],pcg[pcg_size],text[0x1800],rgb[640*400*3];
    std::ifstream input(argv[1],std::ios::binary);
    if(!input.read(reinterpret_cast<char*>(rom),sizeof rom)||input.peek()!=EOF) return 2;
    for(unsigned c=0;c<256;++c) {
        unsigned pos=c/16*80+2*(c%16);
        unsigned v=c<128 ? 0x8880+c : 0x8b80+c-128;
        text[pos]=v&255; text[pos+0x800]=7; text[pos+0x1000]=v>>8;
    }
    render_text(text,rom,rgb,0,pcg,true);
    for(unsigned c=0;c<256;++c) for(unsigned y=0;y<16;++y) for(unsigned x=0;x<8;++x) {
        unsigned address=(c<128 ? 0x4400+c*8 : 0x5c00+(c-128)*8)+y/2;
        unsigned px=(c/16*16+y)*640+(c%16)*16+x;
        unsigned expected=rom[address]&(128>>x) ? 255 : 0;
        for(unsigned ch=0;ch<3;++ch) if(rgb[px*3+ch]!=expected) return 1;
    }
    std::ofstream output(argv[2],std::ios::binary);
    output<<"P6\n640 400\n255\n";
    if(!output.write(reinterpret_cast<char*>(rgb),sizeof rgb)) return 2;
    std::cout<<"MZ700 CG: all 256 codes match actual text renderer\n";
}
